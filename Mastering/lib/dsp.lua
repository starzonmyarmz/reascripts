-- @noindex

local M = {}

local log, sqrt, cos, sin, pi, abs, floor, tan = math.log, math.sqrt, math.cos, math.sin, math.pi, math.abs, math.floor, math.tan
local LN10 = log(10)

function M.db(amp)
  if amp <= 0 then
    return -math.huge
  end
  return 20 * log(amp) / LN10
end

function M.amp(db)
  return 10 ^ (db / 20)
end

function M.power_db(p)
  if p <= 0 then
    return -math.huge
  end
  return 10 * log(p) / LN10
end

function M.fft(re, im, n)
  local j = 1
  for i = 1, n - 1 do
    if i < j then
      re[i], re[j] = re[j], re[i]
      im[i], im[j] = im[j], im[i]
    end
    local m = n >> 1
    while m >= 1 and j > m do
      j = j - m
      m = m >> 1
    end
    j = j + m
  end
  local len = 2
  while len <= n do
    local half = len >> 1
    local ang = -2 * pi / len
    local wr, wi = cos(ang), sin(ang)
    for start = 1, n, len do
      local cr, ci = 1, 0
      for k = 0, half - 1 do
        local a, b = start + k, start + k + half
        local tr = re[b] * cr - im[b] * ci
        local ti = re[b] * ci + im[b] * cr
        re[b], im[b] = re[a] - tr, im[a] - ti
        re[a], im[a] = re[a] + tr, im[a] + ti
        cr, ci = cr * wr - ci * wi, cr * wi + ci * wr
      end
    end
    len = len << 1
  end
end

function M.hann(n)
  local w = {}
  for i = 1, n do
    w[i] = 0.5 - 0.5 * cos(2 * pi * (i - 1) / n)
  end
  return w
end

function M.spectrum_new(n, srate)
  local acc = { n = n, srate = srate, window = M.hann(n), mid = {}, side = {}, frames = 0, re = {}, im = {} }
  for k = 1, n // 2 + 1 do
    acc.mid[k], acc.side[k] = 0, 0
  end
  return acc
end

-- Mid goes in the real part and side in the imaginary part, so one FFT
-- yields both spectra: X[k] = (Z[k] + conj(Z[n-k])) / 2, Y[k] = (Z[k] - conj(Z[n-k])) / 2i.
function M.spectrum_add(acc, buf, offset, stride)
  local n, w, re, im = acc.n, acc.window, acc.re, acc.im
  for i = 1, n do
    local p = offset + (i - 1) * stride
    local l, r = buf[p], buf[p + 1]
    re[i] = (l + r) * 0.5 * w[i]
    im[i] = (l - r) * 0.5 * w[i]
  end
  M.fft(re, im, n)
  local mid, side = acc.mid, acc.side
  for k = 0, n // 2 do
    local a = k + 1
    local b = (n - k) % n + 1
    local zr, zi, cr, ci = re[a], im[a], re[b], -im[b]
    local xr, xi = (zr + cr) * 0.5, (zi + ci) * 0.5
    local yr, yi = (zi - ci) * 0.5, -(zr - cr) * 0.5
    mid[a] = mid[a] + xr * xr + xi * xi
    side[a] = side[a] + yr * yr + yi * yi
  end
  acc.frames = acc.frames + 1
end

