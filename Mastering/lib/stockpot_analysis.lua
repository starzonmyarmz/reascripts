-- @noindex

local dsp = require("stockpot_dsp")
local eqfit = require("stockpot_eqfit")

local M = {}

M.FFT_SIZE = 8192
M.MAX_FRAMES = 160
M.BLOCK_SECONDS = 1
M.BANDS_PER_OCTAVE = 6
M.BAND_WIDTH = 1 / 3
M.SMOOTHING = 2 / 3
M.CENTERS = dsp.band_centers(20, 20000, M.BANDS_PER_OCTAVE)

local function progress(fraction, text)
  if coroutine.isyieldable() then
    coroutine.yield(fraction, text)
  end
end

-- reader(start_seconds, frames, buf) returns the number of frames it read,
-- as interleaved stereo in buf or in a buffer it returns second.
function M.profile(reader, info, opts)
  opts = opts or {}
  local fs, length = info.srate, info.length
  local label = opts.label or "audio"
  local block = math.floor(fs * M.BLOCK_SECONDS)
  local buf = opts.buffer or {}
  local meter = dsp.meter_new(fs)

  local t = 0
  while t < length do
    local want = math.min(block, math.floor((length - t) * fs + 0.5))
    if want <= 0 then
      break
    end
    local got, data = reader(t, want, buf)
    if got <= 0 then
      break
    end
    dsp.meter_add(meter, data or buf, got, 2)
    t = t + got / fs
    progress(t / length * 0.7, "Measuring " .. label)
  end
  local stats = dsp.meter_result(meter)

  local start, len, first, last = dsp.loudest_section(stats.segments, opts.section_seconds or 30)
  local section_lufs = dsp.integrated(stats.segments, first, last)
  if opts.meter_only then
    return { stats = stats, section = { start = start, length = len }, section_lufs = section_lufs, srate = fs }
  end

  local n = M.FFT_SIZE
  local acc = dsp.spectrum_new(n, fs)
  local frames_in_section = math.max(1, math.floor(len * fs / n))
  local count = math.min(frames_in_section, M.MAX_FRAMES)
  local stride = (len * fs - n) / math.max(count - 1, 1)
  for i = 0, count - 1 do
    local at = start + (i * math.max(stride, 0)) / fs
    local got, data = reader(at, n, buf)
    if got >= n then
      dsp.spectrum_add(acc, data or buf, 1, 2)
    end
    if i % 8 == 0 then
      progress(0.7 + 0.3 * i / count, "Listening to " .. label)
    end
  end
  local mid, side = dsp.spectrum_bands(acc, M.CENTERS, M.BAND_WIDTH)

  return {
    stats = stats,
    section = { start = start, length = len },
    section_lufs = section_lufs,
    mid = mid,
    side = side,
    srate = fs,
  }
end

local function band_mean(values, lo, hi)
  local sum, n = 0, 0
  for i, f in ipairs(M.CENTERS) do
    if f >= lo and f <= hi then
      sum, n = sum + values[i], n + 1
    end
  end
  return n > 0 and sum / n or 0
end

local function side_level(p)
  return band_mean(p.side, 200, 8000) - band_mean(p.mid, 200, 8000)
end

function M.target_from(profile)
  return { mid = profile.mid, side_level = side_level(profile), lufs = profile.section_lufs }
end

-- Averages several songs into one target. Each song is centered on its
-- midrange first, so loudness differences between them don't skew the shape.
function M.average(profiles)
  local n = #profiles
  local mid, lo, hi = {}, {}, {}
  local side, lufs = 0, 0
  for _, p in ipairs(profiles) do
    local centered = eqfit.normalize(p.mid, M.CENTERS)
    for i, v in ipairs(centered) do
      mid[i] = (mid[i] or 0) + v / n
      lo[i] = math.min(lo[i] or math.huge, v)
      hi[i] = math.max(hi[i] or -math.huge, v)
    end
    side = side + side_level(p) / n
    lufs = lufs + p.section_lufs / n
  end
  return { mid = mid, low = lo, high = hi, side_level = side, lufs = lufs, count = n }
end

-- The EQ curve that moves `mix` toward `target`, smoothed heavily and
-- centered so the limiter, not the EQ, sets the level.
function M.difference(mix, target)
  local diff = {}
  local m = eqfit.normalize(mix.mid, M.CENTERS)
  local t = eqfit.normalize(target.mid, M.CENTERS)
  for i = 1, #M.CENTERS do
    diff[i] = t[i] - m[i]
  end
  return eqfit.normalize(dsp.smooth(diff, M.CENTERS, M.SMOOTHING), M.CENTERS), target.side_level - side_level(mix)
end

return M
