local report = require("stockpot_report")

local function fake_gfx()
  local g = { w = 760, h = 1360, ext_retina = 0, mouse_x = 0, mouse_y = 0, mouse_cap = 0, mouse_wheel = 0, x = 0, y = 0, clear = 0, chars = {}, strings = {}, dock_state = 0, menu_choice = 0 }
  for _, name in ipairs({ "set", "line", "triangle", "update", "quit", "setimgdim", "blit", "rect", "circle", "setfont" }) do
    g[name] = function() end
  end
  g.drawstr = function(str)
    g.strings[#g.strings + 1] = str
  end
  g.init = function(title)
    g.title = title
    g.ext_retina = 2
  end
  g.measurestr = function(str)
    return #str * 7 * g.ext_retina, 14 * g.ext_retina
  end
  g.showmenu = function(str)
    g.last_menu = str
    return g.menu_choice
  end
  g.getchar = function()
    return table.remove(g.chars, 1) or 0
  end
  g.dock = function(v)
    if v and v >= 0 then
      g.dock_state = v
    end
    return g.dock_state, 10, 20, 440, 380
  end
  return g
end

local function fake_reaper()
  local r = { proj = {}, ext = {}, undo = {}, deferred = {}, commands = {} }
  r.GetOS = function()
    return "macOS-arm64"
  end
  r.defer = function(fn)
    r.deferred[#r.deferred + 1] = fn
  end
  r.atexit = function(fn)
    r.exit = fn
  end
  r.time_precise = os.clock
  r.GetProjExtState = function(_, sec, key)
    local v = r.proj[sec .. "/" .. key]
    return v and 1 or 0, v or ""
  end
  r.SetProjExtState = function(_, sec, key, v)
    r.proj[sec .. "/" .. key] = v
  end
  r.GetExtState = function(sec, key)
    return r.ext[sec .. "/" .. key] or ""
  end
  r.SetExtState = function(sec, key, v)
    r.ext[sec .. "/" .. key] = v
  end
  r.Main_OnCommand = function(id)
    r.commands[#r.commands + 1] = id
  end
  r.GetMasterTrack = function()
    return "master"
  end
  r.Undo_OnStateChange2 = function(_, d)
    r.undo[#r.undo + 1] = d
  end
  return r
end

local function load_panel()
  _G.reaper = fake_reaper()
  _G.gfx = fake_gfx()
  local runs = 0
  local chain = false
  package.loaded["stockpot_reaper_io"] = {
    parts = function()
      return chain and { tone1 = 1, tone2 = 2, limiter = 3, level = 4 } or nil
    end,
    master = function()
      return "master"
    end,
    set_ab = function(_, _, mode, db)
      reaper.last_ab = { mode, db }
    end,
    remove_chain = function()
      chain = false
    end,
  }
  package.loaded["stockpot_engine"] = {
    canceled = false,
    folder_songs = function()
      return {}
    end,
    run = function()
      runs = runs + 1
      coroutine.yield(0.5, "Rendering your mix")
      chain = true
      return {
        report = report.build({ before = { integrated = -18 }, after = { integrated = -10 }, bands = { { kind = "peak", freq = 300, gain = -2, q = 1 } } }),
        match_db = 8,
      }
    end,
  }
  for _, mod in ipairs({ "stockpot_settings", "stockpot_ui" }) do
    package.loaded[mod] = nil
  end
  local root = arg[0]:match("^(.*)/tests/run%.lua$") or "."
  dofile(root .. "/Mastering/Stockpot.lua")
  local ui = require("stockpot_ui")

  local p = {}
  function p.frame()
    local fn = table.remove(reaper.deferred, 1)
    if fn then
      fn()
    end
    return fn ~= nil
  end
  function p.click(id)
    p.frame()
    local rect = ui.rects[id]
    assert(rect, "no widget " .. id)
    local s = gfx.ext_retina
    gfx.mouse_x, gfx.mouse_y = (rect.x + rect.w / 2) * s, (rect.y + rect.h / 2 - ui.scroll) * s
    gfx.mouse_cap = 1
    p.frame()
    gfx.mouse_cap = 0
    p.frame()
  end
  function p.drawn(text)
    for _, s in ipairs(gfx.strings) do
      if s:find(text, 1, true) then
        return true
      end
    end
    return false
  end
  function p.runs()
    return runs
  end
  return p
end

test("the panel opens with its title and a Master button", function()
  local p = load_panel()
  p.frame()
  ok(gfx.title:find("^Stockpot"), gfx.title)
  ok(p.drawn("Master to reference"))
  ok(p.drawn("A reference track"))
  ok(not p.drawn("Original"), "no A/B before there's a chain")
end)

test("Master runs the engine, then shows the report and A/B", function()
  local p = load_panel()
  p.click("master")
  for _ = 1, 6 do
    p.frame()
  end
  eq(p.runs(), 1)
  gfx.strings = {}
  gfx.w = gfx.w + 2
  p.frame()
  ok(p.drawn("What Stockpot did"), "report section")
  ok(p.drawn("Cut 2.0 dB at 300 Hz"), "move explained")
  ok(p.drawn("Original"), "A/B shows")
  eq(reaper.proj["Stockpot/match_db"], "8")
end)

test("A toggles between the original and the level-matched master", function()
  local p = load_panel()
  p.click("master")
  for _ = 1, 6 do
    p.frame()
  end
  gfx.chars = { 97 }
  p.frame()
  eq(reaper.last_ab[1], "original")
  gfx.chars = { 97 }
  p.frame()
  eq(reaper.last_ab[1], "stockpot_matched")
  eq(reaper.last_ab[2], 8)
end)

test("closing ends the comparison at full level", function()
  local p = load_panel()
  p.click("master")
  for _ = 1, 6 do
    p.frame()
  end
  gfx.chars = { 97 }
  p.frame()
  gfx.chars = { 27 }
  p.frame()
  eq(reaper.last_ab[1], "stockpot")
  eq(reaper.last_ab[2], 0)
end)
