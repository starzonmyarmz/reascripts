-- @noindex

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "../Mastering/lib/?.lua;" .. package.path

local analysis = require("stockpot_analysis")
local dsp = require("stockpot_dsp")
local params = require("stockpot_params")
local rio = require("stockpot_reaper_io")

local lines, failures = {}, 0

local function say(text)
  lines[#lines + 1] = text
end

local function check(name, cond, detail)
  if not cond then
    failures = failures + 1
  end
  say((cond and "PASS " or "FAIL ") .. name .. (detail and ("  (" .. detail .. ")") or ""))
end

local function fmt(track, fx, p, v)
  local _, s = reaper.TrackFX_FormatParamValue(track, fx, p, v)
  return s
end

say("Stockpot self-test, REAPER " .. reaper.GetAppVersion() .. ", " .. reaper.GetOS())
local major, minor = reaper.GetAppVersion():match("^(%d+)%.(%d+)")
check("REAPER 7.06 or newer", tonumber(major) > 7 or (tonumber(major) == 7 and tonumber(minor) >= 6), reaper.GetAppVersion())

reaper.PreventUIRefresh(1)
local idx = reaper.CountTracks(0)
reaper.InsertTrackAtIndex(idx, false)
local track = reaper.GetTrack(0, idx)
reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "Stockpot self-test (temporary)", true)

