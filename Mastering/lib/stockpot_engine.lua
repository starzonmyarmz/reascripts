-- @noindex

local analysis = require("stockpot_analysis")
local eqfit = require("stockpot_eqfit")
local plan = require("stockpot_plan")
local report = require("stockpot_report")
local rio = require("stockpot_reaper_io")

local M = {}

M.AUDIO = { wav = true, flac = true, aif = true, aiff = true, w64 = true, wv = true, mp3 = true, m4a = true, ogg = true, opus = true }
M.MAX_FOLDER_SONGS = 20

M.canceled = false

local function report_progress(fraction, text)
  if coroutine.isyieldable() then
    coroutine.yield(fraction, text)
  end
  if M.canceled then
    error("Canceled. Undo removes anything this run changed.", 0)
  end
end

-- Runs fn, rescaling the progress it yields into [lo, hi].
local function stage(lo, hi, fn)
  local co = coroutine.create(fn)
  while true do
    local ok, a, b = coroutine.resume(co)
    if not ok then
      error(a, 0)
    end
    if coroutine.status(co) == "dead" then
      return a, b
    end
    report_progress(lo + (hi - lo) * (a or 0), b)
  end
end

local function profile_file(path, label, opts)
  local reader, info, close = rio.open(path)
  if not reader then
    error(info, 0)
  end
  local ok, result = pcall(analysis.profile, reader, info, { label = label, meter_only = opts and opts.meter_only })
  close()
  if not ok then
    error(result, 0)
  end
  return result
end

local function measured(path, label, opts)
  local p = profile_file(path, label, opts)
  p.true_peak = rio.true_peak(path)
  p.integrated = p.stats.integrated
  p.lra = p.stats.lra
  return p
end

