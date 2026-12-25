#!/bin/sh
# Tests the plugin against a fake zb. Never touches the real zb or the owner's mise.
set -eu

REPO=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

export MISE_DATA_DIR="$T/data" MISE_CACHE_DIR="$T/cache" MISE_STATE_DIR="$T/state"
# Not named "mise": the sandbox blocks writing such paths.
export MISE_CONFIG_DIR="$T/conf"
export ZB_LIST="$T/zb-list" ZB_LOG="$T/zb-log"
mkdir -p "$T/bin" "$MISE_CONFIG_DIR"

# Fake zb: `list` answers from $ZB_LIST, every other call is logged; ZB_FAIL makes install fail.
cat >"$T/bin/zb" <<'EOF'
#!/bin/sh
if [ "$1" = list ]; then cat "$ZB_LIST"; exit; fi
echo "$*" >>"$ZB_LOG"
if [ "$1" = install ] && [ -n "${ZB_FAIL:-}" ]; then echo "zb: install failed" >&2; exit 1; fi
# Installed formulae show up in later `zb list` calls, so mise can record what it installed (needed by prune).
if [ "$1" = install ]; then shift; for f in "$@"; do echo "$f 1.0" >>"$ZB_LIST"; done; fi
EOF
chmod +x "$T/bin/zb"
export PATH="$T/bin:$PATH"
cd "$T" # keep project configs from the caller's directory out of the run

mise plugins link zb "$REPO" >/dev/null

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }

packages() { # packages "zb:a" "zb:b" ... -> config.toml
  { echo '[bootstrap.packages]'; for p in "$@"; do echo "\"$p\" = \"latest\""; done; } >"$MISE_CONFIG_DIR/config.toml"
}
state() { # state <name> -> installed|missing|... from `status --json`
  mise bootstrap packages status --json 2>/dev/null |
    jq -r --arg n "$1" '.zb.packages[] | select(.package == $n) | .state'
}
reset_log() { : >"$ZB_LOG"; }

# 1. installed and missing packages
printf 'ripgrep 14.1.1\nwget 1.25.0\n' >"$ZB_LIST"
packages zb:ripgrep zb:jq
[ "$(state ripgrep)" = installed ] && pass "installed package" || fail "installed package (got '$(state ripgrep)')"
[ "$(state jq)" = missing ] && pass "missing package" || fail "missing package (got '$(state jq)')"

# 2. a tap formula is matched by its full name only, as zb lists it
packages zb:fluxcd/tap/flux
printf 'flux 2.4.0\n' >"$ZB_LIST"
[ "$(state fluxcd/tap/flux)" = missing ] && pass "core flux does not count as fluxcd/tap/flux" || fail "core flux does not count as fluxcd/tap/flux"
printf 'fluxcd/tap/flux 2.4.0\n' >"$ZB_LIST"
[ "$(state fluxcd/tap/flux)" = installed ] && pass "tap formula listed as full name" || fail "tap formula listed as full name"

# 3. --dry-run never calls install
printf 'ripgrep 14.1.1\n' >"$ZB_LIST"
packages zb:ripgrep zb:jq zb:fd
reset_log
mise bootstrap packages apply --manager zb --dry-run --yes >/dev/null 2>&1 || true
! grep -q install "$ZB_LOG" && pass "dry-run does not install" || fail "dry-run does not install: $(cat "$ZB_LOG")"

# 4. several missing packages -> exactly one zb install with all of them
reset_log
mise bootstrap packages apply --manager zb --yes >/dev/null 2>&1 || true
if [ "$(grep -c '^install ' "$ZB_LOG")" = 1 ] && grep -q '^install.* jq' "$ZB_LOG" && grep -q '^install.* fd' "$ZB_LOG" && ! grep -q ripgrep "$ZB_LOG"; then
  pass "one zb install for the batch"
else
  fail "one zb install for the batch: $(cat "$ZB_LOG")"
fi

# 5. failing zb install fails the run
printf 'ripgrep 14.1.1\n' >"$ZB_LIST"
if ZB_FAIL=1 mise bootstrap packages apply --manager zb --yes >/dev/null 2>&1; then
  fail "failing install gives non-zero exit"
else
  pass "failing install gives non-zero exit"
fi

# 6. empty zb reports everything as missing
echo 'No formulas installed.' >"$ZB_LIST"
packages zb:ripgrep zb:jq
[ "$(state ripgrep)" = missing ] && [ "$(state jq)" = missing ] && pass "empty zb: all missing" || fail "empty zb: all missing"

# 7. a name with shell characters is rejected and never reaches zb
packages 'zb:jq;touch${IFS}pwned'
reset_log
if mise bootstrap packages apply --manager zb --yes >/dev/null 2>&1; then
  fail "shell characters rejected (apply succeeded)"
elif [ -s "$ZB_LOG" ] || [ -e "$T/pwned" ]; then
  fail "shell characters rejected (reached zb: $(cat "$ZB_LOG"))"
else
  pass "shell characters rejected"
fi

# 8. prune removes only what mise installed and the config no longer declares
printf 'ripgrep 14.1.1\n' >"$ZB_LIST"
packages zb:ripgrep zb:jq
mise bootstrap packages apply --manager zb --yes >/dev/null 2>&1 || true
packages zb:ripgrep
reset_log
mise bootstrap packages prune --manager zb --yes >/dev/null 2>&1 || true
[ "$(cat "$ZB_LOG")" = "uninstall jq" ] && pass "prune uninstalls only jq" || fail "prune uninstalls only jq: $(cat "$ZB_LOG")"

# 9. --update refreshes the zb index once, before the one install
printf 'ripgrep 14.1.1\n' >"$ZB_LIST"
packages zb:ripgrep zb:jq
reset_log
mise bootstrap packages apply --manager zb --update --yes >/dev/null 2>&1 || true
[ "$(cat "$ZB_LOG")" = "$(printf 'update\ninstall jq')" ] && pass "--update runs zb update before install" || fail "--update runs zb update before install: $(cat "$ZB_LOG")"

# 10. --update --dry-run changes nothing
printf 'ripgrep 14.1.1\n' >"$ZB_LIST"
reset_log
mise bootstrap packages apply --manager zb --update --dry-run --yes >/dev/null 2>&1 || true
[ ! -s "$ZB_LOG" ] && pass "--update --dry-run calls nothing" || fail "--update --dry-run calls nothing: $(cat "$ZB_LOG")"

# 11. upgrade (no upgrade hook) -> one zb install with every installed package
printf 'ripgrep 14.1.1\njq 1.7\n' >"$ZB_LIST"
packages zb:ripgrep zb:jq zb:fd
reset_log
mise bootstrap packages upgrade --manager zb --yes >/dev/null 2>&1 || true
if [ "$(grep -c '^install ' "$ZB_LOG")" = 1 ] && grep -q '^install.* ripgrep' "$ZB_LOG" && grep -q '^install.* jq' "$ZB_LOG" && ! grep -q fd "$ZB_LOG"; then
  pass "upgrade: one zb install for installed packages"
else
  fail "upgrade: one zb install for installed packages: $(cat "$ZB_LOG")"
fi

[ "$fails" = 0 ] && echo "all tests passed" || { echo "$fails test(s) failed"; exit 1; }
