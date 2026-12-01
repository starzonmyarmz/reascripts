-- @description Render selected takes to MP3
-- @author Daniel Marino
-- @version 0.0.0
-- @changelog
--   - First version.
--
-- @link https://github.com/starzonmyarmz/reascripts
-- @about
--   # Render selected takes to MP3
--
--   Renders the active take of each selected item to its own 192 kbps MP3, through the track and master FX, into a folder you pick each time. The project's render settings are put back afterwards.
--
--   Install js_ReaScriptAPI for a folder browser; without it the script asks for a path and remembers the last one.
-- @provides
--   [main] .
--   lib/mp3_render.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local m = require("mp3_render")

local TITLE = "Render selected takes to MP3"
local RENDER_WITH_LAST_SETTINGS = 42230

local function ask_folder()
  local last = reaper.GetExtState(m.EXT_SECTION, m.EXT_KEY)
  if reaper.JS_Dialog_BrowseForFolder then
    local rv, path = reaper.JS_Dialog_BrowseForFolder("Render MP3s to", last)
    if rv ~= 1 then
      return nil
    end
    return m.normalize_folder(path)
  end
  local rv, path = reaper.GetUserInputs(TITLE, 1, "Folder:,extrawidth=320,separator=\n", last)
  if not rv then
    return nil
  end
  return m.normalize_folder(path, os.getenv("HOME") or os.getenv("USERPROFILE"))
end

local function snapshot()
  local s = { numbers = {}, strings = {} }
  for _, key in ipairs(m.NUMBER_KEYS) do
    s.numbers[key] = reaper.GetSetProjectInfo(0, key, 0, false)
  end
  for _, key in ipairs(m.STRING_KEYS) do
    local _, value = reaper.GetSetProjectInfo_String(0, key, "", false)
    s.strings[key] = value
  end
  return s
end

local function apply(s)
  for key, value in pairs(s.numbers) do
    reaper.GetSetProjectInfo(0, key, value, true)
  end
  for key, value in pairs(s.strings) do
    reaper.GetSetProjectInfo_String(0, key, value, true)
  end
end

local function main()
  if reaper.CountSelectedMediaItems(0) == 0 then
    reaper.MB("Select one or more items first.", TITLE, 0)
    return
  end

  local folder = ask_folder()
  if not folder then
    return
  end
  reaper.RecursiveCreateDirectory(folder, 0)
  reaper.SetExtState(m.EXT_SECTION, m.EXT_KEY, folder, true)

  local saved = snapshot()
  apply(m.render_settings(folder))
  local ok, err = pcall(reaper.Main_OnCommand, RENDER_WITH_LAST_SETTINGS, 0)
  apply(saved)
  if not ok then
    error(err)
  end
end

main()
