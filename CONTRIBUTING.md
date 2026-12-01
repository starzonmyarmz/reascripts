# Contributing to ReaRMG

## Develop

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

`MIDI Editor/lib/core.lua` is plain Lua with no REAPER calls, so it runs under `lua` for tests. `tests/fake_reaper.lua` stands in for the REAPER API in the I/O tests.

## Releases

Versions follow [SemVer](https://semver.org), and the commits since the last release decide the bump:

| Commits since the last release | Bump |
|---|---|
| a `!` or `BREAKING CHANGE:` footer | major (minor before 1.0) |
| `feat` | minor |
| `fix`, `perf`, `revert` | patch |
| anything else | no release |

`scripts/release` shows the computed bump and the changelog, then commits, tags `vX.Y.Z` and pushes. `scripts/pre-release.sh` writes the version and changelog into the `@version` and `@changelog` headers of `ReaRMG.lua`, which is what ReaPack reads. The tag runs `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages.
