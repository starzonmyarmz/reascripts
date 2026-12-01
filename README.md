# ReaScripts

REAPER scripts by Daniel Marino, published with ReaPack.

## Scripts

### Render selected takes to MP3

Renders the active take of each selected item to its own 192 kbps MP3 into a folder you pick. Each file is named after its take and goes through the track and master FX. Your project's render settings stay as they were.

**Render selected takes to MP3 (no master FX)** does the same but skips the master, for when a limiter or other master processing shouldn't end up in the files. The track's fader and FX still apply.

With [js_ReaScriptAPI](https://forum.cockos.com/showthread.php?t=212174) installed you get a folder browser. Without it, the script asks for a path and remembers the last one.

To run it from the item right-click menu, open Options → Customize menus/toolbars, choose **Media item context**, and add the action **Script: Render selected takes to MP3.lua**.

## Install

1. In REAPER, open Extensions → ReaPack → Import repositories, and paste:
   ```
   https://starzonmyarmz.github.io/reascripts/index.xml
   ```
2. In Extensions → ReaPack → Browse packages, install the scripts you want.

Manual install: download the [latest release](https://github.com/starzonmyarmz/reascripts/releases/latest), copy its category folders (such as `Rendering`) into REAPER's `Scripts` folder, then load each script from Actions → Load ReaScript.

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version.

## License

[MIT](LICENSE)
