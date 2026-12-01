# ReaScripts

REAPER scripts by Daniel Marino, published with ReaPack.

## Commands

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

## Layout

- One ReaPack index, many packages. Each package is a script in a category folder (`Rendering/`, …), since reapack-index skips files at the repo root. A script's header is its package's metadata (`@version`, `@changelog`, `@provides`).
  - `Rendering/Render selected takes to MP3.lua`: renders each selected item's active take to a 192 kbps MP3, then restores the project's render settings. `(no master FX).lua` is a second action in the same package. Both are thin entry points into `lib/mp3_render_run.lua` (the REAPER shell) and `lib/mp3_render.lua` (pure settings).
  - `<Category>/lib/`: modules the scripts `require`, one per package, named after it. Pure logic has no `reaper` calls, so it runs under plain `lua`.
- `tests/`: `run.lua` runs every `test_*.lua` in the folder, with tiny `test`, `eq`, `near` and `ok` helpers.
- `scripts/`: release tooling (`release`, `version.sh`, `pre-release.sh`, `changelog-notes`, `check-changelog`) and `test`.

## Invariants and footguns

What was learned the hard way. Add to this list whenever something breaks in a way the code doesn't make obvious.

- Tags are always `v` + the exact version. A tag without the `v` never triggers the release workflow.
- REAPER runs Lua 5.4. Test with 5.4, which `scripts/test` checks.
- Every script shares the repo's version. `scripts/pre-release.sh` writes it into each script's `@version`. reapack-index makes a version from each commit that changes it, so never edit it by hand.
- Scripts that change render settings save every key they set and put them back after rendering, including `RENDER_FORMAT2`, or the user's next render silently uses the script's settings.
- `RENDER_SETTINGS` 32 ("Selected media items") is not a dry take: it still goes through the track's fader and FX, and only skips the master. 64 adds the master.
- Rendering with action 42230 blocks until it finishes. When a file already exists, REAPER adds a `-001` suffix rather than asking.
- Lib files carry `@noindex` and are listed in `@provides` without `[main]`, so they stay out of the Action List.
- Every change to the project ends in one undo point, so one undo takes it back: `Undo_BeginBlock`/`Undo_EndBlock` around synchronous work, or a single `Undo_OnStateChange2` at the end of work spread over `defer` calls.

## Conventions

- Conventional Commits with Title-Case scopes: `feat(Engine): …`. The body explains why.
- This repo is built from project-kit. The README keeps the kit's layout, releases are tagged `vX.Y.Z`, and the README screenshot has a drop shadow. Before adding infrastructure (CI, release scripts, tooling), check what project-kit already provides, and fix gaps in the kit rather than only here.
- Read a file with the Read tool, not `cat`, before editing it.
- Tests ship in the same commit as the change. Pure logic is tested; the UI or host shell stays thin.
- A `feat`, `fix` or `perf` commit that someone using ReaScripts would notice adds a line under `## [Unreleased]` in `CHANGELOG.md`, in the same commit, written for them, not as a code summary.
- This repo is public. Keep real names, logins, paths and work data out of code, fixtures, docs, the changelog and commits.

## Releasing

Releases happen only when asked. Never bump, tag or publish on your own.

`scripts/release` works out the bump from commits since the last tag, finalizes the changelog, runs `scripts/pre-release.sh` to update the script header, commits `chore(Release): X.Y.Z`, tags `vX.Y.Z` and pushes. The tag triggers `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages.
