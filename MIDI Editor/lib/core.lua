-- @noindex

local M = {}

M.NOTE_NAMES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }

M.SCALES = {
  { id = "major", name = "Major", intervals = { 0, 2, 4, 5, 7, 9, 11 } },
  { id = "minor", name = "Natural minor", intervals = { 0, 2, 3, 5, 7, 8, 10 } },
  { id = "harmonic_minor", name = "Harmonic minor", intervals = { 0, 2, 3, 5, 7, 8, 11 } },
  { id = "melodic_minor", name = "Melodic minor", intervals = { 0, 2, 3, 5, 7, 9, 11 } },
  { id = "dorian", name = "Dorian", intervals = { 0, 2, 3, 5, 7, 9, 10 } },
  { id = "phrygian", name = "Phrygian", intervals = { 0, 1, 3, 5, 7, 8, 10 } },
  { id = "lydian", name = "Lydian", intervals = { 0, 2, 4, 6, 7, 9, 11 } },
  { id = "mixolydian", name = "Mixolydian", intervals = { 0, 2, 4, 5, 7, 9, 10 } },
  { id = "locrian", name = "Locrian", intervals = { 0, 1, 3, 5, 6, 8, 10 } },
  { id = "major_pentatonic", name = "Major pentatonic", intervals = { 0, 2, 4, 7, 9 } },
  { id = "minor_pentatonic", name = "Minor pentatonic", intervals = { 0, 3, 5, 7, 10 } },
  { id = "blues", name = "Blues", intervals = { 0, 3, 5, 6, 7, 10 } },
  { id = "chromatic", name = "Chromatic", intervals = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } },
}

local SCALE_BY_ID = {}
for _, scale in ipairs(M.SCALES) do
  SCALE_BY_ID[scale.id] = scale
end

M.FREE_LENGTHS = { 0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4 }

local MASK = 0xffffffff
local EPS = 1e-9

local function fmix32(h)
  h = h & MASK
  h = h ~ (h >> 16)
  h = (h * 0x85ebca6b) & MASK
  h = h ~ (h >> 13)
  h = (h * 0xc2b2ae35) & MASK
  h = h ~ (h >> 16)
  return h
end

local Rng = {}
Rng.__index = Rng

function M.rng(seed)
  local state = fmix32(math.tointeger(seed) or math.floor(tonumber(seed) or 1))
  if state == 0 then
    state = 0x6d2b79f5
  end
  return setmetatable({ state = state }, Rng)
end

function Rng:u32()
  local x = self.state
  x = x ~ ((x << 13) & MASK)
  x = x ~ (x >> 17)
  x = x ~ ((x << 5) & MASK)
  self.state = x
  return x
end

function Rng:float()
  return self:u32() / 4294967296.0
end

function Rng:int(lo, hi)
  if hi <= lo then
    return lo
  end
  return lo + math.floor(self:float() * (hi - lo + 1))
end

function Rng:chance(p)
  return self:float() < p
end

