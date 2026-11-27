local core = require("core")
local settings = require("settings")

local function defaults(over)
  return settings.sanitize(settings.merge(settings.DEFAULTS, over))
end

local function in_scale(s, pitch)
  for _, interval in ipairs(core.scale_intervals(s)) do
    if (pitch - s.root) % 12 == interval then
      return true
    end
  end
  return false
end

test("rng is deterministic per seed and differs across seeds", function()
  local a, b, c = core.rng(42), core.rng(42), core.rng(43)
  local same_ab, same_ac = true, true
  for _ = 1, 50 do
    local x, y, z = a:u32(), b:u32(), c:u32()
    same_ab = same_ab and x == y
    same_ac = same_ac and x == z
  end
  ok(same_ab, "same seed should repeat")
  ok(not same_ac, "neighbouring seeds should diverge")
end)

test("rng stays within 32 bits and float in [0, 1)", function()
  local r = core.rng(7)
  for _ = 1, 10000 do
    local u = r:u32()
    ok(u > 0 and u <= 0xffffffff)
    local f = r:float()
    ok(f >= 0 and f < 1)
  end
end)

test("rng int covers the whole range", function()
  local r = core.rng(1)
  local seen = {}
  for _ = 1, 2000 do
    local v = r:int(3, 6)
    ok(v >= 3 and v <= 6)
    seen[v] = true
  end
  ok(seen[3] and seen[4] and seen[5] and seen[6])
end)

test("rng golden values guard cross-platform determinism", function()
  local r = core.rng(12345)
  eq(r:u32(), 1255823138)
  eq(r:u32(), 134017181)
  eq(r:u32(), 2752287018)
  eq(core.new_seed(1), 1718167128)
end)

test("new_seed is a positive 31-bit integer", function()
  for _, e in ipairs({ 0, 1, 123.456, 1e9 }) do
    local s = core.new_seed(e)
    ok(math.type(s) == "integer" and s >= 1 and s <= 0x7fffffff)
  end
end)

test("parse_scale_string reads REAPER's key snap format", function()
  local major = core.parse_scale_string("102034050607")
  eq(table.concat(major, ","), "0,2,4,5,7,9,11")
  eq(core.scale_id_for(major), "major")
  eq(core.parse_scale_string("10203405060"), nil)
  eq(core.parse_scale_string("000000000000"), nil)
  eq(core.parse_scale_string("010000000000"), nil)
end)

