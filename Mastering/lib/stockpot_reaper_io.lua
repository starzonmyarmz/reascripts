-- @noindex

local dsp = require("stockpot_dsp")
local params = require("stockpot_params")

local M = {}

M.CHAIN = "Stockpot master"
M.REPORT = "Please report it, with your REAPER version, at github.com/starzonmyarmz/stockpot/issues."
M.PARTS = {
  { key = "tone1", fx = "ReaEQ", name = "Stockpot tone" },
  { key = "tone2", fx = "ReaEQ", name = "Stockpot tone 2" },
  { key = "limiter", fx = "ReaLimit", name = "Stockpot limiter" },
  { key = "level", fx = "ReaEQ", name = "Stockpot A/B level" },
}

local CMD_RENDER_MOST_RECENT_AUTOCLOSE = 42230
local CONTAINER_FLAG = 0x2000000

local EQ_GAIN = -1
local EQ_HIPASS, EQ_LOSHELF, EQ_BAND, EQ_NOTCH, EQ_HISHELF, EQ_LOPASS, EQ_BANDPASS = 0, 1, 2, 3, 4, 5, 6
local PARAM_FREQ, PARAM_GAIN, PARAM_Q = 0, 1, 2

local RENDER_NUMBERS = {
  "RENDER_SETTINGS",
  "RENDER_BOUNDSFLAG",
  "RENDER_CHANNELS",
  "RENDER_SRATE",
  "RENDER_STARTPOS",
  "RENDER_ENDPOS",
  "RENDER_TAILFLAG",
  "RENDER_TAILMS",
  "RENDER_ADDTOPROJ",
  "RENDER_DITHER",
  "RENDER_NORMALIZE",
}
local RENDER_STRINGS = { "RENDER_FILE", "RENDER_PATTERN", "RENDER_FORMAT", "RENDER_FORMAT2" }

function M.master()
  return reaper.GetMasterTrack(0)
end

function M.save_render_settings()
  local saved = { numbers = {}, strings = {} }
  for _, k in ipairs(RENDER_NUMBERS) do
    saved.numbers[k] = reaper.GetSetProjectInfo(0, k, 0, false)
  end
  for _, k in ipairs(RENDER_STRINGS) do
    local _, v = reaper.GetSetProjectInfo_String(0, k, "", false)
    saved.strings[k] = v
  end
  return saved
end

function M.restore_render_settings(saved)
  if not saved then
    return
  end
  for k, v in pairs(saved.numbers) do
    reaper.GetSetProjectInfo(0, k, v, true)
  end
  for k, v in pairs(saved.strings) do
    reaper.GetSetProjectInfo_String(0, k, v, true)
  end
end

function M.temp_dir()
  local dir = reaper.GetResourcePath() .. "/Data/Stockpot"
  reaper.RecursiveCreateDirectory(dir, 0)
  return dir
end

function M.bounds()
  local s, e = reaper.GetSet_LoopTimeRange2(0, false, false, 0, 0, false)
  if e - s > 1 then
    return s, e, true
  end
  return 0, reaper.GetProjectLength(0), false
end

function M.render(name, start, finish)
  local dir = M.temp_dir()
  local path = dir .. "/" .. name .. ".wav"
  os.remove(path)
  local set = function(k, v)
    reaper.GetSetProjectInfo(0, k, v, true)
  end
  set("RENDER_SETTINGS", 0)
  set("RENDER_BOUNDSFLAG", 0)
  set("RENDER_STARTPOS", start)
  set("RENDER_ENDPOS", finish)
  set("RENDER_CHANNELS", 2)
  set("RENDER_SRATE", 0)
  set("RENDER_TAILFLAG", 0)
  set("RENDER_ADDTOPROJ", 0)
  set("RENDER_DITHER", 0)
  set("RENDER_NORMALIZE", 0)
  reaper.GetSetProjectInfo_String(0, "RENDER_FILE", dir, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_PATTERN", name, true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT", "evaw", true)
  reaper.GetSetProjectInfo_String(0, "RENDER_FORMAT2", "", true)
  reaper.Main_OnCommand(CMD_RENDER_MOST_RECENT_AUTOCLOSE, 0)
  if not reaper.file_exists(path) then
    return nil, "REAPER didn't write the render. Is a render already running, or was it canceled?"
  end
  return path
