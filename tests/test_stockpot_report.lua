local report = require("stockpot_report")
local settings = require("stockpot_settings")

local before = { integrated = -18.2, section_lufs = -16, true_peak = -3.1, lra = 7.4 }
local after = { integrated = -10.3, section_lufs = -9, true_peak = -1.0, lra = 5.2 }

test("numbers show before and after with units", function()
  local rows = report.numbers(before, after)
  eq(rows[1].label, "Loudness")
  eq(rows[1].before, "-18.2 LUFS")
  eq(rows[1].after, "-10.3 LUFS")
  eq(rows[5].before, "15.1 dB")
end)

test("numbers show a dash before there's an after", function()
  eq(report.numbers(before, nil)[1].after, "–")
end)

test("the report explains moves, misses and checks", function()
  local r = report.build({
    before = before,
    after = after,
    bands = { { kind = "peak", freq = 300, gain = -2.5, q = 1 } },
    drive = 6.2,
    ceiling = -1,
    target_lufs = -8,
    shortfall = 1,
    max_gr = 3,
    problems = { { freq = 2000, db = 5 } },
    notes = { "A note." },
    lossy = true,
  })
  local titles = {}
  for _, s in ipairs(r.sections) do
    titles[#titles + 1] = s.title
  end
  eq(table.concat(titles, "|"), "What Stockpot did|What it left for the mix|Checks|Reminders")
  eq(r.sections[1].lines[1], "Cut 2.5 dB at 300 Hz: muddier than the reference here.")
  ok(r.sections[1].lines[2]:find("6.2 dB of drive"))
  ok(r.sections[2].lines[1]:find("1.0 dB short of %-8.0 LUFS"))
  ok(r.sections[2].lines[2]:find("Around 2 kHz"))
  ok(r.sections[3].lines[1]:find("lossy"))
end)

test("no EQ says why", function()
  local r = report.build({ bands = {} })
  eq(r.sections[1].lines[1], "No EQ: the mix's tone is already close to the reference.")
end)

test("settings survive a round trip, odd characters included", function()
  local s = settings.sanitize({ reference = "/a;b=c%d/song.wav", loudness = "-14", eq_cap = 3, max_gr = 2, ceiling10 = -5 })
  local back = settings.sanitize(settings.decode(settings.encode(s)))
  eq(back.reference, "/a;b=c%d/song.wav")
  eq(back.loudness, "-14")
  eq(back.eq_cap, 3)
  eq(back.ceiling10, -5)
end)

test("sanitize falls back to defaults on junk", function()
  local s = settings.sanitize({ loudness = "loud", eq_cap = "x", ceiling10 = 99, source = "?" })
  eq(s.loudness, "reference")
  eq(s.eq_cap, settings.DEFAULTS.eq_cap)
  eq(s.ceiling10, -1)
  eq(s.source, "file")
end)
