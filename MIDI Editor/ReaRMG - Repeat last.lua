-- @noindex

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local settings = require("rearmg_settings")
local rio = require("rearmg_reaper_io")

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
rio.apply_editor_key(s)
rio.run_headless(s)
reaper.defer(function() end)