end

-- Opens an audio file through a temporary track, since audio accessors only
-- read takes and tracks. close() removes the track again.
function M.open(path)
  local src = reaper.PCM_Source_CreateFromFile(path)
  if not src then
    return nil, "Couldn't open " .. path
  end
  local length = reaper.GetMediaSourceLength(src)
  local srate = reaper.GetMediaSourceSampleRate(src)
  if not length or length <= 0 or not srate or srate <= 0 then
    reaper.PCM_Source_Destroy(src)
    return nil, "That file has no audio REAPER can read."
  end
  local idx = reaper.CountTracks(0)
  reaper.PreventUIRefresh(1)
  reaper.InsertTrackAtIndex(idx, false)
  local track = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "Stockpot (temporary)", true)
  local item = reaper.AddMediaItemToTrack(track)
  local take = reaper.AddTakeToMediaItem(item)
  reaper.SetMediaItemTake_Source(take, src)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", 0)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", length)
  reaper.PreventUIRefresh(-1)
  local accessor = reaper.CreateTakeAudioAccessor(take)
  local arrays = {}

  local function reader(start, frames)
    local arr = arrays[frames]
    if not arr then
      arr = reaper.new_array(frames * 2)
      arrays[frames] = arr
    end
    arr.clear()
    local avail = math.max(0, math.min(frames, math.floor((length - start) * srate)))
    if avail <= 0 then
      return 0, arr
    end
    local rv = reaper.GetAudioAccessorSamples(accessor, srate, 2, start, frames, arr)
    if rv < 0 then
      return 0, arr
    end
    return avail, arr
  end

  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    reaper.DestroyAudioAccessor(accessor)
    if reaper.ValidatePtr2(0, track, "MediaTrack*") then
      reaper.DeleteTrack(track)
    end
  end

  return reader, { srate = srate, length = length }, close
end

function M.true_peak(path)
  local src = reaper.PCM_Source_CreateFromFile(path)
  if not src then
    return nil
  end
  local gain = reaper.CalculateNormalization(src, 3, 0, 0, 0)
  reaper.PCM_Source_Destroy(src)
  if not gain or gain <= 0 then
    return nil
  end
  return -dsp.db(gain)
end

local function named(track, fx, key)
  local ok, v = reaper.TrackFX_GetNamedConfigParm(track, fx, key)
  return ok and v or nil
end

function M.find_chain(track)
  for i = 0, reaper.TrackFX_GetCount(track) - 1 do
    if named(track, i, "renamed_name") == M.CHAIN then
      return i
    end
  end
end

function M.remove_chain(track)
  local i = M.find_chain(track)
  while i do
    reaper.TrackFX_Delete(track, i)
    i = M.find_chain(track)
  end
end

