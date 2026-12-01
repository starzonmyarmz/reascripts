-- @noindex

local m = require("mp3_render")

local RENDER_WITH_LAST_SETTINGS = 42230

local function is_mac()
  local os_name = reaper.GetOS()
  return os_name:find("OSX") or os_name:find("macOS")
end

local function choose_folder_mac(last)
  local script = os.tmpname()
  local f = io.open(script, "w")
  if not f then
    os.remove(script)
    return nil
  end
  f:write(m.choose_folder_script("Render MP3s to", last))
  f:close()
  local output = reaper.ExecProcess('/usr/bin/osascript "' .. script .. '"', 0)
  os.remove(script)
  return m.parse_choose_folder(output)
end

local function ask_folder(title)
  local last = reaper.GetExtState(m.EXT_SECTION, m.EXT_KEY)
  if is_mac() then
    local folder = choose_folder_mac(last)
    if folder ~= nil then
      return folder or nil
    end
  end
  if reaper.JS_Dialog_BrowseForFolder then
    local rv, path = reaper.JS_Dialog_BrowseForFolder("Render MP3s to", last)
    if rv ~= 1 then
      return nil
    end
    return m.normalize_folder(path)
  end
  local rv, path = reaper.GetUserInputs(title, 1, "Folder:,extrawidth=320,separator=\n", last)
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

return function(title, source)
  if reaper.CountSelectedMediaItems(0) == 0 then
    reaper.MB("Select one or more items first.", title, 0)
    return
  end

  local folder = ask_folder(title)
  if not folder then
    return
  end
  reaper.RecursiveCreateDirectory(folder, 0)
  reaper.SetExtState(m.EXT_SECTION, m.EXT_KEY, folder, true)

  local saved = snapshot()
  apply(m.render_settings(folder, source))
  local ok, err = pcall(reaper.Main_OnCommand, RENDER_WITH_LAST_SETTINGS, 0)
  apply(saved)
  if not ok then
    error(err)
  end
end