function M.folder_songs(folder)
  local out = {}
  local i = 0
  while #out < M.MAX_FOLDER_SONGS do
    local name = reaper.EnumerateFiles(folder, i)
    if not name then
      break
    end
    local ext = (name:match("%.([%w]+)$") or ""):lower()
    if M.AUDIO[ext] then
      out[#out + 1] = folder .. "/" .. name
    end
    i = i + 1
  end
  table.sort(out)
  return out
end

local function file_name(path)
  return path:match("([^/\\]+)$") or path
end

function M.target(s, cache)
  if s.source == "folder" then
    local songs = M.folder_songs(s.folder)
    if #songs == 0 then
      error("That folder has no audio files Stockpot can read.", 0)
    end
    local profiles = {}
    for i, path in ipairs(songs) do
      if not cache[path] then
        cache[path] = stage((i - 1) / #songs, i / #songs, function()
          return profile_file(path, file_name(path))
        end)
      end
      profiles[#profiles + 1] = cache[path]
    end
    local lossy = false
    for _, path in ipairs(songs) do
      lossy = lossy or plan.lossy(path)
    end
    return analysis.average(profiles), "your target songs", lossy
  end
  if s.reference == "" or not reaper.file_exists(s.reference) then
    error("Choose a reference track first.", 0)
  end
  if not cache[s.reference] then
    cache[s.reference] = profile_file(s.reference, "the reference")
  end
  return analysis.target_from(cache[s.reference]), "the reference", plan.lossy(s.reference)
end

local function remove(path)
  if path then
    os.remove(path)
  end
end

local function master(s, cache)
  local track = rio.master()
  local start, finish = rio.bounds()
  if finish - start < 1 then
    error("There's nothing to master: the project is empty.", 0)
  end
  local ceiling = s.ceiling10 / 10

  local target, word, lossy = stage(0, 0.25, function()
    return M.target(s, cache)
  end)

  report_progress(0.25, "Rendering your mix")
  rio.set_chain_enabled(track, false)
  M.old_chain_bypassed = true
  local before_path, err = rio.render("stockpot-before", start, finish)
  if not before_path then
    error(err, 0)
  end
  local before = stage(0.25, 0.45, function()
    return measured(before_path, "your mix")
  end)
  remove(before_path)

  local diff, side_db = analysis.difference(before, target)
  local fit = eqfit.fit(analysis.CENTERS, diff, { cap = s.eq_cap, fs = before.srate })
  local problems = eqfit.problems(analysis.CENTERS, fit.residual)

  reaper.PreventUIRefresh(1)
  M.old_chain_bypassed = false
  local parts, build_err = rio.build_chain(track)
  local ok_eq, eq_err = true, nil
  local ok_lim, lim_err = true, nil
  if parts then
    ok_eq, eq_err = rio.apply_eq(track, parts, fit.bands)
    if ok_eq and not rio.setup_level(track, parts) then
      ok_eq, eq_err = false, "Couldn't find ReaEQ's output gain for the A/B level match. " .. rio.REPORT
    end
    ok_lim, lim_err = rio.setup_limiter(track, parts, ceiling)
  end
  reaper.PreventUIRefresh(-1)
  if not parts then
    error(build_err, 0)
  end
  if not ok_eq then
    error(eq_err, 0)
  end
  if not ok_lim then
    error(lim_err, 0)
  end

  local target_lufs = plan.target_lufs(s.loudness, target.lufs)
  local peak = before.true_peak or before.stats.peak_db
  local max_drive = plan.max_drive(peak, ceiling, s.max_gr)
  local drive = plan.first_drive(before.section_lufs, target_lufs, max_drive)
  local sec_start = start + before.section.start
  local sec_end = sec_start + before.section.length
  local section_lufs = before.section_lufs

  for pass = 1, plan.DEFAULTS.passes do
    rio.set_drive(track, parts, drive)
    report_progress(0.45 + 0.1 * (pass - 1), "Setting the limiter (pass " .. pass .. ")")
    local path, render_err = rio.render("stockpot-pass", sec_start, sec_end)
    if not path then
      error(render_err, 0)
    end
    local p = stage(0.45 + 0.1 * (pass - 1), 0.45 + 0.1 * pass, function()
      return profile_file(path, "the loud part", { meter_only = true })
    end)
    remove(path)
    section_lufs = p.stats.integrated
    if pass == 1 and drive > 1 and section_lufs < before.section_lufs - 0.5 then
      error("ReaLimit got quieter when Stockpot lowered its threshold, so its threshold doesn't work the way Stockpot expects. " .. rio.REPORT, 0)
    end
    if plan.done(section_lufs, target_lufs) then
      break
    end
    local next_drive = plan.next_drive(drive, section_lufs, target_lufs, max_drive)
    if math.abs(next_drive - drive) < 0.05 then
      break
    end
    drive = next_drive
  end
  rio.set_drive(track, parts, drive)

  report_progress(0.75, "Rendering the master")
  local after_path, after_err = rio.render("stockpot-after", start, finish)
  if not after_path then
    error(after_err, 0)
  end
  local after = stage(0.75, 0.98, function()
    return measured(after_path, "the master", { meter_only = true })
  end)
  remove(after_path)

  local result = {
    before = before,
    after = after,
    bands = fit.bands,
    problems = problems,
    drive = drive,
    ceiling = ceiling,
    target_lufs = target_lufs,
    max_gr = s.max_gr,
    shortfall = plan.shortfall(section_lufs, target_lufs),
    reference_word = word,
    lossy = lossy,
    notes = plan.mix_checks(before.stats, { soloed = rio.soloed(), side_db = side_db }),
  }
  if target_lufs < before.section_lufs - plan.DEFAULTS.tolerance then
    table.insert(result.notes, 1, string.format("Your mix is already louder than %.1f LUFS, and Stockpot doesn't turn masters down. Lower the master fader if you want it quieter.", target_lufs))
  end
  return {
    report = report.build(result),
    match_db = math.max(0, after.stats.integrated - before.stats.integrated),
    target = target,
  }
end

-- Runs a whole pass. Call it from a coroutine: it yields (fraction, text)
-- as it goes and returns the outcome, or nil and a message.
function M.run(s, cache)
  M.canceled = false
  M.old_chain_bypassed = false
  local saved = rio.save_render_settings()
  local ok, result = pcall(master, s, cache)
  rio.restore_render_settings(saved)
  if M.old_chain_bypassed then
    rio.set_chain_enabled(rio.master(), true)
    M.old_chain_bypassed = false
  end
  reaper.Undo_OnStateChange2(0, ok and "Stockpot: master to reference" or "Stockpot: failed run")
  if not ok then
    return nil, tostring(result)
  end
  return result
end

return M
