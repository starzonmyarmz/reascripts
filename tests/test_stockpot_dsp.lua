local dsp = require("stockpot_dsp")

local function sine(fs, seconds, freq, db, opts)
  opts = opts or {}
  local a = dsp.amp(db)
  local buf, n = {}, math.floor(fs * seconds)
  for i = 0, n - 1 do
    local v = a * math.sin(2 * math.pi * freq * i / fs)
    buf[2 * i + 1] = v
    buf[2 * i + 2] = (opts.invert and -v) or (opts.left_only and 0) or v
  end
  return buf, n
end

local function measure(fs, parts)
  local m = dsp.meter_new(fs)
  for _, p in ipairs(parts) do
    local buf, n = sine(fs, p[1], p[3] or 997, p[2], p[4])
    dsp.meter_add(m, buf, n, 2)
  end
  return dsp.meter_result(m)
end

test("fft matches a direct DFT", function()
  local n = 16
  local re, im, x = {}, {}, {}
  for i = 1, n do
    x[i] = math.sin(i * 1.3) + 0.25 * math.cos(i * 0.4)
    re[i], im[i] = x[i], 0
  end
  dsp.fft(re, im, n)
  for k = 0, n - 1 do
    local sr, si = 0, 0
    for t = 0, n - 1 do
      sr = sr + x[t + 1] * math.cos(-2 * math.pi * k * t / n)
      si = si + x[t + 1] * math.sin(-2 * math.pi * k * t / n)
    end
    near(re[k + 1], sr, 1e-9, "re " .. k)
    near(im[k + 1], si, 1e-9, "im " .. k)
  end
end)

test("a stereo 997 Hz sine at -20 dBFS reads -20 LUFS at 48 kHz", function()
  near(measure(48000, { { 10, -20 } }).integrated, -20, 0.1)
end)

test("the meter is right at 44.1 kHz too", function()
  near(measure(44100, { { 10, -20 } }).integrated, -20, 0.1)
end)

test("one channel of a 0 dBFS sine reads -3.01 LUFS", function()
  near(measure(48000, { { 10, 0, 997, { left_only = true } } }).integrated, -3.01, 0.1)
end)

test("relative gating ignores the quiet part", function()
  near(measure(48000, { { 10, -20 }, { 10, -40 } }).integrated, -20, 0.2)
end)

test("a steady tone has no loudness range", function()
  near(measure(48000, { { 20, -20 } }).lra, 0, 0.2)
end)

test("two levels 10 dB apart give about 10 LU of range", function()
  near(measure(48000, { { 20, -20 }, { 20, -30 } }).lra, 10, 1)
end)

test("short-term max is the loudest 3 seconds", function()
  near(measure(48000, { { 10, -30 }, { 5, -18 }, { 10, -30 } }).short_max, -18, 0.2)
end)

test("loudest_section finds the loud part", function()
  local r = measure(48000, { { 20, -30 }, { 10, -15 }, { 20, -30 } })
  local start, len = dsp.loudest_section(r.segments, 10)
  near(start, 20, 0.2)
  eq(len, 10)
end)

test("loudest_section uses everything when the song is short", function()
  local r = measure(48000, { { 5, -20 } })
  local start, len = dsp.loudest_section(r.segments, 30)
  eq(start, 0)
  near(len, 5, 0.11)
end)

test("correlation is 1 for mono and -1 for inverted", function()
  near(measure(48000, { { 2, -10 } }).correlation, 1, 1e-6)
  near(measure(48000, { { 2, -10, 997, { invert = true } } }).correlation, -1, 1e-6)
end)

test("peak and DC come from the samples", function()
  local r = measure(48000, { { 2, -6 } })
  near(r.peak_db, -6, 0.01)
  near(r.dc_l, 0, 1e-3)
end)

test("spectrum puts a centered tone in mid, not side", function()
  local fs, n = 48000, 4096
  local acc = dsp.spectrum_new(n, fs)
  local buf = sine(fs, n / fs, 1000, -10)
  dsp.spectrum_add(acc, buf, 1, 2)
  local centers = { 250, 1000, 4000 }
  local mid, side = dsp.spectrum_bands(acc, centers, 1 / 3)
  ok(mid[2] > mid[1] + 30, "1 kHz band stands out")
  ok(mid[2] > side[2] + 100, "side is silent")
end)

test("spectrum splits a left-only tone evenly into mid and side", function()
  local fs, n = 48000, 4096
  local acc = dsp.spectrum_new(n, fs)
  local buf = sine(fs, n / fs, 1000, -10, { left_only = true })
  dsp.spectrum_add(acc, buf, 1, 2)
  local mid, side = dsp.spectrum_bands(acc, { 1000 }, 1 / 3)
  near(mid[1], side[1], 0.01)
end)

test("smoothing leaves a flat curve flat", function()
  local centers = dsp.band_centers(20, 20000, 6)
  local flat = {}
  for i = 1, #centers do
    flat[i] = 3
  end
  for _, v in ipairs(dsp.smooth(flat, centers, 1)) do
    near(v, 3, 1e-9)
  end
end)

test("band_centers spans the range at the asked density", function()
  local c = dsp.band_centers(20, 20480, 3)
  eq(#c, 31)
  near(c[#c], 20480, 0.01)
end)
