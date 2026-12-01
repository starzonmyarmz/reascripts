-- @noindex

local plan = require("stockpot_plan")

local M = {}

M.SECTION = "Stockpot"

M.DEFAULTS = {
  source = "file",
  reference = "",
  folder = "",
  loudness = "reference",
  eq_cap = plan.DEFAULTS.eq_cap,
  max_gr = plan.DEFAULTS.max_gr,
  ceiling10 = math.floor(plan.DEFAULTS.ceiling * 10 + 0.5),
}

M.LOUDNESS = {
  { id = "reference", name = "Match the reference" },
  { id = "-14", name = "-14 LUFS (streaming)" },
  { id = "-11", name = "-11 LUFS" },
  { id = "-9", name = "-9 LUFS (loud)" },
}

local function escape(s)
  return (tostring(s):gsub("[%%;=]", function(c)
    return string.format("%%%02X", c:byte())
  end))
end

local function unescape(s)
  return (s:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end))
end

function M.encode(t)
  local keys = {}
  for k in pairs(t) do
    keys[#keys + 1] = k
  end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    parts[#parts + 1] = escape(k) .. "=" .. escape(t[k])
  end
  return table.concat(parts, ";")
end

function M.decode(s)
  local t = {}
  for pair in (s or ""):gmatch("[^;]+") do
    local k, v = pair:match("^([^=]*)=(.*)$")
    if k then
      t[unescape(k)] = unescape(v)
    end
  end
  return t
end

local function clamp_int(v, lo, hi, default)
  local n = math.tointeger(tonumber(v))
  if not n then
    return default
  end
  return math.max(lo, math.min(hi, n))
end

function M.sanitize(t)
  local s = {}
  s.source = (t.source == "folder") and "folder" or "file"
  s.reference = type(t.reference) == "string" and t.reference or ""
  s.folder = type(t.folder) == "string" and t.folder or ""
  s.loudness = M.DEFAULTS.loudness
  for _, l in ipairs(M.LOUDNESS) do
    if t.loudness == l.id then
      s.loudness = l.id
    end
  end
  s.eq_cap = clamp_int(t.eq_cap, 1, 8, M.DEFAULTS.eq_cap)
  s.max_gr = clamp_int(t.max_gr, 0, 8, M.DEFAULTS.max_gr)
  s.ceiling10 = clamp_int(t.ceiling10, -30, -1, M.DEFAULTS.ceiling10)
  return s
end

function M.load()
  local _, value = reaper.GetProjExtState(0, M.SECTION, "settings")
  return M.sanitize(M.decode(value))
end

function M.save(s)
  reaper.SetProjExtState(0, M.SECTION, "settings", M.encode(s))
end

function M.load_global(key, default)
  local v = reaper.GetExtState(M.SECTION, key)
  if v == nil or v == "" then
    return default
  end
  return v
end

function M.save_global(key, value)
  reaper.SetExtState(M.SECTION, key, tostring(value), true)
end

function M.load_window()
  local d = tonumber(M.load_global("dock", "0")) or 0
  local x = tonumber(M.load_global("x", ""))
  local y = tonumber(M.load_global("y", ""))
  return d, x, y
end

function M.save_window(d, x, y)
  M.save_global("dock", d)
  M.save_global("x", x)
  M.save_global("y", y)
end

return M
