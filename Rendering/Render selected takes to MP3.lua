-- @description Render selected takes to MP3
-- @author Daniel Marino
-- @version 0.3.0
-- @changelog
--   Added:
--
--   - ReaRMG, the random MIDI generator, moved here from its own repository, which is gone. Install it from ReaScripts and remove the old repository. Your settings carry over, but assign your shortcuts again.
--   - Stockpot (experimental) masters a song toward a reference track: it matches the tone with ReaEQ and the loudness with ReaLimit, in one FX container on the master. Aim for one song or a folder of songs. A report explains every EQ move, what it couldn't reach, and checks for clipping, phase problems, DC offset and lossy references. Compare Original and Stockpot level-matched, so louder doesn't win.
--   - Render selected takes to MP3 opens the macOS folder browser to pick where the files go, without needing js_ReaScriptAPI, so ⌘D for the Desktop works.
--
--   Fixed:
--
--   - ReaPack's History tab shows release notes as plain text, without stray ### and  marks.
--
-- @link https://github.com/starzonmyarmz/reascripts/blob/main/docs/render-selected-takes-to-mp3.md
-- @about
--   # Render selected takes to MP3
--
--   Renders the active take of each selected item to its own 192 kbps MP3, into a folder you pick each time. The project's render settings are put back afterwards.
--
--   - Render selected takes to MP3: through the track and the master.
--   - Render selected takes to MP3 (no master FX): through the track, skipping the master.
--
--   On macOS it opens the system folder browser. Elsewhere, install js_ReaScriptAPI for a folder browser; without it the script asks for a path and remembers the last one.
-- @provides
--   [main] .
--   [main] Render selected takes to MP3 (no master FX).lua
--   lib/mp3_render.lua
--   lib/mp3_render_run.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

require("mp3_render_run")("Render selected takes to MP3", require("mp3_render").SOURCE_VIA_MASTER)
