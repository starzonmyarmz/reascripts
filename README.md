# Stockpot

A REAPER script that masters your song toward a reference track with stock ReaPlugs, and explains every move.

## Install

1. In REAPER, open Extensions → ReaPack → Import repositories, and paste:
   ```
   https://starzonmyarmz.github.io/stockpot/index.xml
   ```
2. In Extensions → ReaPack → Browse packages, install **Stockpot**.

Manual install: download the [latest release](https://github.com/starzonmyarmz/stockpot/releases/latest), copy the `Mastering` folder into REAPER's `Scripts` folder, then load `Stockpot.lua` from Actions → Load ReaScript.

## Develop

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

## Releases

Versions follow [SemVer](https://semver.org), and the commits since the last release decide the bump:

| Commits since the last release | Bump |
|---|---|
| a `!` or `BREAKING CHANGE:` footer | major (minor before 1.0) |
| `feat` | minor |
| `fix`, `perf`, `revert` | patch |
| anything else | no release |

`scripts/release` shows the computed bump and the changelog, then commits, tags `vX.Y.Z` and pushes. Pass `patch`, `minor`, `major` or an exact version to override, and `--dry-run` to only look. `scripts/pre-release.sh` writes the version and changelog into the `@version` and `@changelog` headers of `Stockpot.lua`, which is what ReaPack reads. The tag runs `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages (Settings → Pages → Source: GitHub Actions).

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## License

[MIT](LICENSE)
