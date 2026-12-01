# ReaScripts

REAPER scripts by Daniel Marino, published with ReaPack.

## Scripts

- **[ReaRMG](docs/rearmg.md)**: writes random MIDI notes in a key over a time selection, or re-pitches selected notes. Seeded, with one-key re-rolls.
- **[Stockpot](docs/stockpot.md)** (experimental): masters your song toward a reference track with stock ReaEQ and ReaLimit, and explains every move.
- **[Render selected takes to MP3](docs/render-selected-takes-to-mp3.md)**: renders each selected item's active take to its own 192 kbps MP3 in a folder you pick, with or without the master FX.

## Install

1. Install [ReaPack](https://reapack.com), then restart REAPER.
2. In REAPER, open Extensions → ReaPack → Import repositories, and paste:
   ```
   https://starzonmyarmz.github.io/reascripts/index.xml
   ```
3. In Extensions → ReaPack → Browse packages, install the scripts you want.

Manual install: download the [latest release](https://github.com/starzonmyarmz/reascripts/releases/latest), copy its category folders (such as `MIDI Editor`, `Mastering` and `Rendering`) into REAPER's `Scripts` folder, then load each script from Actions → Load ReaScript.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## Vibe-coded

These scripts were written with [Claude Code](https://claude.com/claude-code). I designed them, steered every change and use them in REAPER, and the tests run on every push, but most of the code was written by an AI. Bug reports are welcome.

## License

[MIT](LICENSE)
