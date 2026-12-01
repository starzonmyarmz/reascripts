-- @noindex

local M = {}

local cos, sin, sqrt, pi, log, abs = math.cos, math.sin, math.sqrt, math.pi, math.log, math.abs

M.FS = 48000

function M.coeffs(kind, f0, gain, q, fs)
  fs = fs or M.FS
  local w0 = 2 * pi * f0 / fs
  local A = 10 ^ (gain / 40)
  local cw, alpha = cos(w0), sin(w0) / (2 * q)
  local b0, b1, b2, a0, a1, a2
  if kind == "peak" then
    b0, b1, b2 = 1 + alpha * A, -2 * cw, 1 - alpha * A
    a0, a1, a2 = 1 + alpha / A, -2 * cw, 1 - alpha / A
  elseif kind == "lowshelf" then
    local s = 2 * sqrt(A) * alpha
    b0 = A * ((A + 1) - (A - 1) * cw + s)
    b1 = 2 * A * ((A - 1) - (A + 1) * cw)
    b2 = A * ((A + 1) - (A - 1) * cw - s)
    a0 = (A + 1) + (A - 1) * cw + s
    a1 = -2 * ((A - 1) + (A + 1) * cw)
    a2 = (A + 1) + (A - 1) * cw - s
  elseif kind == "highshelf" then
    local s = 2 * sqrt(A) * alpha
    b0 = A * ((A + 1) + (A - 1) * cw + s)
    b1 = -2 * A * ((A - 1) + (A + 1) * cw)
    b2 = A * ((A + 1) + (A - 1) * cw - s)
    a0 = (A + 1) - (A - 1) * cw + s
    a1 = 2 * ((A - 1) - (A + 1) * cw)
    a2 = (A + 1) - (A - 1) * cw - s
  else
    error("unknown band type " .. tostring(kind))
  end
  return { b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0 }
end

function M.response_db(c, f, fs)
  fs = fs or M.FS
  local w = 2 * pi * f / fs
  local c1, s1, c2, s2 = cos(w), sin(w), cos(2 * w), sin(2 * w)
  local nr = c[1] + c[2] * c1 + c[3] * c2
  local ni = -(c[2] * s1 + c[3] * s2)
  local dr = 1 + c[4] * c1 + c[5] * c2
  local di = -(c[4] * s1 + c[5] * s2)
  return 10 * log((nr * nr + ni * ni) / (dr * dr + di * di)) / log(10)
end

function M.band_curve(band, centers, fs)
  local c = M.coeffs(band.kind, band.freq, band.gain, band.q, fs)
  local out = {}
  for i, f in ipairs(centers) do
    out[i] = M.response_db(c, f, fs)
  end
  return out
end

function M.weights(centers)
  local w = {}
  for i, f in ipairs(centers) do
    w[i] = (f >= 40 and f <= 16000) and 1 or 0.25
  end
  return w
end

function M.normalize(curve, centers)
  local sum, n = 0, 0
  for i, f in ipairs(centers) do
    if f >= 100 and f <= 8000 then
      sum, n = sum + curve[i], n + 1
    end
  end
  local mean = n > 0 and sum / n or 0
  local out = {}
  for i, v in ipairs(curve) do
    out[i] = v - mean
  end
  return out
end

local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function shape(kind, freq, q, centers, fs)
  local probe = 6
  local curve = M.band_curve({ kind = kind, freq = freq, gain = probe, q = q }, centers, fs)
  for i, v in ipairs(curve) do
    curve[i] = v / probe
  end
  return curve
end