function M.children(track, container)
  local out = {}
  local n = tonumber(named(track, container, "container_count") or "0") or 0
  for k = 0, n - 1 do
    local id = tonumber(named(track, container, "container_item." .. k) or "")
    if id then
      out[#out + 1] = { id = id, name = named(track, id, "renamed_name") }
    end
  end
  return out
end

function M.parts(track)
  local c = M.find_chain(track)
  if not c then
    return nil
  end
  local found = { container = c }
  for _, child in ipairs(M.children(track, c)) do
    for _, p in ipairs(M.PARTS) do
      if child.name == p.name then
        found[p.key] = child.id
      end
    end
  end
  for _, p in ipairs(M.PARTS) do
    if not found[p.key] then
      return nil
    end
  end
  return found
end

local function container_slot(track, container, position)
  return CONTAINER_FLAG + position * (reaper.TrackFX_GetCount(track) + 1) + (container + 1)
end

function M.build_chain(track)
  M.remove_chain(track)
  local c = reaper.TrackFX_AddByName(track, "Container", false, -1)
  if c < 0 then
    return nil, "Couldn't add an FX container to the master. Stockpot needs REAPER 7.06 or newer."
  end
  reaper.TrackFX_SetNamedConfigParm(track, c, "renamed_name", M.CHAIN)
  for position, p in ipairs(M.PARTS) do
    local before = #M.children(track, c)
    local fx = reaper.TrackFX_AddByName(track, p.fx, false, -1)
    if fx < 0 then
      return nil, "Couldn't add " .. p.fx .. "."
    end
    reaper.TrackFX_CopyToTrack(track, fx, track, container_slot(track, c, position), true)
    local kids = M.children(track, c)
    if #kids ~= before + 1 then
      return nil, "Couldn't move " .. p.fx .. " into the Stockpot container."
    end
    reaper.TrackFX_SetNamedConfigParm(track, kids[#kids].id, "renamed_name", p.name)
  end
  local parts = M.parts(track)
  if not parts then
    return nil, "The Stockpot container came out incomplete."
  end
  return parts
end

local function formatter(track, fx, param)
  return function(v)
    local _, s = reaper.TrackFX_FormatParamValue(track, fx, param, v)
    return s
  end
end

function M.set_formatted(track, fx, param, target)
  local v = params.find(formatter(track, fx, param), target)
  if not v then
    return false
  end
  reaper.TrackFX_SetParamNormalized(track, fx, param, v)
  return true
end

local function reads_as_db(track, fx, p)
  local _, s = reaper.TrackFX_FormatParamValue(track, fx, p, 0.5)
  return params.parse(s) ~= nil
end

-- ReaEQ reports several parameters as band type -1 (master gain), some of
-- them toggles that format as words. The gain is the one named Gain whose
-- values read as numbers.
function M.eq_params(track, fx)
  local map, gains = {}, {}
  for p = 0, reaper.TrackFX_GetNumParams(track, fx) - 1 do
    local ok, bandtype, bandidx, paramtype = reaper.TrackFX_GetEQParam(track, fx, p)
    if ok then
      if bandtype == EQ_GAIN then
        gains[#gains + 1] = p
      else
        map[bandtype .. ":" .. bandidx .. ":" .. paramtype] = p
      end
    end
  end
  for _, p in ipairs(gains) do
    local _, name = reaper.TrackFX_GetParamName(track, fx, p)
    if not map.gain and name:lower():find("gain", 1, true) and reads_as_db(track, fx, p) then
      map.gain = p
    end
  end
  for _, p in ipairs(gains) do
    if not map.gain and reads_as_db(track, fx, p) then
      map.gain = p
    end
  end
  map.gain_candidates = gains
  return map
end

local function disable_extra_bands(track, fx)
  for _, t in ipairs({ EQ_HIPASS, EQ_NOTCH, EQ_LOPASS, EQ_BANDPASS }) do
    reaper.TrackFX_SetEQBandEnabled(track, fx, t, 0, false)
  end
end

local function set_band(track, fx, map, bandtype, bandidx, band)
  local base = bandtype .. ":" .. bandidx .. ":"
  local f, g, q = map[base .. PARAM_FREQ], map[base .. PARAM_GAIN], map[base .. PARAM_Q]
  if not (f and g and q) then
    return false
  end
  reaper.TrackFX_SetEQBandEnabled(track, fx, bandtype, bandidx, band ~= nil)
  if band then
    M.set_formatted(track, fx, f, band.freq)
    M.set_formatted(track, fx, g, band.gain)
    M.set_formatted(track, fx, q, params.q_to_octaves(band.q))
  end
  return true
end

-- Each fresh ReaEQ has a low shelf, two bands and a high shelf. The first
-- one gets the shelves and two peaks, the second one two more peaks.
function M.apply_eq(track, parts, bands)
  local shelves, peaks = {}, {}
  for _, b in ipairs(bands) do
    if b.kind == "peak" then
      peaks[#peaks + 1] = b
    else
      shelves[b.kind] = b
    end
  end
  local m1, m2 = M.eq_params(track, parts.tone1), M.eq_params(track, parts.tone2)
  disable_extra_bands(track, parts.tone1)
  disable_extra_bands(track, parts.tone2)
  local ok = set_band(track, parts.tone1, m1, EQ_LOSHELF, 0, shelves.lowshelf)
    and set_band(track, parts.tone1, m1, EQ_HISHELF, 0, shelves.highshelf)
    and set_band(track, parts.tone1, m1, EQ_BAND, 0, peaks[1])
    and set_band(track, parts.tone1, m1, EQ_BAND, 1, peaks[2])
    and set_band(track, parts.tone2, m2, EQ_LOSHELF, 0, nil)
    and set_band(track, parts.tone2, m2, EQ_HISHELF, 0, nil)
    and set_band(track, parts.tone2, m2, EQ_BAND, 0, peaks[3])
    and set_band(track, parts.tone2, m2, EQ_BAND, 1, peaks[4])
  if not ok then
    return false, "ReaEQ's bands weren't where Stockpot expected. " .. M.REPORT
  end
  return true
end

function M.setup_level(track, parts)
  local m = M.eq_params(track, parts.level)
  disable_extra_bands(track, parts.level)
  for _, t in ipairs({ EQ_LOSHELF, EQ_HISHELF }) do
    reaper.TrackFX_SetEQBandEnabled(track, parts.level, t, 0, false)
  end
  for i = 0, 1 do
    reaper.TrackFX_SetEQBandEnabled(track, parts.level, EQ_BAND, i, false)
  end
  return m.gain ~= nil
end

function M.set_level(track, parts, db)
  local m = M.eq_params(track, parts.level)
  if not m.gain then
    return false
  end
  return M.set_formatted(track, parts.level, m.gain, db)
end

local function param_named(track, fx, word)
  for p = 0, reaper.TrackFX_GetNumParams(track, fx) - 1 do
    local _, name = reaper.TrackFX_GetParamName(track, fx, p)
    if name:lower():find(word, 1, true) then
      return p
    end
  end
end

function M.setup_limiter(track, parts, ceiling)
  local fx = parts.limiter
  reaper.TrackFX_SetNamedConfigParm(track, fx, "TRUEPEAK", "1")
  local c = param_named(track, fx, "ceiling")
  if not c then
    return false, "ReaLimit has no Ceiling parameter where Stockpot looked. " .. M.REPORT
  end
  M.set_formatted(track, fx, c, ceiling)
  return true
end

function M.set_drive(track, parts, drive)
  local t = param_named(track, parts.limiter, "threshold")
  if not t then
    return false
  end
  return M.set_formatted(track, parts.limiter, t, -drive)
end

-- Original: tone and limiter off, level at 0 dB. Stockpot: everything on,
-- turned down by `match_db` while comparing so louder doesn't win.
function M.set_ab(track, parts, mode, match_db)
  local on = mode ~= "original"
  reaper.TrackFX_SetEnabled(track, parts.tone1, on)
  reaper.TrackFX_SetEnabled(track, parts.tone2, on)
  reaper.TrackFX_SetEnabled(track, parts.limiter, on)
  M.set_level(track, parts, (mode == "stockpot_matched") and -(match_db or 0) or 0)
end

function M.set_chain_enabled(track, enabled)
  local c = M.find_chain(track)
  if c then
    reaper.TrackFX_SetEnabled(track, c, enabled)
  end
end

function M.soloed()
  return reaper.AnyTrackSolo(0)
end

return M