function M.band_centers(lo, hi, per_octave)
  local centers = {}
  local f = lo
  while f <= hi * 1.0001 do
    centers[#centers + 1] = f
    f = f * 2 ^ (1 / per_octave)
  end
  return centers
end

function M.spectrum_bands(acc, centers, width_oct)
  local n, sr = acc.n, acc.srate
  local half = 2 ^ (width_oct / 2)
  local frames = math.max(acc.frames, 1)
  local mid_db, side_db = {}, {}
  for i, fc in ipairs(centers) do
    local k0 = math.max(1, floor(fc / half * n / sr + 0.5))
    local k1 = math.min(n // 2, math.max(k0, floor(fc * half * n / sr + 0.5)))
    local pm, ps = 0, 0
    for k = k0, k1 do
      pm = pm + acc.mid[k + 1]
      ps = ps + acc.side[k + 1]
    end
    local count = (k1 - k0 + 1) * frames
    mid_db[i] = M.power_db(pm / count + 1e-20)
    side_db[i] = M.power_db(ps / count + 1e-20)
  end
  return mid_db, side_db
end

function M.smooth(values, centers, width_oct)
  local out = {}
  local half = width_oct / 2
  for i, fc in ipairs(centers) do
    local sum, weight = 0, 0
    for j, f in ipairs(centers) do
      local d = abs(log(f / fc) / log(2))
      if d <= half then
        local wgt = 1 - d / (half + 1e-9) * 0.5
        sum = sum + values[j] * wgt
        weight = weight + wgt
      end
    end
    out[i] = sum / weight
  end
  return out
end

local function biquad(b0, b1, b2, a1, a2)
  return { b0, b1, b2, a1, a2 }
end

-- K-weighting per ITU-R BS.1770-4, derived for any sample rate the way libebur128 does.
function M.k_weighting(fs)
  local f0, G, Q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
  local K = tan(pi * f0 / fs)
  local Vh = 10 ^ (G / 20)
  local Vb = Vh ^ 0.4996667741545416
  local a0 = 1 + K / Q + K * K
  local shelf = biquad((Vh + Vb * K / Q + K * K) / a0, 2 * (K * K - Vh) / a0, (Vh - Vb * K / Q + K * K) / a0, 2 * (K * K - 1) / a0, (1 - K / Q + K * K) / a0)
  f0, Q = 38.13547087602444, 0.5003270373238773
  K = tan(pi * f0 / fs)
  local d = 1 + K / Q + K * K
  local hp = biquad(1, -2, 1, 2 * (K * K - 1) / d, (1 - K / Q + K * K) / d)
  return shelf, hp
end

local SEGMENT = 0.1

function M.meter_new(fs)
  local shelf, hp = M.k_weighting(fs)
  return {
    fs = fs,
    shelf = shelf,
    hp = hp,
    state = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    seg_len = floor(fs * SEGMENT + 0.5),
    seg_fill = 0,
    seg_sum = 0,
    segments = {},
    frames = 0,
    peak = 0,
    sum_l = 0,
    sum_r = 0,
    sum_ll = 0,
    sum_rr = 0,
    sum_lr = 0,
  }
end

function M.meter_add(m, buf, frames, channels)
  channels = channels or 2
  local s1, s2 = m.shelf, m.hp
  local sb0, sb1, sb2, sa1, sa2 = s1[1], s1[2], s1[3], s1[4], s1[5]
  local hb0, hb1, hb2, ha1, ha2 = s2[1], s2[2], s2[3], s2[4], s2[5]
  local st = m.state
  local lx1, lx2, ly1, ly2, lz1, lz2 = st[1], st[2], st[3], st[4], st[5], st[6]
  local rx1, rx2, ry1, ry2, rz1, rz2 = st[7], st[8], st[9], st[10], st[11], st[12]
  local seg_len, seg_fill, seg_sum = m.seg_len, m.seg_fill, m.seg_sum
  local segments = m.segments
  local peak, sum_l, sum_r, sum_ll, sum_rr, sum_lr = m.peak, m.sum_l, m.sum_r, m.sum_ll, m.sum_rr, m.sum_lr
  for i = 0, frames - 1 do
    local l = buf[i * channels + 1]
    local r = channels > 1 and buf[i * channels + 2] or l
    local al, ar = l < 0 and -l or l, r < 0 and -r or r
    if al > peak then
      peak = al
    end
    if ar > peak then
      peak = ar
    end
    sum_l, sum_r = sum_l + l, sum_r + r
    sum_ll, sum_rr, sum_lr = sum_ll + l * l, sum_rr + r * r, sum_lr + l * r

    local y = sb0 * l + sb1 * lx1 + sb2 * lx2 - sa1 * ly1 - sa2 * ly2
    local z = hb0 * y + hb1 * ly1 + hb2 * ly2 - ha1 * lz1 - ha2 * lz2
    lx2, lx1, ly2, ly1, lz2, lz1 = lx1, l, ly1, y, lz1, z
    seg_sum = seg_sum + z * z

    y = sb0 * r + sb1 * rx1 + sb2 * rx2 - sa1 * ry1 - sa2 * ry2
    z = hb0 * y + hb1 * ry1 + hb2 * ry2 - ha1 * rz1 - ha2 * rz2
    rx2, rx1, ry2, ry1, rz2, rz1 = rx1, r, ry1, y, rz1, z
    seg_sum = seg_sum + z * z

    seg_fill = seg_fill + 1
    if seg_fill == seg_len then
      segments[#segments + 1] = seg_sum / seg_len
      seg_fill, seg_sum = 0, 0
    end
  end
  st[1], st[2], st[3], st[4], st[5], st[6] = lx1, lx2, ly1, ly2, lz1, lz2
  st[7], st[8], st[9], st[10], st[11], st[12] = rx1, rx2, ry1, ry2, rz1, rz2
  m.seg_fill, m.seg_sum = seg_fill, seg_sum
  m.peak, m.sum_l, m.sum_r, m.sum_ll, m.sum_rr, m.sum_lr = peak, sum_l, sum_r, sum_ll, sum_rr, sum_lr
  m.frames = m.frames + frames
end

local function lufs(p)
  if p <= 0 then
    return -math.huge
  end
  return -0.691 + 10 * log(p) / LN10
end
M.lufs = lufs

local function windows(segments, first, last, size)
  local out = {}
  if last - first + 1 < size then
    return out
  end
  local sum = 0
  for i = first, first + size - 1 do
    sum = sum + segments[i]
  end
  out[1] = sum / size
  for i = first + size, last do
    sum = sum + segments[i] - segments[i - size]
    out[#out + 1] = sum / size
  end
  return out
end

local function gated_mean(powers, relative_lu)
  local sum, n = 0, 0
  local abs_gate = 10 ^ ((-70 + 0.691) / 10)
  for _, p in ipairs(powers) do
    if p > abs_gate then
      sum, n = sum + p, n + 1
    end
  end
  if n == 0 then
    return nil
  end
  local rel_gate = sum / n * 10 ^ (relative_lu / 10)
  local kept = {}
  for _, p in ipairs(powers) do
    if p > abs_gate and p > rel_gate then
      kept[#kept + 1] = p
    end
  end
  return kept
end

function M.integrated(segments, first, last)
  first, last = first or 1, last or #segments
  local blocks = windows(segments, first, last, 4)
  if #blocks == 0 and last >= first then
    local sum = 0
    for i = first, last do
      sum = sum + segments[i]
    end
    blocks = { sum / (last - first + 1) }
  end
  local kept = gated_mean(blocks, -10)
  if not kept or #kept == 0 then
    return -math.huge
  end
  local sum = 0
  for _, p in ipairs(kept) do
    sum = sum + p
  end
  return lufs(sum / #kept)
end

local function percentile(sorted, q)
  local pos = 1 + (#sorted - 1) * q
  local lo = floor(pos)
  local hi = math.min(#sorted, lo + 1)
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo)
end

function M.loudness_range(segments)
  local st = windows(segments, 1, #segments, 30)
  local kept = gated_mean(st, -20)
  if not kept or #kept < 2 then
    return 0
  end
  local values = {}
  for i, p in ipairs(kept) do
    values[i] = lufs(p)
  end
  table.sort(values)
  return percentile(values, 0.95) - percentile(values, 0.10)
end

local function max_of(list)
  local best = 0
  for _, p in ipairs(list) do
    if p > best then
      best = p
    end
  end
  return best
end

function M.loudest_section(segments, seconds)
  local size = math.max(1, floor(seconds / SEGMENT + 0.5))
  if #segments <= size then
    return 0, #segments * SEGMENT, 1, #segments
  end
  local means = windows(segments, 1, #segments, size)
  local best, at = -1, 1
  for i, p in ipairs(means) do
    if p > best then
      best, at = p, i
    end
  end
  return (at - 1) * SEGMENT, size * SEGMENT, at, at + size - 1
end

function M.meter_result(m)
  local segs = m.segments
  local frames = math.max(m.frames, 1)
  local denom = sqrt(m.sum_ll * m.sum_rr)
  return {
    integrated = M.integrated(segs),
    lra = M.loudness_range(segs),
    short_max = lufs(max_of(windows(segs, 1, #segs, 30))),
    momentary_max = lufs(max_of(windows(segs, 1, #segs, 4))),
    peak_db = M.db(m.peak),
    dc_l = m.sum_l / frames,
    dc_r = m.sum_r / frames,
    correlation = denom > 0 and m.sum_lr / denom or 1,
    seconds = m.frames / m.fs,
    segments = segs,
  }
end

M.SEGMENT = SEGMENT

return M
