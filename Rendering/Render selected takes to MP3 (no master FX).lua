-- @noindex

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

require("mp3_render_run")("Render selected takes to MP3 (no master FX)", require("mp3_render").SOURCE_SKIP_MASTER)