test("pitch pool honours key and octave range", function()
  local pool = core.pitch_pool(2, { 0, 2, 4, 5, 7, 9, 11 }, 4, 4)
  eq(pool[1].pitch, 61, "C#4 is the lowest D major note in octave 4")
  eq(pool[#pool].pitch, 71)
  eq(#pool, 7)
end)

test("reflect bounces off both ends", function()
  eq(core.reflect(0, 5), 2)
  eq(core.reflect(-1, 5), 3)
  eq(core.reflect(6, 5), 4)
  eq(core.reflect(7, 5), 3)
  eq(core.reflect(3, 5), 3)
  eq(core.reflect(5, 1), 1)
end)

test("snap and quantize use the grid with swing", function()
  eq(core.snap(0.6, 0.5, 0), 0.5)
  eq(core.snap(0.76, 0.5, 0), 1.0)
  eq(core.snap(0.6, 0.5, 1), 0.75)
  eq(core.quantize(0.6, 0.5, 0, 0), 0.6)
  ok(math.abs(core.quantize(0.6, 0.5, 0, 0.5) - 0.55) < 1e-9)
end)

test("generate is reproducible and stays in key, range and time selection", function()
  local s = defaults({ seed = 99, root = 9, scale = "dorian", low_octave = 3, high_octave = 4 })
  local ctx = { start_qn = 8, end_qn = 24, grid = 0.25, swing = 0 }
  local a = core.generate(s, ctx)
  local b = core.generate(s, ctx)
  ok(#a > 0)
  eq(#a, #b)
  for i, n in ipairs(a) do
    eq(n.pitch, b[i].pitch)
    eq(n.start_qn, b[i].start_qn)
    ok(in_scale(s, n.pitch), "pitch in key")
    ok(n.pitch >= 48 and n.pitch <= 71, "pitch in octave range")
    ok(n.start_qn >= 8 and n.end_qn <= 24 + 1e-9, "inside the range")
    ok(n.end_qn > n.start_qn)
    ok(n.vel >= 1 and n.vel <= 127)
  end
end)

test("generate is monophonic", function()
  for seed = 1, 30 do
    local s = defaults({ seed = seed, gate = 100, quantize = 37 })
    local notes = core.generate(s, { start_qn = 0, end_qn = 16, grid = 0.5, swing = 0.3 })
    for i = 2, #notes do
      ok(notes[i].start_qn >= notes[i - 1].end_qn - 1e-9, "no overlaps (seed " .. seed .. ")")
    end
  end
end)

test("full quantize puts note starts on the grid", function()
  local s = defaults({ seed = 5, quantize = 100, lengths = "mixed" })
  local notes = core.generate(s, { start_qn = 0, end_qn = 16, grid = 0.5, swing = 0 })
  ok(#notes > 0)
  for _, n in ipairs(notes) do
    local steps = n.start_qn / 0.5
    ok(math.abs(steps - math.floor(steps + 0.5)) < 1e-9, "start " .. n.start_qn .. " off grid")
  end
end)

test("zero quantize keeps free lengths off the grid", function()
  local off_grid = 0
  for seed = 1, 20 do
    local s = defaults({ seed = seed, quantize = 0, gate = 100, rest = 0, lengths = "mixed" })
    local notes = core.generate(s, { start_qn = 0, end_qn = 8, grid = 0.5, swing = 0 })
    for _, n in ipairs(notes) do
      local steps = n.start_qn / 0.5
      if math.abs(steps - math.floor(steps + 0.5)) > 1e-9 then
        off_grid = off_grid + 1
      end
    end
  end
  ok(off_grid > 0)
end)

test("lowering quantize loosens timing even when lengths already sit on the grid", function()
  local function starts(q)
    local s = defaults({ seed = 7, quantize = q, lengths = "mixed" })
    local out = {}
    for _, n in ipairs(core.generate(s, { start_qn = 0, end_qn = 8, grid = 0.25, swing = 0 })) do
      out[#out + 1] = n.start_qn
    end
    return out
  end
  local tight, loose = starts(100), starts(40)
  local off_grid = 0
  for _, t in ipairs(tight) do
    ok(math.abs(t / 0.25 - math.floor(t / 0.25 + 0.5)) < 1e-9, "100% stays on the grid")
  end
  for _, t in ipairs(loose) do
    if math.abs(t / 0.25 - math.floor(t / 0.25 + 0.5)) > 1e-9 then
      off_grid = off_grid + 1
    end
  end
  ok(off_grid > #loose / 2, "40% moves most notes off the grid")
  eq(#tight, #loose, "changing quantize doesn't reshuffle the notes")
end)

test("last note is clamped to the end of an off-grid range", function()
  local s = defaults({ seed = 3, rest = 0, lengths = "long", gate = 100 })
  local notes = core.generate(s, { start_qn = 0, end_qn = 3.3, grid = 1, swing = 0 })
  ok(#notes > 0)
  ok(notes[#notes].end_qn <= 3.3 + 1e-9)
end)

test("max leap limits the jump between consecutive notes", function()
  local s = defaults({ seed = 11, max_leap = 1, rest = 0, low_octave = 3, high_octave = 6 })
  local pool = core.pitch_pool(s.root, core.scale_intervals(s), s.low_octave, s.high_octave)
  local index_of = {}
  for i, e in ipairs(pool) do
    index_of[e.pitch] = i
  end
  local notes = core.generate(s, { start_qn = 0, end_qn = 64, grid = 0.25, swing = 0 })
  for i = 2, #notes do
    ok(math.abs(index_of[notes[i].pitch] - index_of[notes[i - 1].pitch]) <= 1)
  end
end)

test("rest probability thins the output", function()
  local dense = defaults({ seed = 4, rest = 0, lengths = "short" })
  local sparse = defaults({ seed = 4, rest = 80, lengths = "short" })
  local ctx = { start_qn = 0, end_qn = 32, grid = 0.25, swing = 0 }
  ok(#core.generate(sparse, ctx) < #core.generate(dense, ctx) / 2)
end)

test("motif repeats when mutate is zero", function()
  local s = defaults({ seed = 8, motif_len = 4, mutate = 0, quantize = 100, lengths = "short", rest = 0 })
  local notes = core.generate(s, { start_qn = 0, end_qn = 16, grid = 0.25, swing = 0 })
  local bars = {}
  for _, n in ipairs(notes) do
    local bar = math.floor(n.start_qn / 4 + 1e-9)
    bars[bar] = bars[bar] or {}
    table.insert(bars[bar], string.format("%.4f:%d", n.start_qn - bar * 4, n.pitch))
  end
  local first = table.concat(bars[0], " ")
  for bar = 1, 3 do
    eq(table.concat(bars[bar], " "), first, "bar " .. bar)
  end
end)

test("tonal pull makes the root come up more often", function()
  local function root_share(pull)
    local s = defaults({ seed = 6, tonal_pull = pull, root = 0, scale = "major", max_leap = 7 })
    local notes = core.generate(s, { start_qn = 0, end_qn = 256, grid = 0.25, swing = 0 })
    local roots = 0
    for _, n in ipairs(notes) do
      if n.pitch % 12 == 0 then
        roots = roots + 1
      end
    end
    return roots / #notes
  end
  ok(root_share(100) > root_share(0) * 1.5)
end)

test("repitch keeps rhythm, stays in key and is reproducible", function()
  local s = defaults({ seed = 21, root = 4, scale = "major", vel_variation = 0 })
  local notes = {}
  for i = 0, 15 do
    notes[#notes + 1] = { idx = i, start_qn = i * 0.5, end_qn = i * 0.5 + 0.4, pitch = 60, vel = 100, muted = false }
  end
  local a = core.repitch(s, { notes = notes })
  local b = core.repitch(s, { notes = notes })
  eq(#a, 16)
  for i, c in ipairs(a) do
    eq(c.pitch, b[i].pitch)
    ok(in_scale(s, c.pitch))
    eq(c.vel, 100, "0% variation keeps velocities")
    eq(c.muted, false, "no thinning by default")
  end
end)

test("velocity variation spreads velocities around the base without reshuffling notes", function()
  local function run(variation)
    local s = defaults({ seed = 3, vel_variation = variation })
    return core.generate(s, { start_qn = 0, end_qn = 32, grid = 0.25, swing = 0 })
  end
  local flat, wide = run(0), run(100)
  eq(#flat, #wide, "same notes either way")
  local lo, hi = 127, 1
  for i, n in ipairs(flat) do
    eq(n.vel, 96, "0% plays every note at the same level")
    eq(n.pitch, wide[i].pitch)
    lo, hi = math.min(lo, wide[i].vel), math.max(hi, wide[i].vel)
  end
  ok(lo >= 56 and hi <= 127, "100% stays within +/-40")
  ok(hi - lo > 40, "100% spreads velocities widely")
end)

test("re-pitch variation moves velocities around each note's own", function()
  local s = defaults({ seed = 5, vel_variation = 50 })
  local notes = {}
  for i = 0, 31 do
    notes[#notes + 1] = { idx = i, start_qn = i, end_qn = i + 0.5, pitch = 60, vel = 40, muted = false }
  end
  local moved = 0
  for _, c in ipairs(core.repitch(s, { notes = notes })) do
    ok(math.abs(c.vel - 40) <= 20)
    if c.vel ~= 40 then
      moved = moved + 1
    end
  end
  ok(moved > 16)
end)

test("repitch gives overlapping and stacked notes distinct pitches", function()
  for seed = 1, 40 do
    local s = defaults({ seed = seed, max_leap = 1, repeat_weight = 5 })
    local notes = {
      { idx = 0, start_qn = 0, end_qn = 2, pitch = 60, vel = 90, muted = false },
      { idx = 1, start_qn = 0, end_qn = 2, pitch = 64, vel = 90, muted = false },
      { idx = 2, start_qn = 0, end_qn = 2, pitch = 67, vel = 90, muted = false },
      { idx = 3, start_qn = 1, end_qn = 3, pitch = 72, vel = 90, muted = false },
    }
    local changes = core.repitch(s, { notes = notes })
    local by_idx = {}
    for _, c in ipairs(changes) do
      by_idx[c.idx] = c.pitch
    end
    local seen = {}
    for i = 0, 3 do
      ok(not seen[by_idx[i]], "duplicate pitch among overlapping notes (seed " .. seed .. ")")
      seen[by_idx[i]] = true
    end
  end
end)

test("repitch thinning mutes a share of notes", function()
  local s = defaults({ seed = 2, thin = 50 })
  local notes = {}
  for i = 0, 99 do
    notes[#notes + 1] = { idx = i, start_qn = i, end_qn = i + 0.5, pitch = 60, vel = 100, muted = false }
  end
  local muted = 0
  for _, c in ipairs(core.repitch(s, { notes = notes })) do
    if c.muted then
      muted = muted + 1
    end
  end
  ok(muted > 30 and muted < 70, "muted " .. muted)
end)

test("surprise stays within musical bounds", function()
  local r = core.rng(77)
  for _ = 1, 50 do
    local s = core.surprise(r, defaults())
    local clean = settings.sanitize(s)
    eq(clean.low_octave, s.low_octave)
    eq(clean.high_octave, s.high_octave)
    ok(s.high_octave > s.low_octave)
    ok(#core.generate(clean, { start_qn = 0, end_qn = 16, grid = 0.25, swing = 0 }) > 0)
  end
end)
