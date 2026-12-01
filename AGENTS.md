# ReaScripts

REAPER scripts by Daniel Marino, published with ReaPack.

## Commands

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

In REAPER, `tools/self-test.lua` (load it by hand from Actions → Load ReaScript) checks every REAPER behavior Stockpot relies on that the tests can't reach, and prints the results to the console. Run it after REAPER updates, and extend it whenever the code starts relying on another undocumented REAPER behavior.

## Layout

- One ReaPack index, many packages. Each package is a script in a category folder (`Rendering/`, …), since reapack-index skips files at the repo root. A script's header is its package's metadata (`@version`, `@changelog`, `@provides`).
  - `MIDI Editor/ReaRMG.lua`: random MIDI generator, a panel with live preview drawn with REAPER's built-in `gfx`. `ReaRMG - Re-roll.lua` and `ReaRMG - Repeat last.lua` are headless actions in the same package. It moved here from its own repo with its history.
    - `lib/rearmg_ui.lua`: immediate-mode widgets on `gfx` (knobs, buttons, dropdowns, native menus) with Retina scaling.
    - `lib/rearmg_core.lua`: scales, the PRNG and the generators. Pure Lua.
    - `lib/rearmg_settings.lua`: defaults, presets, ExtState encoding.
    - `lib/rearmg_reaper_io.lua`: picks the target from context, reads and writes takes, snapshots, undo.
  - `Mastering/Stockpot.lua` (experimental): masters toward a reference with stock ReaEQ and ReaLimit, in a panel drawn with `gfx`. It moved here from its own repo with its history. Its modules are `stockpot_`-prefixed in `Mastering/lib/`:
    - `ui`: the same immediate-mode widgets as `rearmg_ui.lua`. Change both, or neither.
    - `dsp`: FFT, mid/side spectra, the BS.1770 loudness meter, loudness range, loudest section. Pure Lua.
    - `eqfit`: RBJ biquad responses, the shelf-plus-peaks fit, mix-problem detection, and the sentences that explain each move. Pure Lua.
    - `analysis`: turns a sample reader into a profile (loudness, loudest 30 s, spectra) and compares profiles. Pure Lua.
    - `plan`: limiter drive and gain-reduction cap, mix checks, reminders. Pure Lua.
    - `report`, `params`, `settings`: the report, value parsing and the 0–1 binary search, saved settings.
    - `reaper_io`: everything that touches REAPER: rendering, reading audio, building the chain, setting parameters, A/B.
    - `engine`: one mastering run as a coroutine that yields progress. It uses `reaper_io` and the pure modules.
  - `Rendering/Render selected takes to MP3.lua`: renders each selected item's active take to a 192 kbps MP3, then restores the project's render settings. `(no master FX).lua` is a second action in the same package. Both are thin entry points into `lib/mp3_render_run.lua` (the REAPER shell) and `lib/mp3_render.lua` (pure settings).
  - `<Category>/lib/`: modules the scripts `require`, prefixed with their package's name, since every package in a category installs into the same `lib` folder. Pure logic has no `reaper` calls, so it runs under plain `lua`.
- `docs/`: one page per package (`rearmg.md`, …), which its `@link` points to. The README lists the packages and links to them.
- `tests/`: `run.lua` runs every `test_*.lua` in the folder, with tiny `test`, `eq`, `near` and `ok` helpers. Test files are prefixed like the modules (`test_rearmg_core.lua`). `fake_reaper.lua` fakes the REAPER API calls `rearmg_reaper_io` uses, and `test_rearmg_dialog.lua` runs the panel for a few frames against a fake `gfx`. `test_stockpot_engine.lua` runs whole passes against a fake `stockpot_reaper_io`, and `test_stockpot_panel.lua` drives the panel with fake `gfx` and `reaper`.
- `tools/self-test.lua`: Stockpot's in-REAPER check of the container, ReaEQ and ReaLimit mappings, and its loudness against REAPER's. Dev-only: `.reapack-index.conf` ignores `tools/`, so it never ships.
- `scripts/`: release tooling (`release`, `version.sh`, `pre-release.sh`, `changelog-notes`, `check-changelog`) and `test`.

## Invariants and footguns

What was learned the hard way. Add to this list whenever something breaks in a way the code doesn't make obvious.

- Tags are always `v` + the exact version. A tag without the `v` never triggers the release workflow.
- REAPER runs Lua 5.4. Test with 5.4, which `scripts/test` checks.
- Every script shares the repo's version. `scripts/pre-release.sh` writes it into each script's `@version`. reapack-index makes a version from each commit that changes it, so never edit it by hand.
- The current version is the highest of the last tag and every script's `@version` (`scripts/version.sh`), so a script brought in from elsewhere never gets a lower version than the one people have installed.
- A package is any script one folder deep with an `@version` header. The release scripts find them through git, and `tests/run.lua` puts every `*/lib` on its path, so a new category needs no registering. `tests/` and `tools/` are skipped. Keep `@version` out of lib files, or releases will version them.
- Scripts that change render settings save every key they set and put them back after rendering, including `RENDER_FORMAT2`, or the user's next render silently uses the script's settings.
- `RENDER_SETTINGS` 32 ("Selected media items") is not a dry take: it still goes through the track's fader and FX, and only skips the master. 64 adds the master.
- Rendering with action 42230 blocks until it finishes. When a file already exists, REAPER adds a `-001` suffix rather than asking.
- Lib files carry `@noindex` and are listed in `@provides` without `[main]`, so they stay out of the Action List.
- Every change to the project ends in one undo point, so one undo takes it back: `Undo_BeginBlock`/`Undo_EndBlock` around synchronous work, or a single `Undo_OnStateChange2` at the end of work spread over `defer` calls.

