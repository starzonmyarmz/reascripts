# Contributing to Stockpot

## Develop

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

After a REAPER update, load `tools/self-test.lua` from Actions → Load ReaScript and run it. It checks the REAPER behavior the tests can't reach: the FX container, ReaEQ and ReaLimit parameters, and Stockpot's loudness against REAPER's. It isn't part of the ReaPack package.

The analysis, EQ fitting and loudness planning in `Mastering/lib` are plain Lua with no REAPER calls, so they run under `lua` for tests. `tests/test_engine.lua` runs whole mastering passes against a fake REAPER layer.

## Releases

Versions follow [SemVer](https://semver.org), and the commits since the last release decide the bump:

| Commits since the last release | Bump |
|---|---|
| a `!` or `BREAKING CHANGE:` footer | major (minor before 1.0) |
| `feat` | minor |
| `fix`, `perf`, `revert` | patch |
| anything else | no release |

`scripts/release` shows the computed bump and the changelog, then commits, tags `vX.Y.Z` and pushes. Pass `patch`, `minor`, `major` or an exact version to override, and `--dry-run` to only look. `scripts/pre-release.sh` writes the version and changelog into the `@version` and `@changelog` headers of `Stockpot.lua`, which is what ReaPack reads. The tag runs `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages (Settings → Pages → Source: GitHub Actions).
