local dsp = require("stockpot_dsp")
local eqfit = require("stockpot_eqfit")

local centers = dsp.band_centers(20, 20000, 6)

local function curve_of(bands)
  local out = {}
  for i = 1, #centers do
    out[i] = 0
  end
  for _, b in ipairs(bands) do
    for i, v in ipairs(eqfit.band_curve(b, centers)) do
      out[i] = out[i] + v
    end
  end
  return out
end

test("a peak hits its gain at its center", function()
  local c = eqfit.coeffs("peak", 1000, -3, 1)
  near(eqfit.response_db(c, 1000), -3, 1e-6)
  near(eqfit.response_db(c, 20), 0, 0.05)
end)

test("shelves reach their gain on their side", function()
  near(eqfit.response_db(eqfit.coeffs("lowshelf", 200, 4, 0.707), 20), 4, 0.1)
  near(eqfit.response_db(eqfit.coeffs("lowshelf", 200, 4, 0.707), 8000), 0, 0.1)
  near(eqfit.response_db(eqfit.coeffs("highshelf", 6000, -2, 0.707), 18000), -2, 0.2)
end)

test("a flat target needs no EQ", function()
  local flat = {}
  for i = 1, #centers do
    flat[i] = 0
  end
  eq(#eqfit.fit(centers, flat).bands, 0)
end)

test("the fit recovers a known cut", function()
  local target = curve_of({ { kind = "peak", freq = 300, gain = -2.5, q = 1 } })
  local r = eqfit.fit(centers, target)
  ok(#r.bands >= 1, "found a band")
  ok(r.rms_after < r.rms_before * 0.25, "residual shrank: " .. r.rms_after)
  local strongest = r.bands[1]
  for _, b in ipairs(r.bands) do
    if math.abs(b.gain) > math.abs(strongest.gain) then
      strongest = b
    end
  end
  ok(strongest.gain < 0, "it's a cut")
  ok(strongest.freq > 200 and strongest.freq < 450, "near 300 Hz, got " .. strongest.freq)
end)

test("the fit recovers a tilt with shelves", function()
  local target = curve_of({ { kind = "lowshelf", freq = 125, gain = 2, q = 0.707 }, { kind = "highshelf", freq = 8000, gain = -1.5, q = 0.707 } })
  local r = eqfit.fit(centers, target)
  ok(r.rms_after < 0.3, "close fit, rms " .. r.rms_after)
end)

test("no band goes past the cap", function()
  local target = curve_of({ { kind = "peak", freq = 2000, gain = 12, q = 1 } })
  local r = eqfit.fit(centers, target, { cap = 4 })
  for _, b in ipairs(r.bands) do
    ok(math.abs(b.gain) <= 4.0001, "gain " .. b.gain)
  end
end)

test("what the cap leaves behind is flagged as a mix problem", function()
  local target = curve_of({ { kind = "peak", freq = 2000, gain = 12, q = 1 } })
  local r = eqfit.fit(centers, target, { cap = 4 })
  local problems = eqfit.problems(centers, r.residual)
  eq(#problems, 1)
  ok(problems[1].freq > 1400 and problems[1].freq < 2900, "near 2 kHz")
  ok(problems[1].db > 0, "the mix still lacks it")
end)

test("normalize centers the curve on the midrange", function()
  local up = {}
  for i = 1, #centers do
    up[i] = 5
  end
  for _, v in ipairs(eqfit.normalize(up, centers)) do
    near(v, 0, 1e-9)
  end
end)

test("explain says what and why", function()
  eq(eqfit.explain({ kind = "peak", freq = 300, gain = -2.5, q = 1 }), "Cut 2.5 dB at 300 Hz: muddier than the reference here.")
  eq(eqfit.explain({ kind = "highshelf", freq = 8000, gain = 1.5, q = 0.7 }), "Boost 1.5 dB above 8 kHz: duller than the reference up top.")
  eq(eqfit.explain({ kind = "lowshelf", freq = 125, gain = -2, q = 0.7, wanted = -6 }), "Cut 2.0 dB below 130 Hz: heavier low end than the reference. It wanted 6.0 dB; capped.")
end)

test("explain can name a target curve instead of a reference", function()
  eq(eqfit.explain({ kind = "peak", freq = 3000, gain = -1, q = 1 }, "your target"), "Cut 1.0 dB at 3 kHz: harsher than your target here.")
end)

test("format_freq rounds for reading", function()
  eq(eqfit.format_freq(63), "63 Hz")
  eq(eqfit.format_freq(251.98), "250 Hz")
  eq(eqfit.format_freq(1259.9), "1.3 kHz")
  eq(eqfit.format_freq(12700), "13 kHz")
end)
