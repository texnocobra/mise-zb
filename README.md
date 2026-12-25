# mise-zb

A [mise](https://mise.jdx.dev) package manager plugin that installs `[bootstrap.packages]`
with [zerobrew](https://github.com/zerobrewhq/zerobrew) (`zb`) into the shared `/opt/zerobrew`
prefix, the same way the built-in `brew:` manager works with Homebrew.

## Install

```toml
# ~/.config/mise/config.toml
[bootstrap.plugins]
zb = "https://github.com/texnocobra/mise-zb#v0.1.1"   # pin a tag

[bootstrap.packages]
"zb:ripgrep" = "latest"
"zb:fluxcd/tap/flux" = "latest"   # tap formulae by full name
```

```sh
mise bootstrap packages status                    # what is installed, what is missing
mise bootstrap packages apply --manager zb        # install the missing ones in one `zb install`
mise bootstrap packages apply --manager zb --update   # `zb update` first, then install
mise bootstrap packages upgrade --manager zb      # bring installed packages to the current version
mise bootstrap packages prune --manager zb        # remove packages mise installed that no config declares
```

Without a config entry, install the plugin from the command line:

```sh
mise plugins install package:zb 'https://github.com/texnocobra/mise-zb#v0.1.1'
```

To move to a new release, change the tag in the config and run `mise bootstrap plugins apply`
(mise 2026.12.16 and later; until you do, `mise bootstrap plugins status` shows `differs`).
On older mise, run `mise plugins update zb#<tag>`: a plain `mise plugins update zb` keeps the
pinned tag.

## Limitations

- No version pins: `zb` always installs the current version, so use `"latest"`.
  mise skips pinned requests with a warning. Homebrew keeps major versions as separate
  formulae instead: `"zb:python@3.15" = "latest"` stays on Python 3.15, while
  `"zb:ripgrep" = "latest"` has no such formula and follows the current release.
- Request formulae by their own name, not an alias: zb records `python3` as the formula it
  points to (`python@3.15` today), so `"zb:python3"` would always show as missing.
- Plugin packages are applied after `[tools]`.
- On mise 2026.12.18 and older, `upgrade` does not refresh the zb formula index (mise passes no
  update request to plugins there, fixed upstream in jdx/mise#17564); run `zb update` first.
- `prune` removes only packages that mise installed itself. Formulae you installed with `zb` stay.
- The hooks run `zb` with your environment, so `ZEROBREW_ROOT`, `ZEROBREW_PREFIX` and
  `ZEROBREW_DIR` from your shell apply.
- `zb` must be in `PATH`. On a fresh Mac the zerobrew installer puts it in `~/.local/bin`:

  ```sh
  PATH="$HOME/.local/bin:$PATH" mise bootstrap
  ```

- macOS only. Packages live in `/opt/zerobrew`; mise never owns their files.
- Runs the external program `zb`. Tested with mise 2026.12.14 and zb 0.4.2.

## Tests

`test/run.sh` runs the hooks against a fake `zb` in a throwaway mise home.
CI installs the plugin from git, then installs and prunes a core and a tap formula with the real `zb`.

## License

MIT, see [LICENSE](LICENSE).
