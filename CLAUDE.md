# mise-zb

A mise **package manager plugin** that adds zerobrew (`zb`) as a manager for
`[bootstrap.packages]`, the same way the built-in `brew:` manager works:

```toml
[bootstrap.plugins]
zb = "https://github.com/texnocobra/mise-zb"

[bootstrap.packages]
"zb:ripgrep" = "latest"
"zb:fluxcd/tap/flux" = "latest"
```

Packages go into the one shared prefix `/opt/zerobrew`. mise never owns their files.

## This is not a tool backend

Do not create `hooks/backend_install.lua` and do not use `[tools]`. The existing
`kennyg/mise-zerobrew` is a backend: it runs `zb --root <install_path>`, one root per
tool, core formulae only. We need the opposite: one system prefix, taps included.
Never pass `--root` or `--prefix` to `zb`.

## Layout

```
metadata.lua                  # PLUGIN = { name, version, description }
mise.plugin.toml              # already created by the owner, see "Sandbox"
hooks/package_installed.lua   # required: state of every request
hooks/package_install.lua     # required: install a batch
hooks/package_uninstall.lua   # for `mise bootstrap packages prune --manager zb`
test/run.sh                   # tests with a fake zb
.github/workflows/test.yml    # the same tests, then the real zb on a macOS runner
README.md
```

There is no `package_upgrade.lua` on purpose: without it mise calls `PackageInstall`,
and `zb install` already moves an installed formula to the current version.

## Facts: mise

Source: https://mise.jdx.dev/package-plugin-development.html and
https://mise.jdx.dev/plugin-lua-modules.html (Context7 id: `/jdx/mise`)

- `ctx.packages` is a batch of `{ name, version }`; `version` is nil for "latest".
- `PackageInstalled` returns `{ packages = {...} }` with one entry **per request**: the
  requested `name` unchanged, `state` = `"installed"` or `"missing"`, `version` when
  installed. No side effects, no prompts.
- `PackageInstall` must respect `ctx.dry_run`: print what it would do, change nothing.
- `ctx.update` is `true` for `apply --update`: run `zb update` once before the install.
  `upgrade` calls `PackageInstall` without it (checked with mise 2026.12.14); jdx/mise#17564
  makes it always `true` on `upgrade`, not released as of 2026.12.18. The hooks need no change.
- `error()` fails the whole batch. `print()` is shown as `mise [zb] ...`.
- Hooks must never use `sudo`.
- `cmd.exec(command, { env = {...} })` returns stdout. A non-zero exit raises a Lua error that
  includes stderr, so a failed `zb` fails the batch by itself: no `pcall`, no exit code checks.
- Plugin packages are applied last, after `[tools]`.

## Facts: zb 0.4.2

Source: `zb_cli/src/cli.rs` and `commands/list.rs` in https://github.com/zerobrewhq/zerobrew

- `zb list` prints `<name> <version>` per line, one space, no header, no `--json`.
  When nothing is installed it prints `No formulas installed.`
- `zb install <formulas...>` and `zb uninstall <formulas...>` take several names.
- Tap formulae are requested by full name: `user/tap/formula`.
- zb cannot install a chosen version, so `supports_version_pins = false`.
- `zb list` prints a tap formula by its full name (`brewsci/bio/tantan 51` in CI with the real zb;
  `install_name_for` in `zb_io/src/installer/install/plan.rs`). Match the full name only: a
  last-segment lookup would let a core `flux` count as `fluxcd/tap/flux`.
- `zb update` refreshes the cached formula index (`zb_cli/src/commands/update.rs`).

## Rules

- Smallest working version. No options, no config, no logging layer, no helpers used once.
- Validate every name against `^[%w@+._/-]+$` before it reaches a shell; otherwise `error()`.
  Pass names through `env`, never by building the command string.
- Install as one batch, not one `zb` call per package.
- Do not hide `zb` errors: a failed command must fail the batch.
- Code comments in English, explaining why. Answer the user in Russian.
- Separate what you verified by running it from what you assume.
- If the same step fails twice, stop and ask.

## Sandbox

The session runs inside srt (`srt-claude`). These limits are intentional; do not work around them.

- `/opt/zerobrew` is not writable. **Never run the real `zb install` or `zb uninstall`.**
  Test only with a fake `zb` placed first in `PATH`. The real one is exercised in GitHub Actions
  and by the owner on the host.
- Files matching `mise*.toml` cannot be written. If `mise.plugin.toml` needs a change,
  show the new content and ask the owner to edit it.
- `.git/config` and git hooks cannot be written. Do not touch the remotes.

## Git

Work in a branch, commit there, publish it and open a pull request against `master`.
Never push to `master` and never merge: the owner does that.

The repository is public: no private paths, hostnames, emails or tokens in any file.

## Tests

`test/run.sh` must pass locally before you call the work done; CI runs only on release tags
(see "CI"). `test/run.sh`:

1. creates a temp directory and sets `MISE_DATA_DIR`, `MISE_CONFIG_DIR`, `MISE_CACHE_DIR` and
   `MISE_STATE_DIR` inside it, so the owner's mise is never touched;
2. puts a fake `zb` first in `PATH` that answers `list` from a file and logs all other calls;
3. links the plugin with `mise plugins link zb <repo>` and writes the packages to
   `$MISE_CONFIG_DIR/config.toml` (do not name that directory `mise`, the sandbox blocks it);
4. checks:
   - an installed and a missing package get the right state;
   - a tap formula is found by its full name, and a core formula of the same short name does not count;
   - `--dry-run` never calls `install`;
   - several missing packages give exactly one `zb install` call;
   - a failing `zb install` gives a non-zero exit code;
   - an empty `zb` (`No formulas installed.`) reports everything as missing;
   - a name with shell characters is rejected and never reaches `zb`;
   - `prune` uninstalls only what mise installed and the config no longer declares;
   - `--update` gives one `zb update` before the one `zb install`, and nothing with `--dry-run`;
   - `upgrade` gives one `zb install` with the installed packages.

## CI

One workflow, one job on `macos-latest`, only on pushed tags `v*` (owner decision: the macOS
arm64 runner queue is too slow for every PR and push):

1. install mise with its official script and run `test/run.sh`;
2. install the real `zb` from https://github.com/texnocobra/zerobrew-nightly (`install.zsh`);
3. install the plugin as a user does, from `[bootstrap.plugins]` pinned to the full sha under test,
   then install one small core formula and one tap formula with a relocatable arm64 bottle
   (`hello`, `brewsci/bio/tantan`) through
   `mise bootstrap packages apply --manager zb --yes`, print `zb list`, check that both binaries
   run from `/opt/zerobrew/bin` and that `status` reports both as installed;
4. remove them from the config, run `prune --manager zb --yes`, check that the binaries are gone.

The job is capped at 20 minutes.

The runner is disposable, so this is the place for real installs. No secrets are needed;
set `permissions: contents: read`.
