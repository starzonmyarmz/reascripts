-- @noindex

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local core = require("rearmg_core")
local settings = require("rearmg_settings")
local rio = require("rearmg_reaper_io")

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
s.seed = core.new_seed(rio.entropy())
rio.apply_editor_key(s)
if rio.run_headless(s) then
  settings.save_last(s)
end
reaper.defer(function() end)
