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

local function applescript_string(s)
  return '"' .. s:gsub('[\\"]', "\\%0") .. '"'
end

function M.choose_folder_script(prompt, last)
  local lines = {
    "activate",
    "set loc to path to desktop",
  }
  if last and last ~= "" then
    lines[#lines + 1] = "try"
    lines[#lines + 1] = "  set loc to (POSIX file " .. applescript_string(last) .. ") as alias"
    lines[#lines + 1] = "end try"
  end
  lines[#lines + 1] = "try"
  lines[#lines + 1] = "  return POSIX path of (choose folder with prompt "
    .. applescript_string(prompt)
    .. " default location loc)"
  lines[#lines + 1] = "on error number -128"
  lines[#lines + 1] = '  return ""'
  lines[#lines + 1] = "end try"
  return table.concat(lines, "\n") .. "\n"
end

-- Returns the folder, false when canceled, or nil when the picker failed.
function M.parse_choose_folder(output)
  local code, rest = (output or ""):match("^(%-?%d+)\n?(.*)$")
  if code ~= "0" then
    return nil
  end
  return M.normalize_folder(rest) or false
end

return M
