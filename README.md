# Stockpot

A REAPER script that masters your song toward a reference track with stock ReaPlugs, and explains every move.

Stockpot doesn't print a finished file. It builds a real ReaEQ and ReaLimit chain on your master and tells you what each move does and why. You get a solid starting point in one click, you learn from it, and the project opens on any REAPER install with nothing extra to buy.

- **Matches a reference:** the tone of its loudest 30 seconds, and its loudness.
- **Explains itself:** "Cut 2.5 dB at 300 Hz: muddier than the reference here."
- **Knows its limits:** EQ moves and limiting are capped. Anything bigger is reported as something to fix in the mix.
- **Honest A/B:** compare with Original level-matched, so louder doesn't win.
- **Safe to re-run:** it replaces its own chain, puts it after your master FX, restores your render settings, and one undo removes everything.
- Stock plugins only. No ReaImGui, no SWS.

It doesn't mix for you. Mastering only, for now.

## Install

1. In REAPER, open Extensions → ReaPack → Import repositories, and paste:
   ```
   https://starzonmyarmz.github.io/stockpot/index.xml
   ```
2. In Extensions → ReaPack → Browse packages, install **Stockpot**.

It needs REAPER 7.06 or newer and nothing else.

Manual install: download the [latest release](https://github.com/starzonmyarmz/stockpot/releases/latest), copy the `Mastering` folder into REAPER's `Scripts` folder, then load `Stockpot.lua` from Actions → Load ReaScript.

## Use

1. Run **Stockpot** from the Action List.
2. Choose a reference: a finished song you'd like yours to sound like. A WAV or FLAC is best, since streaming rips lose top end.
3. Press **Master to reference**. Stockpot renders your mix, listens, builds the chain and renders again to check. A time selection limits it to that part of the song.
4. Read the report, then press **Original** and **Stockpot** (or A) to compare. Space plays and stops.

To aim for a sound rather than one song, set **Aim for** to **A folder of songs** and pick any song in a folder. Stockpot averages up to 20 of them into one target.

| Control | What it does |
|---|---|
| Loudness | Match the reference, or a fixed -14, -11 or -9 LUFS, measured on the loudest 30 seconds |
| EQ limit | The most any one EQ move may boost or cut (default ±4 dB) |
| Limiting | The most the limiter may squash the loudest peak (default 3 dB) |
| Ceiling | The highest true peak allowed (default -1 dBTP) |

Everything Stockpot adds is in one FX container on the master called **Stockpot master**: two ReaEQs for tone, ReaLimit, and a ReaEQ that only does the A/B level match. Open it, look and tweak. Right-click the panel to remove it, dock the panel or change its color.

If something doesn't work, [open an issue](https://github.com/starzonmyarmz/stockpot/issues) with your REAPER version and the message Stockpot showed.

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

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## Vibe-coded

Stockpot was written with [Claude Code](https://claude.com/claude-code). I designed it and steer every change, and the tests run on every push, but most of the code was written by an AI. Bug reports are welcome.

## License

[MIT](LICENSE)
