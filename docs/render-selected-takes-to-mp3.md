# Render selected takes to MP3

Renders the active take of each selected item to its own 192 kbps MP3 into a folder you pick. Each file is named after its take and goes through the track and master FX. Your project's render settings stay as they were.

**Render selected takes to MP3 (no master FX)** does the same but skips the master, for when a limiter or other master processing shouldn't end up in the files. The track's fader and FX still apply.

## Install

Add the ReaScripts repository as the [README](../README.md#install) describes, then install **Render selected takes to MP3** from Extensions → ReaPack → Browse packages. It comes with both actions.

On macOS the script opens the system folder browser, starting at the last folder you picked, so shortcuts like ⌘D for the Desktop work. On Windows and Linux you get a folder browser with [js_ReaScriptAPI](https://forum.cockos.com/showthread.php?t=212174) installed. Without it, the script asks for a path and remembers the last one.

## Use

Select the items, run the action, and pick a folder. When a file with the same name is already there, REAPER adds `-001` rather than replacing it.

To run it from the item right-click menu, open Options → Customize menus/toolbars, choose **Media item context**, and add the action **Script: Render selected takes to MP3.lua**.
