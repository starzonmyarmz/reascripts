-- @description Stockpot
-- @author Daniel Marino
-- @version 0.0.0
-- @changelog
--   - First version.
--
-- @link https://github.com/starzonmyarmz/stockpot
-- @about
--   # Stockpot
--
--   A REAPER script that masters your song toward a reference track with stock ReaPlugs, and explains every move.
-- @provides
--   [main] .
--   lib/core.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local core = require("core")

reaper.Undo_BeginBlock()
reaper.ShowConsoleMsg(core.greeting("Stockpot") .. "\n")
reaper.Undo_EndBlock("Stockpot", -1)
