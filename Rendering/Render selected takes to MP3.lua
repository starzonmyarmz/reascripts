-- @description Render selected takes to MP3
-- @author Daniel Marino
-- @version 0.1.0
-- @changelog
--   ### Added
--
--   - **Render selected takes to MP3**: renders each selected item to its own 192 kbps MP3, through the track and master FX, into a folder you pick. Your project's render settings stay as they were.
--   - **Render selected takes to MP3 (no master FX)**: the same, but skipping the master, so a master limiter doesn't end up in the files.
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
