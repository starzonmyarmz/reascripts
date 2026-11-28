# ReaRMG

Reaper Random MIDI Generator. A REAPER script that writes random MIDI notes in a scale, with a seed and one-key re-rolls.

<img src="docs/screenshot.jpg" alt="The ReaRMG panel: preset, key and range fields, nine knobs for length, rests, gate, leap, pull, motif, mutate, quantize and velocity, a seed field and a Re-roll button" width="400">

- **Generate** notes in a key over a time selection, as a singable line rather than random jumps.
- **Re-pitch** selected notes into a key and keep their rhythm.
- **Live** as you change settings. Close the panel to keep the notes, and one undo removes everything it wrote.
- **Seeded**, so a result you like can be reproduced. Press R to re-roll.
- No SWS needed.

## Install

1. In REAPER, open Extensions → ReaPack → Import repositories, and paste:
   ```
   https://starzonmyarmz.github.io/rearmg/index.xml
   ```
2. In Extensions → ReaPack → Browse packages, install **ReaRMG**.

It needs nothing else: no SWS, no ReaImGui.

Manual install: download the [latest release](https://github.com/starzonmyarmz/rearmg/releases/latest), copy the `MIDI Editor` folder into REAPER's `Scripts` folder, then load `ReaRMG.lua` from Actions → Load ReaScript.

## Use

Select some notes, run **ReaRMG**, and press R until you like what you hear. Space plays and stops while the panel has focus. Then close the panel with × or Esc. Don't like it after all? Undo.

What it works on depends on where you run it:

| Where | What happens |
|---|---|
| MIDI editor, notes selected | Re-pitches the selected notes |
| MIDI editor, no notes selected | Generates over the time selection, or the whole item |
| Arrange view, MIDI items selected | Generates over the time selection, or the whole item if the time selection misses it |
| Arrange view, a track and a time selection | Generates into the MIDI item there, or creates one |

Notes land on the MIDI editor's grid, swing included, so change the editor's grid to get triplets or 1/32s.

Three actions come with it, in both the Main and MIDI Editor sections:

| Action | Suggested shortcut |
|---|---|
| ReaRMG: the panel | Alt+R |
| ReaRMG - Re-roll: last settings, new seed, no panel | Shift+Alt+R |
| ReaRMG - Repeat last: last settings and seed, no panel | |

Drag a knob up or down to turn it, Shift-drag for fine control, and double-click it to reset. Right-click the panel to dock it or change its accent color.

When key snap is on in the MIDI editor, ReaRMG uses its key and scale. The presets (Melody, Bassline, Arp, Sparse pad) are a good place to start, and the presets menu's **Surprise me** randomizes the settings themselves.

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

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## Vibe-coded

ReaRMG was written with [Claude Code](https://claude.com/claude-code). I designed it, steered every change and use it in REAPER, and the tests run on every push, but most of the code was written by an AI. Bug reports are welcome.

## License

[MIT](LICENSE)