local function candidates(centers, fs)
  local list = {}
  for _, f in ipairs({ 60, 80, 100, 125, 160, 200, 250 }) do
    list[#list + 1] = { kind = "lowshelf", freq = f, q = 0.707 }
  end
  for _, f in ipairs({ 3000, 4000, 5000, 6300, 8000, 10000, 12000 }) do
    list[#list + 1] = { kind = "highshelf", freq = f, q = 0.707 }
  end
  for _, f in ipairs(centers) do
    if f >= 50 and f <= 12000 then
      for _, q in ipairs({ 0.7, 1.0, 1.4, 2.0 }) do
        list[#list + 1] = { kind = "peak", freq = f, q = q }
      end
    end
  end
  for _, c in ipairs(list) do
    c.shape = shape(c.kind, c.freq, c.q, centers, fs)
  end
  return list
end

local function sse(residual, w)
  local s = 0
  for i, r in ipairs(residual) do
    s = s + w[i] * r * r
  end
  return s
end

local function near_existing(c, bands)
  for _, b in ipairs(bands) do
    if b.kind == c.kind and abs(log(c.freq / b.freq) / log(2)) < 1 then
      return true
    end
  end
  return false
end

local function best(cands, kind, residual, w, cap, bands)
  local pick
  for _, c in ipairs(cands) do
    if c.kind == kind and not near_existing(c, bands) then
      local num, den = 0, 0
      for i, s in ipairs(c.shape) do
        num = num + w[i] * residual[i] * s
        den = den + w[i] * s * s
      end
      if den > 0 then
        local wanted = num / den
        local g = clamp(wanted, -cap, cap)
        local gain = 2 * g * num - g * g * den
        if not pick or gain > pick.reduction then
          pick = { kind = c.kind, freq = c.freq, q = c.q, gain = g, wanted = wanted, reduction = gain }
        end
      end
    end
  end
  return pick
end

local function residual_without(target, bands, skip, centers, fs)
  local r = {}
  for i, v in ipairs(target) do
    r[i] = v
  end
  for j, b in ipairs(bands) do
    if j ~= skip then
      local curve = M.band_curve(b, centers, fs)
      for i, v in ipairs(curve) do
        r[i] = r[i] - v
      end
    end
  end
  return r
end

local function refine_gain(band, residual, w, centers, fs, cap)
  local function cost(g)
    local curve = M.band_curve({ kind = band.kind, freq = band.freq, gain = g, q = band.q }, centers, fs)
    local s = 0
    for i, r in ipairs(residual) do
      local e = r - curve[i]
      s = s + w[i] * e * e
    end
    return s
  end
  local lo, hi = -cap, cap
  local phi = (sqrt(5) - 1) / 2
  local x1, x2 = hi - phi * (hi - lo), lo + phi * (hi - lo)
  local f1, f2 = cost(x1), cost(x2)
  for _ = 1, 40 do
    if f1 < f2 then
      hi, x2, f2 = x2, x1, f1
      x1 = hi - phi * (hi - lo)
      f1 = cost(x1)
    else
      lo, x1, f1 = x1, x2, f2
      x2 = lo + phi * (hi - lo)
      f2 = cost(x2)
    end
  end
  return (lo + hi) / 2
end

local function round1(v)
  return math.floor(v * 10 + 0.5) / 10
end

function M.fit(centers, target, opts)
  opts = opts or {}
  local cap = opts.cap or 4
  local max_peaks = opts.peaks or 4
  local min_gain = opts.min_gain or 0.5
  local fs = opts.fs or M.FS
  local w = M.weights(centers)
  local cands = candidates(centers, fs)
  local bands = {}

  local residual = {}
  for i, v in ipairs(target) do
    residual[i] = v
  end
  local function take(pick)
    if pick and abs(pick.gain) >= min_gain and pick.reduction > 0 then
      bands[#bands + 1] = pick
      residual = residual_without(target, bands, nil, centers, fs)
      return true
    end
  end

  take(best(cands, "lowshelf", residual, w, cap, bands))
  take(best(cands, "highshelf", residual, w, cap, bands))
  for _ = 1, max_peaks do
    if not take(best(cands, "peak", residual, w, cap, bands)) then
      break
    end
  end

  for _ = 1, 3 do
    for j, b in ipairs(bands) do
      local r = residual_without(target, bands, j, centers, fs)
      b.gain = refine_gain(b, r, w, centers, fs, cap)
    end
  end

  local kept = {}
  for _, b in ipairs(bands) do
    b.gain = round1(b.gain)
    if abs(b.gain) >= min_gain then
      kept[#kept + 1] = { kind = b.kind, freq = b.freq, q = b.q, gain = b.gain, wanted = b.wanted }
    end
  end
  table.sort(kept, function(a, b)
    return a.freq < b.freq
  end)
  residual = residual_without(target, kept, nil, centers, fs)
  return {
    bands = kept,
    residual = residual,
    rms_before = sqrt(sse(target, w) / #target),
    rms_after = sqrt(sse(residual, w) / #target),
  }
end

function M.problems(centers, residual, opts)
  opts = opts or {}
  local threshold = opts.threshold or 3
  local found = {}
  for i, f in ipairs(centers) do
    local r = residual[i]
    if f >= 40 and f <= 16000 and abs(r) >= threshold then
      local is_peak = (i == 1 or abs(residual[i - 1]) <= abs(r)) and (i == #centers or abs(residual[i + 1]) < abs(r))
      if is_peak then
        found[#found + 1] = { freq = f, db = r }
      end
    end
  end
  table.sort(found, function(a, b)
    return abs(a.db) > abs(b.db)
  end)
  local kept = {}
  for _, p in ipairs(found) do
    local clash = false
    for _, k in ipairs(kept) do
      if abs(log(p.freq / k.freq) / log(2)) < 1 then
        clash = true
      end
    end
    if not clash then
      kept[#kept + 1] = p
    end
  end
  table.sort(kept, function(a, b)
    return a.freq < b.freq
  end)
  return kept
end

function M.format_freq(f)
  if f >= 1000 then
    local k = f / 1000
    return (k >= 10 and string.format("%.0f", k) or string.format("%.1f", k):gsub("%.0$", "")) .. " kHz"
  end
  if f >= 100 then
    return string.format("%.0f Hz", math.floor(f / 10 + 0.5) * 10)
  end
  return string.format("%.0f Hz", f)
end

local REGIONS = {
  { hi = 60, name = "sub", more = "more sub than the reference", less = "less sub than the reference" },
  { hi = 250, name = "low end", more = "heavier low end than the reference", less = "lighter low end than the reference" },
  { hi = 500, name = "low mids", more = "muddier than the reference here", less = "thinner than the reference here" },
  { hi = 2000, name = "mids", more = "boxier than the reference here", less = "more scooped than the reference here" },
  { hi = 6000, name = "presence", more = "harsher than the reference here", less = "less forward than the reference here" },
  { hi = math.huge, name = "top end", more = "brighter than the reference up top", less = "duller than the reference up top" },
}

function M.region(f)
  for _, r in ipairs(REGIONS) do
    if f < r.hi then
      return r
    end
  end
end

local function signed(db)
  return string.format("%.1f dB", abs(db))
end

function M.explain(band, reference_word)
  local region = M.region(band.freq)
  local why = band.gain < 0 and region.more or region.less
  if reference_word then
    why = why:gsub("the reference", reference_word)
  end
  local verb = band.gain < 0 and "Cut" or "Boost"
  local where
  if band.kind == "lowshelf" then
    where = "below " .. M.format_freq(band.freq)
  elseif band.kind == "highshelf" then
    where = "above " .. M.format_freq(band.freq)
  else
    where = "at " .. M.format_freq(band.freq)
  end
  local text = verb .. " " .. signed(band.gain) .. " " .. where .. ": " .. why .. "."
  if band.wanted and abs(band.wanted) > abs(band.gain) + 0.5 then
    text = text .. " It wanted " .. signed(band.wanted) .. "; capped."
  end
  return text
end

function M.explain_problem(p, reference_word)
  local region = M.region(p.freq)
  local word = reference_word or "the reference"
  local direction = p.db > 0 and "less" or "more"
  return string.format("Around %s (%s): your mix has %.1f dB %s than %s even after EQ. Fix it in the mix rather than on the master.", M.format_freq(p.freq), region.name, abs(p.db), direction, word)
end

return M
