# Stockpot

A REAPER script that masters your song toward a reference track with stock ReaPlugs, and explains every move.

## Commands

```sh
scripts/test                # Lua 5.4 syntax check and tests, outside REAPER
scripts/release --dry-run   # what the next release would be
```

In REAPER, `tools/self-test.lua` (load it by hand from Actions → Load ReaScript) checks every REAPER behavior the code relies on that the tests can't reach, and prints the results to the console. Run it after REAPER updates, and extend it whenever the code starts relying on another undocumented REAPER behavior.

## Layout

- `Mastering/`: the ReaPack package. reapack-index skips files at the repo root, so it has to live in a category folder.
  - `Stockpot.lua`: the panel, drawn with REAPER's built-in `gfx`. Its header is the package's metadata (`@version`, `@changelog`, `@provides`).
  - `lib/ui.lua`: immediate-mode widgets on `gfx`, shared with ReaRMG. Change it in both, or not at all.
  - `lib/dsp.lua`: FFT, mid/side spectra, the BS.1770 loudness meter, loudness range, loudest section. Pure Lua.
  - `lib/eqfit.lua`: RBJ biquad responses, the shelf-plus-peaks fit, mix-problem detection, and the sentences that explain each move. Pure Lua.
  - `lib/analysis.lua`: turns a sample reader into a profile (loudness, loudest 30 s, spectra) and compares profiles. Pure Lua.
  - `lib/plan.lua`: limiter drive and gain-reduction cap, mix checks, reminders. Pure Lua.
  - `lib/report.lua`, `lib/params.lua`, `lib/settings.lua`: the report, value parsing and the 0–1 binary search, saved settings.
  - `lib/reaper_io.lua`: everything that touches REAPER: rendering, reading audio, building the chain, setting parameters, A/B.
  - `lib/engine.lua`: one mastering run as a coroutine that yields progress. It uses `reaper_io` and the pure modules.
- `tests/`: `run.lua` runs every `test_*.lua` in the folder. `test_engine.lua` runs whole passes against a fake `reaper_io`, and `test_panel.lua` drives the panel with fake `gfx` and `reaper`.
- `tools/self-test.lua`: the in-REAPER check of the container, ReaEQ and ReaLimit mappings, and Stockpot's loudness against REAPER's. Dev-only: `.reapack-index.conf` ignores `tools/`, so it never ships.
- `scripts/`: release tooling (`release`, `version.sh`, `pre-release.sh`, `changelog-notes`, `check-changelog`) and `test`.

## How a run works

1. Profile the reference (or every song in the target folder, averaged). Profiles are cached per path while the panel is open.
2. Bypass any existing Stockpot chain, render the master over the time selection (or the whole project), and profile it.
3. Fit the smoothed, midrange-centered difference with a low shelf, a high shelf and up to four peaks, each capped. What's left over the threshold is reported as a mix problem, not EQ'd.
4. Rebuild the `Stockpot master` container at the end of the master chain: two ReaEQs for tone, ReaLimit, and a ReaEQ used only for its gain as the A/B level match.
5. Render just the loudest 30 seconds up to three times, adjusting limiter drive until it lands within 0.3 LU of the target or hits the gain-reduction cap.
6. Render the whole master again for the after numbers, then make one undo point.

## Invariants and footguns

What was learned the hard way. Add to this list whenever something breaks in a way the code doesn't make obvious.

- Tags are always `v` + the exact version. A tag without the `v` never triggers the release workflow.
- REAPER runs Lua 5.4. Test with 5.4, which `scripts/test` checks.
- The version lives in `@version` in `Stockpot.lua`, written by `scripts/pre-release.sh`. reapack-index makes a version from each commit that changes it, so never edit it by hand.
- Lib files carry `@noindex` and are listed in `@provides` without `[main]`, so they stay out of the Action List.
- A run spans many `defer` calls, so it can't use `Undo_BeginBlock`/`Undo_EndBlock`. It changes the project without undo points and calls `Undo_OnStateChange2` once at the end, success or failure, so one undo returns to before the run.
- Render settings are the user's. `engine.run` saves every `RENDER_*` key it touches and restores them even when the run fails or is canceled. Add any new key to both lists in `reaper_io.lua`.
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
- Tests ship in the same commit as the change. Pure logic is tested; the UI or host shell stays thin.
- A `feat`, `fix` or `perf` commit that someone using Stockpot would notice adds a line under `## [Unreleased]` in `CHANGELOG.md`, in the same commit, written for them, not as a code summary.
- This repo is public. Keep real names, logins, paths and work data out of code, fixtures, docs, the changelog and commits.
- Commercial songs never go in the repo, tests or demos. Use your own songs or Creative Commons multitracks.

## Releasing

Releases happen only when asked. Never bump, tag or publish on your own.

`scripts/release` works out the bump from commits since the last tag, finalizes the changelog, runs `scripts/pre-release.sh` to update the script header, commits `chore(Release): X.Y.Z`, tags `vX.Y.Z` and pushes. The tag triggers `.github/workflows/release.yml` and `.github/workflows/index.yml`, which publishes the ReaPack index to GitHub Pages.
