-- @noindex

local eqfit = require("stockpot_eqfit")
local plan = require("stockpot_plan")

local M = {}

local function fmt(v, unit)
  if v == nil or v ~= v then
    return "–"
  end
  if v == -math.huge then
    return "-inf"
  end
  return string.format("%.1f", v) .. (unit and " " .. unit or "")
end

function M.numbers(before, after)
  local function row(label, key, unit)
    return { label = label, before = fmt(before and before[key], unit), after = fmt(after and after[key], unit) }
  end
  local function plr(x)
    return x and x.true_peak and x.integrated and plan.plr(x.true_peak, x.integrated) or nil
  end
  return {
    row("Loudness", "integrated", "LUFS"),
    row("Loudest 30 s", "section_lufs", "LUFS"),
    row("True peak", "true_peak", "dBTP"),
    row("Range", "lra", "LU"),
    { label = "Peak to loudness", before = fmt(plr(before), "dB"), after = fmt(plr(after), "dB") },
  }
end

function M.build(r)
  local word = r.reference_word or "the reference"
  local out = { numbers = M.numbers(r.before, r.after), sections = {} }
  local function section(title, lines)
    if lines and #lines > 0 then
      out.sections[#out.sections + 1] = { title = title, lines = lines }
    end
  end

  local moves = {}
  for _, b in ipairs(r.bands or {}) do
    moves[#moves + 1] = eqfit.explain(b, word)
  end
  if #moves == 0 and r.bands then
    moves[1] = "No EQ: the mix's tone is already close to " .. word .. "."
  end
  if r.drive then
    moves[#moves + 1] = string.format("ReaLimit: %.1f dB of drive into a %.1f dBTP true-peak ceiling, to reach %.1f LUFS on the loudest 30 seconds.", r.drive, r.ceiling, r.target_lufs)
  end
  section("What Stockpot did", moves)

  local missed = {}
  if r.shortfall then
    missed[#missed + 1] = string.format("Loudness stopped %.1f dB short of %.1f LUFS. Getting there would take more than %.0f dB of limiting, which starts to squash the mix. Try a lower target, or make the mix denser before the master.", r.shortfall, r.target_lufs, r.max_gr)
  end
  for _, p in ipairs(r.problems or {}) do
    missed[#missed + 1] = eqfit.explain_problem(p, word)
  end
  section("What it left for the mix", missed)

  local notes = {}
  if r.lossy then
    notes[#notes + 1] = "The reference is a lossy file (MP3, AAC or similar). Codecs cut the top end, so the high-frequency match may be off. Use a WAV or FLAC if you can."
  end
  for _, n in ipairs(r.notes or {}) do
    notes[#notes + 1] = n
  end
  section("Checks", notes)
  section("Reminders", plan.REMINDERS)
  return out
end

return M