function Rng:pick(list)
  return list[self:int(1, #list)]
end

function Rng:weighted(weights)
  local total = 0
  for _, w in ipairs(weights) do
    total = total + w
  end
  if total <= 0 then
    return nil
  end
  local r = self:float() * total
  for i, w in ipairs(weights) do
    r = r - w
    if r < 0 then
      return i
    end
  end
  for i = #weights, 1, -1 do
    if weights[i] > 0 then
      return i
    end
  end
end

function M.new_seed(entropy)
  local n = math.floor((tonumber(entropy) or os.time()) * 1000)
  local seed = fmix32(n ~ (n >> 32)) & 0x7fffffff
  return seed == 0 and 1 or seed
end

function M.parse_scale_string(str)
  if type(str) ~= "string" or #str ~= 12 then
    return nil
  end
  local intervals = {}
  for i = 1, 12 do
    local c = str:sub(i, i)
    if c ~= "0" then
      intervals[#intervals + 1] = i - 1
    end
  end
  if #intervals == 0 or intervals[1] ~= 0 then
    return nil
  end
  return intervals
end

function M.scale_id_for(intervals)
  for _, scale in ipairs(M.SCALES) do
    if #scale.intervals == #intervals then
      local same = true
      for i, v in ipairs(scale.intervals) do
        if intervals[i] ~= v then
          same = false
          break
        end
      end
      if same then
        return scale.id
      end
    end
  end
end

function M.scale_name(s)
  if s.scale == "custom" then
    return "Custom (editor)"
  end
  local scale = SCALE_BY_ID[s.scale]
  return scale and scale.name or "Major"
end

function M.scale_intervals(s)
  if s.scale == "custom" then
    local parsed = M.parse_scale_string(s.scale_string)
    if parsed then
      return parsed
    end
  end
  local scale = SCALE_BY_ID[s.scale] or SCALE_BY_ID.major
  return scale.intervals
end

function M.octave_base(octave)
  return 12 * (octave + 1)
end

function M.pitch_pool(root, intervals, low_octave, high_octave)
  local in_scale = {}
  for _, interval in ipairs(intervals) do
    in_scale[interval % 12] = true
  end
  local lo = math.max(0, M.octave_base(low_octave))
  local hi = math.min(127, M.octave_base(high_octave) + 11)
  local pool = {}
  for pitch = lo, hi do
    local interval = (pitch - root) % 12
    if in_scale[interval] then
      pool[#pool + 1] = { pitch = pitch, interval = interval }
    end
  end
  return pool
end

local function degree_weight(s, interval)
  if interval == 0 then
    return s.root_weight
  end
  if interval == 7 then
    return s.fifth_weight
  end
  return 1
end

function M.reflect(j, n)
  if n <= 1 then
    return 1
  end
  local period = 2 * (n - 1)
  local k = (j - 1) % period
  if k > n - 1 then
    k = period - k
  end
  return k + 1
end

local function pick_any(rng, s, pool, exclude)
  local weights = {}
  for i, entry in ipairs(pool) do
    weights[i] = (exclude and exclude[entry.pitch]) and 0 or degree_weight(s, entry.interval)
  end
  return rng:weighted(weights)
end

function M.step(rng, s, pool, from, exclude)
  local n = #pool
  if not from then
    return pick_any(rng, s, pool, exclude) or 1
  end
  local leap = math.max(1, s.max_leap)
  local weights = {}
  for i = 1, n do
    weights[i] = 0
  end
  for d = -leap, leap do
    local j = M.reflect(from + d, n)
    if not (exclude and exclude[pool[j].pitch]) then
      local a = math.abs(d)
      local leap_weight = a == 0 and s.repeat_weight or 1 / (1 + 0.5 * (a - 1))
      weights[j] = weights[j] + degree_weight(s, pool[j].interval) * leap_weight
    end
  end
  return rng:weighted(weights) or pick_any(rng, s, pool, exclude) or from
end

function M.grid_line(n, grid, swing)
  local offset = (n % 2 == 1) and swing * grid * 0.5 or 0
  return n * grid + offset
end

function M.snap(qn, grid, swing)
  local n0 = math.floor(qn / grid)
  local best, best_dist
  for n = n0 - 1, n0 + 2 do
    local line = M.grid_line(n, grid, swing)
    local dist = math.abs(line - qn)
    if not best_dist or dist < best_dist - EPS then
      best, best_dist = line, dist
    end
  end
  return best
end

function M.quantize(qn, grid, swing, strength)
  if strength <= 0 or grid <= 0 then
    return qn
  end
  return qn + (M.snap(qn, grid, swing) - qn) * strength
end

function M.resolve_grid(s, ctx)
  if s.grid and s.grid > 0 then
    return s.grid, 0
  end
  local grid = ctx.grid and ctx.grid > 0 and ctx.grid or 0.25
  return grid, ctx.swing or 0
end

local function lerp(a, b, f)
  return a + (b - a) * f
end

local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function rest_at(s, f)
  return clamp(lerp(s.rest, s.rest_end, f), 0, 100) / 100
end

local function velocity(rng, s, f)
  local v = rng:int(s.vel_min, s.vel_max) + math.floor(s.vel_end * f + 0.5)
  return clamp(v, 1, 127)
end

local function length_choices(s)
  local out = {}
  for _, len in ipairs(M.FREE_LENGTHS) do
    if len >= s.len_min - EPS and len <= s.len_max + EPS then
      out[#out + 1] = len
    end
  end
  if #out == 0 then
    out[1] = s.len_min
  end
  return out
end

local function rhythm(rng, s, length, ramp)
  local choices = length_choices(s)
  local events = {}
  local t = 0
  while t < length - EPS do
    local d = rng:pick(choices)
    local f = ramp and t / length or 0
    events[#events + 1] = { t = t, d = d, rest = rng:chance(rest_at(s, f)) }
    t = t + d
  end
  return events
end

local function melody(rng, s, pool, events)
  local prev
  for _, ev in ipairs(events) do
    if not ev.rest then
      prev = M.step(rng, s, pool, prev)
      ev.index = prev
    end
  end
end

local function motif_events(rng, s, pool, length)
  local motif_len = s.motif_len
  local motif = rhythm(rng, s, math.min(motif_len, length), false)
  melody(rng, s, pool, motif)
  local mutate = clamp(s.mutate, 0, 100) / 100
  local events = {}
  local offset = 0
  local prev
  local first = true
  while offset < length - EPS do
    for _, ev in ipairs(motif) do
      local t = offset + ev.t
      if t >= length - EPS then
        break
      end
      local copy = { t = t, d = ev.d, rest = ev.rest, index = ev.index }
      if not first then
        if rng:chance(mutate) then
          copy.index = M.step(rng, s, pool, prev or ev.index)
        end
        if rng:chance(mutate * 0.25) then
          copy.rest = not copy.rest
          if not copy.rest and not copy.index then
            copy.index = M.step(rng, s, pool, prev)
          end
        end
      end
      if not copy.rest then
        prev = copy.index
      end
      events[#events + 1] = copy
    end
    offset = offset + motif_len
    first = false
  end
  return events
end

function M.generate(s, ctx)
  local rng = M.rng(s.seed)
  local pool = M.pitch_pool(s.root, M.scale_intervals(s), s.low_octave, s.high_octave)
  local start_qn, end_qn = ctx.start_qn, ctx.end_qn
  local length = end_qn - start_qn
  if #pool == 0 or length <= EPS then
    return {}
  end

  local events
  if s.motif_len and s.motif_len > 0 then
    events = motif_events(rng, s, pool, length)
  else
    events = rhythm(rng, s, length, true)
    melody(rng, s, pool, events)
  end

  local grid, swing = M.resolve_grid(s, ctx)
  local strength = clamp(s.quantize, 0, 100) / 100
  local gate = clamp(s.gate, 5, 100) / 100
  local min_len = math.min(grid, 0.25) * 0.25

  local notes = {}
  local last_start = -math.huge
  for _, ev in ipairs(events) do
    if not ev.rest and ev.index then
      local f = ev.t / length
      local raw_start = start_qn + ev.t
      local note_start = math.max(start_qn, M.quantize(raw_start, grid, swing, strength))
      local note_end = M.quantize(raw_start + ev.d, grid, swing, strength)
      if note_end - note_start < min_len then
        note_end = note_start + grid
      end
      note_end = note_start + (note_end - note_start) * gate
      note_end = math.min(note_end, end_qn)
      local vel = velocity(rng, s, f)
      if note_start < end_qn - EPS and note_start > last_start + EPS and note_end - note_start >= min_len then
        local prev = notes[#notes]
        if prev and prev.end_qn > note_start then
          prev.end_qn = note_start
        end
        notes[#notes + 1] = {
          start_qn = note_start,
          end_qn = note_end,
          pitch = pool[ev.index].pitch,
          vel = vel,
        }
        last_start = note_start
      end
    end
  end

  for i = #notes, 1, -1 do
    if notes[i].end_qn - notes[i].start_qn < min_len then
      table.remove(notes, i)
    end
  end
  return notes
end

local function nearest_index(pool, pitch)
  local best, best_dist = 1, math.huge
  for i, entry in ipairs(pool) do
    local dist = math.abs(entry.pitch - pitch)
    if dist < best_dist then
      best, best_dist = i, dist
    end
  end
  return best
end

function M.repitch(s, ctx)
  local rng = M.rng(s.seed)
  local pool = M.pitch_pool(s.root, M.scale_intervals(s), s.low_octave, s.high_octave)
  if #pool == 0 then
    return {}
  end

  local order = {}
  for i, note in ipairs(ctx.notes) do
    order[i] = note
  end
  table.sort(order, function(a, b)
    if math.abs(a.start_qn - b.start_qn) > EPS then
      return a.start_qn < b.start_qn
    end
    if a.pitch ~= b.pitch then
      return a.pitch < b.pitch
    end
    return a.idx < b.idx
  end)

  local first_qn = order[1] and order[1].start_qn or 0
  local last_qn = order[#order] and order[#order].start_qn or 0
  local span = last_qn - first_qn

  local changes = {}
  local assigned = {}
  local prev
  for _, note in ipairs(order) do
    local exclude = {}
    for _, other in ipairs(assigned) do
      if other.end_qn > note.start_qn + EPS and other.start_qn < note.end_qn - EPS then
        exclude[other.pitch] = true
      end
    end
    local index = M.step(rng, s, pool, prev, exclude)
    if exclude[pool[index].pitch] then
      index = nearest_index(pool, note.pitch)
    end
    local pitch = pool[index].pitch
    if exclude[pitch] then
      pitch = note.pitch
    end
    prev = index

    local f = span > EPS and (note.start_qn - first_qn) / span or 0
    local muted = note.muted
    if rng:chance(clamp(s.thin, 0, 100) / 100) then
      muted = true
    end
    local vel = note.vel
    local rolled = velocity(rng, s, f)
    if s.repitch_velocity then
      vel = rolled
    end

    assigned[#assigned + 1] = { start_qn = note.start_qn, end_qn = note.end_qn, pitch = pitch }
    changes[#changes + 1] = { idx = note.idx, pitch = pitch, vel = vel, muted = muted }
  end
  return changes
end

local SURPRISE_SCALES = {
  "major",
  "minor",
  "dorian",
  "mixolydian",
  "harmonic_minor",
  "phrygian",
  "lydian",
  "major_pentatonic",
  "minor_pentatonic",
  "blues",
}

local SURPRISE_LENGTHS = {
  { 0.25, 0.5 },
  { 0.25, 1 },
  { 0.5, 1 },
  { 0.5, 2 },
  { 1, 4 },
}

function M.surprise(rng, s)
  local out = {}
  for k, v in pairs(s) do
    out[k] = v
  end
  out.root = rng:int(0, 11)
  out.scale = rng:pick(SURPRISE_SCALES)
  out.low_octave = rng:int(2, 4)
  out.high_octave = out.low_octave + rng:int(1, 2)
  out.max_leap = rng:int(1, 4)
  out.root_weight = rng:pick({ 1, 2, 3, 4 })
  out.fifth_weight = rng:pick({ 1, 1.5, 2, 3 })
  out.repeat_weight = rng:pick({ 0, 0.2, 0.4, 0.8 })
  out.rest = rng:pick({ 0, 10, 20, 30 })
  out.rest_end = rng:chance(0.3) and rng:pick({ 0, 20, 40, 60 }) or out.rest
  local lengths = rng:pick(SURPRISE_LENGTHS)
  out.len_min, out.len_max = lengths[1], lengths[2]
  out.quantize = rng:pick({ 100, 100, 100, 75, 50 })
  out.gate = rng:pick({ 50, 75, 90, 100 })
  out.motif_len = rng:pick({ 0, 0, 2, 4 })
  out.mutate = rng:pick({ 10, 25, 40 })
  out.vel_end = rng:chance(0.3) and rng:pick({ -30, -15, 15, 30 }) or 0
  out.seed = M.new_seed(rng:u32())
  return out
end

return M
