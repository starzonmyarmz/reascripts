-- @noindex

local core = require("core")

local M = {}

M.SECTION = "ReaRMG"

M.DEFAULTS = {
  root = 0,
  scale = "minor",
  scale_string = "",
  low_octave = 3,
  high_octave = 4,
  max_leap = 3,
  tonal_pull = 40,
  quantize = 100,
  rest = 15,
  thin = 0,
  lengths = "mixed",
  gate = 90,
  vel_variation = 30,
  motif_len = 0,
  mutate = 25,
  seed = 1,
}

M.PRESETS = {
  {
    name = "Melody",
    values = {
      low_octave = 4,
      high_octave = 5,
      max_leap = 3,
      tonal_pull = 40,
      rest = 15,
      lengths = "mixed",
      gate = 90,
      motif_len = 0,
    },
  },
  {
    name = "Bassline",
    values = {
      low_octave = 1,
      high_octave = 2,
      max_leap = 4,
      tonal_pull = 80,
      rest = 20,
      lengths = "medium",
      gate = 80,
      motif_len = 4,
      mutate = 20,
    },
  },
  {
    name = "Arp",
    values = {
      low_octave = 4,
      high_octave = 5,
      max_leap = 2,
      tonal_pull = 40,
      rest = 0,
      lengths = "short",
      gate = 60,
      quantize = 100,
      motif_len = 4,
      mutate = 15,
    },
  },
  {
    name = "Sparse pad",
    values = {
      low_octave = 3,
      high_octave = 4,
      max_leap = 2,
      tonal_pull = 40,
      rest = 30,
      lengths = "long",
      gate = 100,
      vel_variation = 15,
      motif_len = 0,
    },
  },
}

local RANGES = {
  root = { 0, 11, true },
  low_octave = { -1, 9, true },
  high_octave = { -1, 9, true },
  max_leap = { 1, 12, true },
  tonal_pull = { 0, 100, true },
  quantize = { 0, 100, true },
  rest = { 0, 95, true },
  thin = { 0, 100, true },
  gate = { 5, 100, true },
  vel_variation = { 0, 100, true },
  motif_len = { 0, 16 },
  mutate = { 0, 100, true },
  seed = { 1, 0x7fffffff, true },
}

function M.copy(s)
  local out = {}
  for k, v in pairs(s) do
    out[k] = v
  end
  return out
end

function M.merge(base, over)
  local out = M.copy(base)
  for k, v in pairs(over or {}) do
    out[k] = v
  end
  return out
end

function M.sanitize(s)
  local out = {}
  for k, default in pairs(M.DEFAULTS) do
    local v = s and s[k]
    if type(v) ~= type(default) then
      v = default
    end
    local range = RANGES[k]
    if range and type(v) == "number" then
      if v ~= v then
        v = default
      end
      v = math.max(range[1], math.min(range[2], v))
      if range[3] then
        v = math.floor(v + 0.5)
      end
    end
    out[k] = v
  end
  if out.low_octave > out.high_octave then
    out.low_octave, out.high_octave = out.high_octave, out.low_octave
  end
  if core.lengths_for(out.lengths).id ~= out.lengths then
    out.lengths = M.DEFAULTS.lengths
  end
  return out
end

local function escape(str)
  return (str:gsub("[%%;=|]", function(c)
    return string.format("%%%02X", c:byte())
  end))
end

local function unescape(str)
  return (str:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function format_value(v)
  if type(v) == "boolean" then
    return v and "true" or "false"
  end
  if type(v) == "number" then
    if math.type(v) == "integer" then
      return tostring(v)
    end
    return string.format("%.17g", v)
  end
  return escape(tostring(v))
end

function M.encode(s)
  local keys = {}
  for k in pairs(M.DEFAULTS) do
    if s[k] ~= nil then
      keys[#keys + 1] = k
    end
  end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do
    parts[#parts + 1] = k .. "=" .. format_value(s[k])
  end
  return table.concat(parts, ";")
end

function M.decode(str)
  local out = {}
  for pair in string.gmatch(str or "", "[^;]+") do
    local k, v = pair:match("^([%w_]+)=(.*)$")
    local default = k and M.DEFAULTS[k]
    if default ~= nil then
      if type(default) == "number" then
        local n = tonumber(v)
        if n and math.type(default) == "integer" and n == math.floor(n) then
          n = math.tointeger(n)
        end
        out[k] = n
      elseif type(default) == "boolean" then
        out[k] = v == "true"
      else
        out[k] = unescape(v)
      end
    end
  end
  return out
end

function M.encode_list(names)
  local parts = {}
  for i, name in ipairs(names) do
    parts[i] = escape(name)
  end
  return table.concat(parts, "|")
end

function M.decode_list(str)
  local out = {}
  for part in string.gmatch(str or "", "[^|]+") do
    out[#out + 1] = unescape(part)
  end
  return out
end

function M.load_last()
  local v = reaper.GetExtState(M.SECTION, "last")
  if v == "" then
    return nil
  end
  return M.sanitize(M.merge(M.DEFAULTS, M.decode(v)))
end

function M.save_last(s)
  reaper.SetExtState(M.SECTION, "last", M.encode(s), true)
end

function M.load_accent()
  return reaper.GetExtState(M.SECTION, "accent")
end

function M.save_accent(id)
  reaper.SetExtState(M.SECTION, "accent", id, true)
end

function M.load_show_resources()
  return reaper.GetExtState(M.SECTION, "show_resources") == "1"
end

function M.save_show_resources(on)
  reaper.SetExtState(M.SECTION, "show_resources", on and "1" or "0", true)
end

function M.load_window()
  local dock, x, y = reaper.GetExtState(M.SECTION, "window"):match("^(%-?%d+),(%-?%d+),(%-?%d+)$")
  return tonumber(dock) or 0, tonumber(x), tonumber(y)
end

function M.save_window(dock, x, y)
  reaper.SetExtState(M.SECTION, "window", string.format("%d,%d,%d", math.floor(dock), math.floor(x), math.floor(y)), true)
end

function M.preset_names()
  return M.decode_list(reaper.GetExtState(M.SECTION, "presets"))
end

function M.load_preset(name)
  local v = reaper.GetExtState(M.SECTION, "preset." .. escape(name))
  if v == "" then
    return nil
  end
  return M.decode(v)
end

function M.save_preset(name, s)
  reaper.SetExtState(M.SECTION, "preset." .. escape(name), M.encode(s), true)
  local names = M.preset_names()
  for _, existing in ipairs(names) do
    if existing == name then
      return
    end
  end
  names[#names + 1] = name
  table.sort(names)
  reaper.SetExtState(M.SECTION, "presets", M.encode_list(names), true)
end

function M.delete_preset(name)
  reaper.DeleteExtState(M.SECTION, "preset." .. escape(name), true)
  local names = {}
  for _, existing in ipairs(M.preset_names()) do
    if existing ~= name then
      names[#names + 1] = existing
    end
  end
  reaper.SetExtState(M.SECTION, "presets", M.encode_list(names), true)
end

return M
