-- @noindex

local M = {}

M.DEFAULTS = {
  ceiling = -1.0,
  max_gr = 3,
  eq_cap = 4,
  tolerance = 0.3,
  passes = 3,
  section_seconds = 30,
}

function M.target_lufs(mode, reference_lufs)
  if mode == "reference" then
    return reference_lufs
  end
  return tonumber(mode)
end

-- Drive is the gain pushed into the limiter. Without modeling ReaLimit, the
-- most it may reduce the loudest true peak is the cap, so drive can't exceed
-- the headroom between that peak and the ceiling, plus the cap.
function M.max_drive(true_peak, ceiling, max_gr)
  return ceiling - true_peak + max_gr
end

function M.first_drive(mix_lufs, target, max_drive)
  return math.max(0, math.min(target - mix_lufs, max_drive))
end

function M.next_drive(drive, measured, target, max_drive)
  return math.max(0, math.min(drive + (target - measured), max_drive))
end

function M.done(measured, target, tolerance)
  return math.abs(target - measured) <= (tolerance or M.DEFAULTS.tolerance)
end

function M.shortfall(measured, target, tolerance)
  local gap = target - measured
  if gap > (tolerance or M.DEFAULTS.tolerance) then
    return gap
  end
  return nil
end

function M.plr(true_peak, lufs)
  return true_peak - lufs
end

function M.lossy(path)
  local ext = (path:match("%.([%w]+)$") or ""):lower()
  local lossy = { mp3 = true, m4a = true, aac = true, ogg = true, opus = true, wma = true, mp4 = true }
  return lossy[ext] == true
end

function M.mix_checks(stats, opts)
  opts = opts or {}
  local out = {}
  if stats.peak_db >= -0.1 then
    out[#out + 1] = string.format("The mix peaks at %.1f dBFS before Stockpot's chain. If tracks or buses clip on the way in, the limiter can't undo it. Pull the faders down until the master peaks around -6 dBFS.", stats.peak_db)
  end
  if stats.correlation < 0 then
    out[#out + 1] = string.format("Stereo correlation is %.2f, so parts of the mix cancel in mono. Check for a phase-flipped track or an overly wide stereo effect.", stats.correlation)
  elseif stats.correlation < 0.2 then
    out[#out + 1] = string.format("Stereo correlation is %.2f, which is very wide. Check how it sounds in mono.", stats.correlation)
  end
  local dc = math.max(math.abs(stats.dc_l), math.abs(stats.dc_r))
  if dc > 0.001 then
    out[#out + 1] = string.format("The mix has a DC offset (%.4f). A high-pass around 20 Hz on the offending track removes it and frees up headroom.", dc)
  end
  if opts.soloed then
    out[#out + 1] = "Some tracks are soloed, so Stockpot only heard those. Unsolo them and run it again if that wasn't on purpose."
  end
  if opts.side_db and opts.side_db > 3 then
    out[#out + 1] = string.format("Your mix's sides sit %.1f dB lower than the reference's. Stockpot's EQ is stereo, so widen it in the mix if you want that width.", opts.side_db)
  elseif opts.side_db and opts.side_db < -3 then
    out[#out + 1] = string.format("Your mix's sides sit %.1f dB higher than the reference's, so it's wider. Check the mono fold-down.", -opts.side_db)
  end
  return out
end

M.REMINDERS = {
  "Rendering to 16-bit? Turn on dither in the render dialog.",
  "The -1 dBTP ceiling leaves room for MP3 and AAC encoding, which can push peaks over 0 dB.",
  "Streaming services turn loud masters down, so louder than the reference rarely helps.",
}

return M
