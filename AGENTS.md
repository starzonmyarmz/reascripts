# ReaRMG

A REAPER script that writes random MIDI notes in a scale, with a seed and one-key re-rolls.

## Commands

```sh
scripts/release --dry-run   # what the next release would be
```

## Layout

- `scripts/`: release tooling (`release`, `version.sh`, `changelog-notes`, `check-changelog`).

## Invariants and footguns

What was learned the hard way. Add to this list whenever something breaks in a way the code doesn't make obvious.

- Tags are always `v` + the exact version. A tag without the `v` never triggers the release workflow.

## Conventions

- Conventional Commits with Title-Case scopes: `feat(Engine): …`. The body explains why.
- Tests ship in the same commit as the change. Pure logic is tested; the UI or host shell stays thin.
- A `feat`, `fix` or `perf` commit that someone using ReaRMG would notice adds a line under `## [Unreleased]` in `CHANGELOG.md`, in the same commit, written for them, not as a code summary.
- This repo is public. Keep real names, logins, paths and work data out of code, fixtures, docs, the changelog and commits.

## Releasing

Releases happen only when asked. Never bump, tag or publish on your own.

`scripts/release` works out the bump from commits since the last tag, finalizes the changelog, commits `chore(Release): X.Y.Z`, tags `vX.Y.Z` and pushes. The tag triggers `.github/workflows/release.yml`.