local ok, outcome = pcall(function()
  local parts, err = rio.build_chain(track)
  check("container with four FX builds", parts ~= nil, err)
  if not parts then
    return
  end
  check("rebuilding replaces the chain instead of stacking", (function()
    rio.build_chain(track)
    return reaper.TrackFX_GetCount(track) == 1
  end)(), "top-level FX: " .. reaper.TrackFX_GetCount(track))
  parts = rio.parts(track)

  local m = rio.eq_params(track, parts.tone1)
  local keys = {}
  for k, p in pairs(m) do
    if type(p) == "number" then
      keys[#keys + 1] = k .. "=" .. p
    end
  end
  table.sort(keys)
  say("  ReaEQ map: " .. table.concat(keys, " "))
  check("ReaEQ has low shelf, two bands, high shelf and gain", m["1:0:0"] and m["2:0:0"] and m["2:1:0"] and m["4:0:0"] and m.gain, nil)

  local f = m["2:0:0"]
  if f then
    say("  band freq formats: 0=" .. fmt(track, parts.tone1, f, 0) .. " 0.5=" .. fmt(track, parts.tone1, f, 0.5) .. " 1=" .. fmt(track, parts.tone1, f, 1))
    rio.set_formatted(track, parts.tone1, f, 1000)
    local shown = fmt(track, parts.tone1, f, reaper.TrackFX_GetParamNormalized(track, parts.tone1, f))
    check("frequency search lands on 1 kHz", math.abs((params.parse(shown) or 0) - 1000) < 5, shown)
  end
  local g = m["2:0:1"]
  if g then
    rio.set_formatted(track, parts.tone1, g, -2.5)
    local shown = fmt(track, parts.tone1, g, reaper.TrackFX_GetParamNormalized(track, parts.tone1, g))
    check("gain search lands on -2.5 dB", math.abs((params.parse(shown) or 0) + 2.5) < 0.05, shown)
  end
  local q = m["2:0:2"]
  if q then
    say("  band Q formats: 0=" .. fmt(track, parts.tone1, q, 0) .. " 0.5=" .. fmt(track, parts.tone1, q, 0.5) .. " 1=" .. fmt(track, parts.tone1, q, 1) .. " (Stockpot assumes octaves)")
  end
  for _, p in ipairs(m.gain_candidates) do
    local _, n = reaper.TrackFX_GetParamName(track, parts.tone1, p)
    say(string.format("  master-gain param %d %q: 0=%s 0.5=%s 1=%s%s", p, n, fmt(track, parts.tone1, p, 0), fmt(track, parts.tone1, p, 0.5), fmt(track, parts.tone1, p, 1), p == m.gain and "  <- used" or ""))
  end
  check("ReaEQ output gain found", m.gain ~= nil, nil)

  check("level stage sets up", rio.setup_level(track, parts), nil)
  check("level stage takes -6 dB", rio.set_level(track, parts, -6), nil)
  local lm = rio.eq_params(track, parts.level)
  if lm.gain then
    local shown = fmt(track, parts.level, lm.gain, reaper.TrackFX_GetParamNormalized(track, parts.level, lm.gain))
    check("level stage reads -6 dB", math.abs((params.parse(shown) or 0) + 6) < 0.1, shown)
  end

  local hp_before = reaper.TrackFX_GetEQBandEnabled(track, parts.tone1, 0, 0)
  say("  fresh ReaEQ high-pass enabled: " .. tostring(hp_before))
  local eq_ok, eq_err = rio.apply_eq(track, parts, { { kind = "peak", freq = 1000, gain = -2, q = 1 } })
  check("EQ plan applies", eq_ok, eq_err)
  check("high-pass is off after applying", not reaper.TrackFX_GetEQBandEnabled(track, parts.tone1, 0, 0), nil)
  check("unused shelves are off", not reaper.TrackFX_GetEQBandEnabled(track, parts.tone1, 1, 0) and not reaper.TrackFX_GetEQBandEnabled(track, parts.tone1, 4, 0), nil)
  check("the used band is on", reaper.TrackFX_GetEQBandEnabled(track, parts.tone1, 2, 0), nil)

  local names = {}
  for p = 0, reaper.TrackFX_GetNumParams(track, parts.limiter) - 1 do
    local _, n = reaper.TrackFX_GetParamName(track, parts.limiter, p)
    names[#names + 1] = p .. "=" .. n
  end
  say("  ReaLimit params: " .. table.concat(names, ", "))
  local lim_ok, lim_err = rio.setup_limiter(track, parts, -1)
  check("ReaLimit ceiling set to -1 dB", lim_ok, lim_err)
  local _, tp = reaper.TrackFX_GetNamedConfigParm(track, parts.limiter, "TRUEPEAK")
  local _, th = reaper.TrackFX_GetNamedConfigParm(track, parts.limiter, "THRESHOLD")
  local _, ce = reaper.TrackFX_GetNamedConfigParm(track, parts.limiter, "CEILING")
  check("ReaLimit true-peak mode reads back on", tp ~= nil and tp ~= "" and tp ~= "0", "TRUEPEAK=" .. tostring(tp) .. " THRESHOLD=" .. tostring(th) .. " CEILING=" .. tostring(ce))
  check("limiter drive can be set", rio.set_drive(track, parts, 3), nil)

  rio.set_ab(track, parts, "stockpot_matched", 4)
  if lm.gain then
    local shown = fmt(track, parts.level, lm.gain, reaper.TrackFX_GetParamNormalized(track, parts.level, lm.gain))
    check("A/B matched turns Stockpot down 4 dB", math.abs((params.parse(shown) or 0) + 4) < 0.1, shown)
  end
  rio.set_ab(track, parts, "original", 0)
  check("A/B Original turns the tone EQ off", not reaper.TrackFX_GetEnabled(track, parts.tone1))
  rio.set_ab(track, parts, "stockpot", 0)
  check("A/B Stockpot turns it back on", reaper.TrackFX_GetEnabled(track, parts.tone1))
end)
if not ok then
  check("chain checks ran without errors", false, tostring(outcome))
end
reaper.DeleteTrack(track)
reaper.PreventUIRefresh(-1)

local picked, path = reaper.GetUserFileNameForRead("", "Stockpot self-test: pick any song to measure (or cancel to skip)", "wav")
if picked and path ~= "" then
  local t0 = reaper.time_precise()
  local reader, info, close = rio.open(path)
  check("audio file opens through a temporary take", reader ~= nil, info)
  if reader then
    local p_ok, p = pcall(analysis.profile, reader, info, {})
    close()
    local seconds = reaper.time_precise() - t0
    check("profile ran", p_ok, not p_ok and tostring(p) or nil)
    if p_ok then
      say(string.format("  %.0f s of audio analyzed in %.1f s", info.length, seconds))
      local src = reaper.PCM_Source_CreateFromFile(path)
      local g = reaper.CalculateNormalization(src, 0, 0, 0, 0)
      reaper.PCM_Source_Destroy(src)
      local theirs = -dsp.db(g)
      check("Stockpot's LUFS-I matches REAPER's", math.abs(theirs - p.stats.integrated) < 0.5, string.format("Stockpot %.2f, REAPER %.2f (from gain %.4f)", p.stats.integrated, theirs, g))
      local tp = rio.true_peak(path)
      check("true peak is at least the sample peak", tp and tp >= p.stats.peak_db - 0.05, string.format("true peak %s, sample peak %.2f", tostring(tp), p.stats.peak_db))
    end
  end
end

say(failures == 0 and "All checks passed." or (failures .. " check(s) failed. Copy everything above into a bug report."))
reaper.ShowConsoleMsg(table.concat(lines, "\n") .. "\n")
