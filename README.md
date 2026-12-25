# mise-zb

A [mise](https://mise.jdx.dev) package manager plugin that installs `[bootstrap.packages]`
with [zerobrew](https://github.com/zerobrewhq/zerobrew) (`zb`) into the shared `/opt/zerobrew`
prefix, the same way the built-in `brew:` manager works with Homebrew.

## Install

```toml
# ~/.config/mise/config.toml
[bootstrap.plugins]
zb = "https://github.com/texnocobra/mise-zb"

[bootstrap.packages]
"zb:ripgrep" = "latest"
"zb:fluxcd/tap/flux" = "latest"   # tap formulae by full name
```

```sh
mise bootstrap packages status                    # what is installed, what is missing
mise bootstrap packages apply --manager zb        # install the missing ones in one `zb install`
mise bootstrap packages prune --manager zb        # remove packages mise installed that no config declares
```

## Limitations

- No version pins: `zb` always installs the current version, so use `"latest"`.
  mise skips pinned requests with a warning.
- Plugin packages are applied after `[tools]`.
- `zb` must be in `PATH`. On a fresh Mac the zerobrew installer puts it in `~/.local/bin`:

  ```sh
  PATH="$HOME/.local/bin:$PATH" mise bootstrap
  ```

- macOS only. Packages live in `/opt/zerobrew`; mise never owns their files.

## Tests

`test/run.sh` runs the hooks against a fake `zb` in a throwaway mise home.
CI also installs and prunes a real formula with the real `zb`.
