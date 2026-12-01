-- @noindex

local M = {}

M.EXT_SECTION = "starzonmyarmz_RenderTakesToMP3"
M.EXT_KEY = "last_folder"

M.MP3_192_CBR = "bDNwbcAAAAAAAAAAAAAAAP////8EAAAAwAAAAAAAAAA="

M.SOURCE_SKIP_MASTER = 32
M.SOURCE_VIA_MASTER = 64
M.BOUNDS_CUSTOM = 0

M.NUMBER_KEYS = { "RENDER_SETTINGS", "RENDER_BOUNDSFLAG", "RENDER_ADDTOPROJ" }
M.STRING_KEYS = { "RENDER_FILE", "RENDER_PATTERN", "RENDER_FORMAT", "RENDER_FORMAT2" }

function M.render_settings(folder, source)
  return {
    numbers = {
      RENDER_SETTINGS = source,
      RENDER_BOUNDSFLAG = M.BOUNDS_CUSTOM,
      RENDER_ADDTOPROJ = 0,
    },
    strings = {
      RENDER_FILE = folder,
      RENDER_PATTERN = "$item",
      RENDER_FORMAT = M.MP3_192_CBR,
      RENDER_FORMAT2 = "",
    },
  }
end

function M.normalize_folder(input, home)
  if not input then
    return nil
  end
  local path = input:match("^%s*(.-)%s*$")
  path = path:match('^"(.*)"$') or path:match("^'(.*)'$") or path
  if path == "" then
    return nil
  end
  if home and (path == "~" or path:sub(1, 2) == "~/") then
    path = home .. path:sub(2)
  end
  if #path > 1 then
    path = path:gsub("[/\\]+$", "")
  end
  return path
end

return M