### ReaRMG

- Seeds must give the same notes everywhere, so randomness only comes from `core.rng`, never `math.random`. The golden values in `tests/test_rearmg_core.lua` guard this. Changing the order generators draw numbers in changes every saved seed's result. That includes draws that look wasted: `core.generate` draws a velocity even for notes it then skips.
- Work in project QN, never seconds, so tempo changes stay on the grid.
- Every write restores the snapshot first. Re-pitch uses note indices read from the untouched take, and they're only valid against that state.
- Never write same-pitch overlapping notes. Generate is monophonic, and re-pitch excludes the pitches of overlapping neighbors.
- ReaRMG depends on nothing but REAPER. Don't add ReaImGui, SWS or JS_ReaScriptAPI calls.
- Its ExtState section stays `ReaRMG`, so settings from the old repo's installs carry over.
- With `gfx.ext_retina`, `gfx` coordinates are physical pixels. Lay out in logical pixels and convert through `rearmg_ui.lua`, never call `gfx` drawing directly from the panel.
- The panel only redraws when its redraw signature in `frame()` changes. Anything new that affects what's drawn must go into that signature, or it won't show until something else changes.
- Knob bodies, knurling and track rings are drawn once into `gfx` image 32 and blitted. The cache keys on size only, so anything drawn there must not depend on the accent or the value.
- An item made with `CreateNewMIDIItemInProj` isn't selected, so the next resolve won't find it through the selection. Track-and-time-selection targets reuse a MIDI item on that track that covers the selection, or every re-roll stacks a new item on the last.
- `ui.menu` maps `gfx.showmenu`'s return value assuming separators (empty fields) aren't counted, as Lokasenna's GUI library does. If a menu choice ever lands one item off, that assumption is why.

### Stockpot

A run: profile the reference (or every song in the target folder, averaged; cached per path while the panel is open). Bypass any existing Stockpot chain, render the master over the time selection or the whole project, and profile it. Fit the smoothed, midrange-centered difference with a low shelf, a high shelf and up to four peaks, each capped; what's left over the threshold is reported as a mix problem. Rebuild the `Stockpot master` container at the end of the master chain: two ReaEQs for tone, ReaLimit, and a ReaEQ used only for its gain as the A/B level match. Render the loudest 30 seconds up to three times, adjusting limiter drive until it lands within 0.3 LU of the target or hits the gain-reduction cap. Render the whole master again for the after numbers, then make one undo point.

- It's experimental: say so wherever it's listed (`@description`, `@about`, its docs page, the README). Drop the label only when asked.
- Render settings are the user's. `engine.run` saves every `RENDER_*` key it touches and restores them even when the run fails or is canceled. Add any new key to both lists in `stockpot_reaper_io.lua`.
- Audio accessors return samples from before FX, so a master-track accessor can't hear the master chain. Render to a WAV and read it back through a temporary track and take, which `rio.open` removes when it closes.
- Never write ReaPlug state chunks. Set parameters through `TrackFX_FormatParamValue` and the binary search in `params.find`, which works on the text REAPER shows, not on 0–1 values.
- ReaEQ bands are found with `TrackFX_GetEQParam` (band type, band index, parameter type), never by parameter number or name. A fresh ReaEQ has a low shelf, two bands, a high shelf and a high-pass (REAPER 7.86). Stockpot never changes band types, so it relies on that layout, and switches off every band it doesn't use, the high-pass included.
- ReaEQ reports several parameters as master gain (band type -1), and some are toggles that format as words ("normal", "enabled"). The output gain is the one named Gain whose values parse as numbers. ReaEQ's Q parameter formats as bandwidth in octaves, 0 to 4, with no unit.
- Re-running must replace the chain, never stack a second one. The container is found by its `renamed_name`, `Stockpot master`, and its children by theirs.
- The A/B level match lives in its own ReaEQ's gain, not on the tone EQs, so turning Original on and off never touches the tone settings. Closing the panel always sets it back to 0 dB.
- The limiter loop changes only drive. Don't model ReaLimit; measure it.
- Stockpot depends on nothing but REAPER 7.06+. Don't add ReaImGui, SWS or JS_ReaScriptAPI calls.
- Seconds in `RENDER_STARTPOS`/`RENDER_ENDPOS` are project time; profile section starts are relative to the render. Add the render start before rendering a section.

## Conventions

- Conventional Commits with Title-Case scopes: `feat(Engine): …`. The body explains why.
- This repo is built from project-kit. The README keeps the kit's layout, releases are tagged `vX.Y.Z`, and the README screenshot has a drop shadow. Before adding infrastructure (CI, release scripts, tooling), check what project-kit already provides, and fix gaps in the kit rather than only here.
- Read a file with the Read tool, not `cat`, before editing it.
- Tests ship in the same commit as the change. Pure logic is tested; the UI or host shell stays thin.
- A `feat`, `fix` or `perf` commit that someone using ReaScripts would notice adds a line under `## [Unreleased]` in `CHANGELOG.md`, in the same commit, written for them, not as a code summary.
- This repo is public. Keep real names, logins, paths and work data out of code, fixtures, docs, the changelog and commits.
- Commercial songs never go in the repo, tests or demos. Use your own songs or Creative Commons multitracks.

## Releasing

Releases happen only when asked. Never bump, tag or publish on your own.

`scripts/release` works out the bump from commits since the last tag, finalizes the changelog, runs `scripts/pre-release.sh` to update the script header, commits `chore(Release): X.Y.Z`, tags `vX.Y.Z` and pushes. The tag triggers `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages.
