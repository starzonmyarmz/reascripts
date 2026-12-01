local m = require("mp3_render")

test("normalize_folder trims spaces and quotes", function()
  eq(m.normalize_folder('  "/Users/me/Bounces"  '), "/Users/me/Bounces")
  eq(m.normalize_folder("'/Users/me/Bounces'"), "/Users/me/Bounces")
end)

test("normalize_folder expands ~ only at the start", function()
  eq(m.normalize_folder("~/Bounces", "/Users/me"), "/Users/me/Bounces")
  eq(m.normalize_folder("~", "/Users/me"), "/Users/me")
  eq(m.normalize_folder("/a/~b", "/Users/me"), "/a/~b")
  eq(m.normalize_folder("~/Bounces"), "~/Bounces")
end)

test("normalize_folder drops trailing separators but keeps root", function()
  eq(m.normalize_folder("/Users/me/Bounces//"), "/Users/me/Bounces")
  eq(m.normalize_folder("C:\\Bounces\\"), "C:\\Bounces")
  eq(m.normalize_folder("/"), "/")
end)

test("normalize_folder treats blank input as cancelled", function()
  eq(m.normalize_folder(nil), nil)
  eq(m.normalize_folder("   "), nil)
  eq(m.normalize_folder('""'), nil)
end)

test("choose_folder_script starts at the last folder, escaped", function()
  local s = m.choose_folder_script("Render MP3s to", '/Users/me/"Mixes"\\x')
  ok(s:find('POSIX file "/Users/me/\\"Mixes\\"\\\\x"', 1, true), s)
  ok(s:find('with prompt "Render MP3s to"', 1, true), s)
end)

test("choose_folder_script falls back to the Desktop without a last folder", function()
  local s = m.choose_folder_script("Render MP3s to", "")
  ok(s:find("path to desktop", 1, true), s)
  ok(not s:find("POSIX file", 1, true), s)
end)

test("parse_choose_folder tells a folder from a cancel from a failure", function()
  eq(m.parse_choose_folder("0\n/Users/me/Desktop/\n"), "/Users/me/Desktop")
  eq(m.parse_choose_folder("0\n\n"), false)
  eq(m.parse_choose_folder("0\n"), false)
  eq(m.parse_choose_folder("1\n"), nil)
  eq(m.parse_choose_folder(""), nil)
end)

test("render_settings renders selected items through master to MP3 only", function()
  local s = m.render_settings("/out", m.SOURCE_VIA_MASTER)
  eq(s.numbers.RENDER_SETTINGS, 64)
  eq(s.numbers.RENDER_ADDTOPROJ, 0)
  eq(s.strings.RENDER_FILE, "/out")
  eq(s.strings.RENDER_PATTERN, "$item")
  eq(s.strings.RENDER_FORMAT2, "", "no secondary format")
end)

test("render_settings skips the master for the no-master-FX action", function()
  eq(m.render_settings("/out", m.SOURCE_SKIP_MASTER).numbers.RENDER_SETTINGS, 32)
end)

test("render_settings only touches keys it saves and restores", function()
  local saved = {}
  for _, k in ipairs(m.NUMBER_KEYS) do
    saved[k] = true
  end
  for _, k in ipairs(m.STRING_KEYS) do
    saved[k] = true
  end
  local s = m.render_settings("/out", m.SOURCE_VIA_MASTER)
  for k in pairs(s.numbers) do
    ok(saved[k], k .. " is not restored")
  end
  for k in pairs(s.strings) do
    ok(saved[k], k .. " is not restored")
  end
end)

test("MP3 format blob is REAPER's l3pm sink at 192 kbps", function()
  local b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local bits = m.MP3_192_CBR:gsub("=", ""):gsub(".", function(c)
    local n = b64:find(c, 1, true) - 1
    local s = ""
    for i = 5, 0, -1 do
      s = s .. ((n >> i) & 1)
    end
    return s
  end)
  local bytes = {}
  for i = 1, #bits - 7, 8 do
    bytes[#bytes + 1] = tonumber(bits:sub(i, i + 7), 2)
  end
  eq(string.char(table.unpack(bytes, 1, 4)), "l3pm")
  eq(bytes[5], 192)
end)
