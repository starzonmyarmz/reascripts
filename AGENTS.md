# ReaRMG

A REAPER script that writes random MIDI notes in a scale, with a seed and one-key re-rolls.

## Commands

```sh
scripts/test                # Lua 5.4 syntax check and tests
scripts/release --dry-run   # what the next release would be
```

## Layout

- `MIDI Editor/`: the ReaPack package. reapack-index skips files at the repo root, so it has to live in a category folder.
  - `ReaRMG.lua`: the panel with live preview, drawn with REAPER's built-in `gfx`. Its header is the package's metadata (`@version`, `@changelog`, `@provides`).
  - `ReaRMG - Re-roll.lua`, `ReaRMG - Repeat last.lua`: headless actions.
  - `lib/ui.lua`: immediate-mode widgets on `gfx` (knobs, buttons, dropdowns, native menus) with Retina scaling.
  - `lib/core.lua`: scales, the PRNG and the generators. Pure Lua, no `reaper` calls.
  - `lib/settings.lua`: defaults, presets, ExtState encoding.
  - `lib/reaper_io.lua`: picks the target from context, reads and writes takes, snapshots, undo.
- `tests/`: `run.lua` runs every `test_*.lua`. `fake_reaper.lua` fakes the REAPER API calls `reaper_io` uses, and `test_dialog.lua` runs the panel for a few frames against a fake `gfx`.
- `scripts/`: release tooling (`release`, `version.sh`, `pre-release.sh`, `changelog-notes`, `check-changelog`) and `test`.

## Invariants and footguns

What was learned the hard way. Add to this list whenever something breaks in a way the code doesn't make obvious.

- Tags are always `v` + the exact version. A tag without the `v` never triggers the release workflow.
- REAPER runs Lua 5.4. Test with 5.4; Homebrew's `lua` is newer.
- Seeds must give the same notes everywhere, so randomness only comes from `core.rng`, never `math.random`. The golden values in `tests/test_core.lua` guard this. Changing the order generators draw numbers in changes every saved seed's result. That includes draws that look wasted: `core.generate` draws a velocity even for notes it then skips.
- Work in project QN, never seconds, so tempo changes stay on the grid.
- Every write restores the snapshot first. Re-pitch uses note indices read from the untouched take, and they're only valid against that state.
- Never write same-pitch overlapping notes. Generate is monophonic, and re-pitch excludes the pitches of overlapping neighbors.
- Lib files carry `@noindex` and are listed in `@provides` without `[main]`, so they stay out of the Action List.
- The version lives in `@version` in `ReaRMG.lua`, written by `scripts/pre-release.sh`. reapack-index makes a version from each commit that changes it, so never edit it by hand.
- ReaRMG depends on nothing but REAPER. Don't add ReaImGui, SWS or JS_ReaScriptAPI calls.
- With `gfx.ext_retina`, `gfx` coordinates are physical pixels. Lay out in logical pixels and convert through `ui.lua`, never call `gfx` drawing directly from the panel.
- The panel only redraws when its redraw signature in `frame()` changes. Anything new that affects what's drawn must go into that signature, or it won't show until something else changes.
- Knob bodies, knurling and track rings are drawn once into `gfx` image 32 and blitted. The cache keys on size only, so anything drawn there must not depend on the accent or the value.
- An item made with `CreateNewMIDIItemInProj` isn't selected, so the next resolve won't find it through the selection. Track-and-time-selection targets reuse a MIDI item on that track that covers the selection, or every re-roll stacks a new item on the last.
- `ui.menu` maps `gfx.showmenu`'s return value assuming separators (empty fields) aren't counted, as Lokasenna's GUI library does. If a menu choice ever lands one item off, that assumption is why.

## Conventions

- Conventional Commits with Title-Case scopes: `feat(Engine): …`. The body explains why.
- Tests ship in the same commit as the change. Pure logic is tested; the UI or host shell stays thin.
- A `feat`, `fix` or `perf` commit that someone using ReaRMG would notice adds a line under `## [Unreleased]` in `CHANGELOG.md`, in the same commit, written for them, not as a code summary.
- This repo is public. Keep real names, logins, paths and work data out of code, fixtures, docs, the changelog and commits.

## Releasing

Releases happen only when asked. Never bump, tag or publish on your own.

`scripts/release` works out the bump from commits since the last tag, finalizes the changelog, runs `scripts/pre-release.sh` to update the script header, commits `chore(Release): X.Y.Z`, tags `vX.Y.Z` and pushes. The tag triggers `.github/workflows/release.yml` and `.github/workflows/index.yml`.
