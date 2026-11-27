# ReaRMG

A REAPER script that writes random MIDI notes in a scale, with a seed and one-key re-rolls.

## Install

Download the latest version from [Releases](https://github.com/starzonmyarmz/rearmg/releases/latest).

## Develop

```sh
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

`scripts/release` shows the computed bump and the changelog, then commits, tags `vX.Y.Z` and pushes. Pass `patch`, `minor`, `major` or an exact version to override, and `--dry-run` to only look. The tag runs `.github/workflows/release.yml`.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## License

[MIT](LICENSE)
