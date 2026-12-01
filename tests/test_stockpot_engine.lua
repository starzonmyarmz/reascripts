local FS = 8000

local function fake_rio(opts)
  local f = { drive = 0, renders = {}, chain = false, restored = false, REPORT = "Please report it." }
  local songs = {}

  local function noise(seconds, gain_db, seed)
    local n = math.floor(seconds * FS)
    local samples = {}
    local a = 10 ^ (gain_db / 20)
    for i = 1, n do
      seed = (seed * 1103515245 + 12345) % 2147483648
      samples[i] = (seed / 2147483648 - 0.5) * 0.2 * a
    end
    return samples
  end

  function f.add_song(path, seconds, gain_db, seed)
    songs[path] = noise(seconds, gain_db, seed)
  end

  function f.master()
    return "master"
  end
  function f.bounds()
    return 0, opts.length or 40, false
  end
  function f.save_render_settings()
    return "saved"
  end
  function f.restore_render_settings(s)
    f.restored = s == "saved"
  end
  function f.set_chain_enabled(_, on)
    f.old_enabled = on
  end
  function f.render(name, s, e)
    if opts.fail_render == name then
      return nil, "Render failed."
    end
    local gain = f.chain and math.min(f.drive, opts.limit or 99) * 0.9 or 0
    local path = name .. "#" .. #f.renders
    songs[path] = noise(e - s, (opts.mix_db or 0) + gain, 7)
    f.renders[#f.renders + 1] = { name = name, s = s, e = e }
    return path
  end
  function f.open(path)
    local samples = songs[path]
    local function reader(start, frames, buf)
      local first = math.floor(start * FS + 0.5)
      local got = math.max(0, math.min(frames, #samples - first))
      for i = 0, got - 1 do
        local v = samples[first + i + 1]
        buf[2 * i + 1], buf[2 * i + 2] = v, v
      end
      return got
    end
    return reader, { srate = FS, length = #samples / FS }, function() end
  end
  function f.true_peak()
    return -6
  end
  function f.build_chain()
    f.chain = true
    return { tone1 = 1, tone2 = 2, limiter = 3, level = 4, container = 0 }
  end
  function f.apply_eq(_, _, bands)
    f.bands = bands
    return true
  end
  function f.setup_level()
    return true
  end
  function f.setup_limiter()
    return true
  end
  function f.set_drive(_, _, d)
    f.drive = d
    return true
  end
  function f.soloed()
    return false
  end
  return f
end

local function load_engine(f)
  _G.reaper = {
    file_exists = function()
      return true
    end,
    Undo_OnStateChange2 = function(_, desc)
      f.undo = desc
    end,
    PreventUIRefresh = function() end,
  }
  package.loaded["stockpot_reaper_io"] = f
  package.loaded["stockpot_engine"] = nil
  return require("stockpot_engine")
end

local function run(engine, s)
  local co = coroutine.create(engine.run)
  local last = -1
  local resumed, a, b = coroutine.resume(co, s, {})
  while resumed and coroutine.status(co) ~= "dead" do
    ok(a >= last - 1e-9, "progress never goes backwards: " .. last .. " then " .. a)
    last = a
    resumed, a, b = coroutine.resume(co)
  end
  if not resumed then
    error(a)
  end
  return a, b
end

local settings = require("stockpot_settings")

test("a run reaches the reference's loudness and leaves an undo point", function()
  local f = fake_rio({ mix_db = -10 })
  f.add_song("ref.wav", 40, 0, 3)
  local engine = load_engine(f)
  local s = settings.sanitize({ reference = "ref.wav", max_gr = 8 })
  local result, err = run(engine, s)
  ok(result, err)
  eq(f.undo, "Stockpot: master to reference")
  ok(f.restored, "render settings restored")
  local before = result.report.numbers[2].before
  local after = result.report.numbers[2].after
  ok(before ~= after, "loudness changed")
  ok(result.match_db > 5, "A/B match covers the loudness gain: " .. result.match_db)
  for _, sec in ipairs(result.report.sections) do
    if sec.title == "What it left for the mix" then
      for _, line in ipairs(sec.lines) do
        ok(not line:find("short of"), "no shortfall expected: " .. line)
      end
    end
  end
end)

test("a target past the gain reduction cap is reported, not forced", function()
  local f = fake_rio({ mix_db = -20 })
  f.add_song("ref.wav", 40, 0, 3)
  local engine = load_engine(f)
  local result = run(engine, settings.sanitize({ reference = "ref.wav", max_gr = 1 }))
  ok(f.drive <= 6 - 1 + 1 + 1e-9, "drive capped at headroom plus cap: " .. f.drive)
  local found
  for _, sec in ipairs(result.report.sections) do
    for _, line in ipairs(sec.lines) do
      found = found or line:find("short of")
    end
  end
  ok(found, "the shortfall is in the report")
end)

test("the limiter loop renders only the loud section", function()
  local f = fake_rio({ mix_db = -10, length = 60 })
  f.add_song("ref.wav", 40, 0, 3)
  local engine = load_engine(f)
  run(engine, settings.sanitize({ reference = "ref.wav" }))
  local passes = 0
  for _, r in ipairs(f.renders) do
    if r.name == "stockpot-pass" then
      passes = passes + 1
      near(r.e - r.s, 30, 0.2)
    end
  end
  ok(passes >= 1 and passes <= 3, "1 to 3 passes, got " .. passes)
end)

test("a failed render turns the old chain back on and restores settings", function()
  local f = fake_rio({ fail_render = "stockpot-before" })
  f.add_song("ref.wav", 40, 0, 3)
  local engine = load_engine(f)
  local result, err = run(engine, settings.sanitize({ reference = "ref.wav" }))
  eq(result, nil)
  eq(err, "Render failed.")
  eq(f.old_enabled, true)
  ok(f.restored)
end)

test("a missing reference fails cleanly", function()
  local f = fake_rio({})
  local engine = load_engine(f)
  reaper.file_exists = function()
    return false
  end
  local result, err = run(engine, settings.sanitize({ reference = "gone.wav" }))
  eq(result, nil)
  eq(err, "Choose a reference track first.")
  eq(f.undo, "Stockpot: failed run")
  ok(f.restored)
end)
