local analysis = require("stockpot_analysis")

local FS = 16000

local function noise_source(seconds, opts)
  opts = opts or {}
  local seed = opts.seed or 1
  local samples = {}
  local n = math.floor(seconds * FS)
  for i = 0, n - 1 do
    seed = (seed * 1103515245 + 12345) % 2147483648
    local v = (seed / 2147483648 - 0.5) * 0.2
    local t = i / FS
    if opts.tone then
      v = v + opts.tone.amp * math.sin(2 * math.pi * opts.tone.freq * t)
    end
    if opts.loud_from and t >= opts.loud_from and t < opts.loud_to then
      v = v * 4
    end
    samples[i + 1] = v
  end
  local function reader(start, frames, buf)
    local first = math.floor(start * FS + 0.5)
    local got = math.max(0, math.min(frames, n - first))
    for i = 0, got - 1 do
      local v = samples[first + i + 1]
      buf[2 * i + 1] = v
      buf[2 * i + 2] = opts.wide and -v or v
    end
    return got
  end
  return reader, { srate = FS, length = seconds }
end

test("profile finds the loudest section", function()
  local reader, info = noise_source(40, { loud_from = 20, loud_to = 30 })
  local p = analysis.profile(reader, info, { section_seconds = 10 })
  ok(math.abs(p.section.start - 20) < 0.3, "section at " .. p.section.start)
  ok(p.section_lufs > p.stats.integrated, "section is louder than the whole")
end)

test("the difference points at what the reference has more of", function()
  local r1, i1 = noise_source(12, { seed = 3 })
  local r2, i2 = noise_source(12, { seed = 9, tone = { freq = 125, amp = 0.3 } })
  local mix = analysis.profile(r1, i1, { section_seconds = 10 })
  local ref = analysis.profile(r2, i2, { section_seconds = 10 })
  local diff = analysis.difference(mix, analysis.target_from(ref))
  local at125, at2k
  for i, f in ipairs(analysis.CENTERS) do
    if not at125 and f >= 125 then
      at125 = diff[i]
    end
    if not at2k and f >= 2000 then
      at2k = diff[i]
    end
  end
  ok(at125 - at2k > 6, "boost wanted near 125 Hz relative to 2 kHz: " .. at125 .. " vs " .. at2k)
end)

test("side level compares width against the target", function()
  local r1, i1 = noise_source(12, { seed = 3 })
  local r2, i2 = noise_source(12, { seed = 5, wide = true })
  local mix = analysis.profile(r1, i1, { section_seconds = 10 })
  local ref = analysis.profile(r2, i2, { section_seconds = 10 })
  local _, side = analysis.difference(mix, analysis.target_from(ref))
  ok(side > 20, "the reference is far wider: " .. side)
end)

test("average keeps the shape, not the level", function()
  local r1, i1 = noise_source(12, { seed = 3 })
  local a = analysis.profile(r1, i1, { section_seconds = 10 })
  local b = {}
  for k, v in pairs(a) do
    b[k] = v
  end
  b.mid = {}
  for i, v in ipairs(a.mid) do
    b.mid[i] = v - 10
  end
  local avg = analysis.average({ a, b })
  eq(avg.count, 2)
  for i = 1, #avg.mid do
    near(avg.low[i], avg.high[i], 1e-9)
  end
end)
