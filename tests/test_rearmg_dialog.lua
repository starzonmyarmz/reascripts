local fake = require("fake_reaper")

local function fake_gfx()
  local g = {
    w = 880,
    h = 760,
    ext_retina = 0,
    mouse_x = 0,
    mouse_y = 0,
    mouse_cap = 0,
    mouse_wheel = 0,
    x = 0,
    y = 0,
    clear = 0,
    calls = {},
    chars = {},
    menu_choice = 0,
    dock_state = 0,
  }
  local function count(name)
    g.calls[name] = (g.calls[name] or 0) + 1
  end
  for _, name in ipairs({ "set", "line", "triangle", "update", "quit", "setimgdim", "blit" }) do
    g[name] = function()
      count(name)
    end
  end
  g.max_right = 0
  local function extend(right)
    g.max_right = math.max(g.max_right, right)
  end
  g.rect = function(x, _, w)
    count("rect")
    extend(x + w)
  end
  g.circle = function(x, _, r)
    count("circle")
    extend(x + r)
  end
  g.drawstr = function(str)
    count("drawstr")
    extend(g.x + #str * 7 * g.ext_retina)
  end
  g.init = function(title)
    g.title = title
    g.ext_retina = 2
    count("init")
  end
  g.setfont = function()
    count("setfont")
  end
  g.measurestr = function(str)
    return #str * 7 * g.ext_retina, 14 * g.ext_retina
  end
  g.showmenu = function(str)
    count("showmenu")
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

local function run_dialog(opts)
  local r = fake.new(opts)
  local deferred = {}
  r.defer = function(fn)
    deferred[#deferred + 1] = fn
  end
  r.atexit = function() end
  r.GetOS = function()
    return "macOS-arm64"
  end
  r.GetUserInputs = function()
    return true, "4242"
  end
  _G.reaper = r
  _G.gfx = fake_gfx()
  for _, mod in ipairs({ "rearmg_core", "rearmg_settings", "rearmg_reaper_io", "rearmg_ui" }) do
    package.loaded[mod] = nil
  end
  local script = (arg[0]:match("^(.*)/tests/run%.lua$") or ".") .. "/MIDI Editor/ReaRMG.lua"
  dofile(script)
  local function step(n)
    for _ = 1, n or 1 do
      local fn = table.remove(deferred, 1)
      if not fn then
        return false
      end
      fn()
    end
    return true
  end
  return step, gfx
end

local function click(g, x, y, step)
  g.mouse_x, g.mouse_y = x * 2, y * 2
  g.mouse_cap = 1
  step()
  g.mouse_cap = 0
  step()
end

test("dialog draws, previews, re-rolls and applies against a fake gfx", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  ok(step(3), "the dialog keeps running")
  ok(g.calls.drawstr > 0 and g.calls.circle > 0, "it draws")
  local take = fake.state.items[1] and fake.state.items[1].take
  ok(take and #take.notes > 0, "it previews into a new item")
  local before = {}
  for i, n in ipairs(take.notes) do
    before[i] = n.sp
  end

  g.chars = { 114 }
  step(2)
  local changed = #take.notes ~= #before
  for i, n in ipairs(take.notes) do
    changed = changed or n.sp ~= before[i]
  end
  ok(changed, "R re-rolls the preview")

  click(g, 60, 150, step)
  g.mouse_x, g.mouse_y, g.mouse_cap = 120, 300, 1
  step()
  g.mouse_y = 200
  step()
  g.mouse_cap = 0
  step()

  g.chars = { 27 }
  step()
  eq(#fake.state.undo, 1)
  eq(fake.state.undo[1].desc, "ReaRMG: generate notes")
  ok(#fake.state.items[1].take.notes > 0, "the notes stay")
  ok(not step(), "the panel closes on Esc")
end)

test("Space plays and stops the transport", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  local commands = {}
  reaper.Main_OnCommand = function(id)
    commands[#commands + 1] = id
  end
  step(2)
  g.chars = { 32 }
  step()
  eq(commands[1], 40044)
  eq(#fake.state.undo, 0, "the preview stays open")
end)

test("the docked panel's close button keeps the notes as one undo step", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  g.dock_state = 1
  step(2)
  click(g, g.w / 2 - 22 - 26 + 6 + 13, 18 + 14, step)
  eq(#fake.state.undo, 1)
  eq(#fake.state.items, 1)
  ok(#fake.state.items[1].take.notes > 0)
end)

test("closing the window keeps the notes too", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step(2)
  g.chars = { -1 }
  step()
  eq(#fake.state.undo, 1)
  eq(#fake.state.items, 1)
end)

test("after a commit, the next preview rewrites the new item instead of stacking another on it", function()
  local step = run_dialog({ ts = { 0, 8 }, track = "track" })
  step(16)
  eq(#fake.state.items, 1, "one preview item")
  fake.add_item(32, 4, {}, { selected = false })
  fake.state.items[2].selected = true
  step(16)
  fake.state.items[2].selected = false
  step(16)
  local on_ts = 0
  for _, item in ipairs(fake.state.items) do
    if item.pos < 4 then
      on_ts = on_ts + 1
    end
  end
  eq(on_ts, 1, "still one item over the time selection")
end)

test("selecting another item keeps what was made on the first", function()
  local step = run_dialog({})
  local item_a, take_a = fake.add_item(0, 8, {})
  local item_b = fake.add_item(16, 8, {}, { selected = false })
  step(16)
  local notes_a = #take_a.notes
  ok(notes_a > 0, "previewed into the first item")
  item_a.selected, item_b.selected = false, true
  step(16)
  eq(#fake.state.undo, 1, "the first item was committed")
  eq(#take_a.notes, notes_a, "and kept its notes")
  ok(#item_b.take.notes > 0, "the second item is now previewed")
end)

test("every setting is a knob in a 3x2 grid at any width, and the seed sits above Re-roll", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  local ui = require("rearmg_ui")
  local ids = { "length", "rests", "gate", "leap", "pull", "velocity" }
  for _, logical_w in ipairs({ 900, 460, 260 }) do
    g.w = logical_w * 2
    step(2)
    for i, id in ipairs(ids) do
      local r, first = ui.rects[id], ui.rects[ids[(i - 1) // 3 * 3 + 1]]
      ok(r, id .. " knob drawn")
      eq(r.y, first.y, id .. " shares a row with its group at width " .. logical_w)
    end
    ok(ui.rects.leap.y > ui.rects.length.y and ui.rects.velocity.y == ui.rects.leap.y, "two rows")
    ok(ui.rects.seed.y < ui.rects.reroll.y)
  end
end)

test("an idle panel doesn't redraw until something changes", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step(3)
  local ui = require("rearmg_ui")
  local rests, gate = ui.rects.rests, ui.rects.gate
  g.mouse_x, g.mouse_y = (rests.x + 10) * 2, (rests.y + 10) * 2
  step()
  local before = g.calls.drawstr
  step(10)
  eq(g.calls.drawstr, before, "no drawing while idle")
  g.mouse_x = g.mouse_x + 10
  step()
  eq(g.calls.drawstr, before, "moving within the same knob doesn't redraw")
  g.mouse_x, g.mouse_y = (gate.x + 10) * 2, (gate.y + 10) * 2
  step()
  ok(g.calls.drawstr > before, "moving onto another knob redraws")
  before = g.calls.drawstr
  g.chars = { 114 }
  step(2)
  ok(g.calls.drawstr > before, "re-rolling redraws")
end)

test("a full redraw stays cheap", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step(3)
  local circles = g.calls.circle
  g.chars = { 114 }
  step()
  local per_redraw = g.calls.circle - circles
  ok(per_redraw > 0, "it redrew")
  ok(per_redraw < 1200, "circles per redraw: " .. per_redraw)
end)

local function script_version()
  local script = (arg[0]:match("^(.*)/tests/run%.lua$") or ".") .. "/MIDI Editor/ReaRMG.lua"
  local file = assert(io.open(script))
  local version = file:read("a"):match("%-%- @version (%S+)")
  file:close()
  ok(version, "the header has a version")
  return version
end

local function drawn_strings(g)
  local seen = {}
  local drawstr = g.drawstr
  g.drawstr = function(str)
    seen[str] = true
    drawstr(str)
  end
  return seen
end

test("docked, the version from the script header shows next to the title", function()
  local step, g = run_dialog({})
  g.dock_state = 1
  local seen = drawn_strings(g)
  step()
  ok(seen.ReaRMG, "the title is drawn")
  ok(seen["v" .. script_version()], "the version is drawn")
end)

test("floating, the window's own title bar carries the name and version instead of the panel", function()
  local step, g = run_dialog({})
  local seen = drawn_strings(g)
  step()
  eq(g.title, "ReaRMG v" .. script_version())
  ok(not seen.ReaRMG, "no title in the panel")
  eq(require("rearmg_ui").rects.close, nil, "no close button")
end)

test("shift-drag turns a knob five times more finely", function()
  local function turn(cap)
    local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
    step()
    local ui = require("rearmg_ui")
    local r = ui.rects.rests
    g.mouse_x, g.mouse_y = (r.x + r.w / 2) * 2, (r.y + 20) * 2
    g.mouse_cap = 1 | cap
    step()
    g.mouse_y = g.mouse_y - 40 * 2
    step()
    g.mouse_cap = 0
    step()
    g.chars = { 27 }
    step()
    return require("rearmg_settings").load_last().rest - 15
  end
  local coarse, fine = turn(0), turn(8)
  eq(coarse, 24, "40px moves Rests about a quarter of its range")
  eq(fine, 5, "with Shift, a fifth of that")
end)

test("Gate's Legato and Mixed stops take a wide slice of the drag", function()
  local function drag_gate(px)
    local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
    step()
    local r = require("rearmg_ui").rects.gate
    g.mouse_x, g.mouse_y = (r.x + r.w / 2) * 2, (r.y + 20) * 2
    g.mouse_cap = 1
    step()
    g.mouse_y = g.mouse_y - px * 2
    step()
    g.mouse_cap = 0
    step()
    g.chars = { 27 }
    step()
    local s = require("rearmg_settings").load_last()
    return s.gate_mixed and "mixed" or s.gate
  end
  eq(drag_gate(12), 99, "short of the stop it's still a percent")
  eq(drag_gate(16), 100, "a bit further lands on Legato")
  eq(drag_gate(26), 100, "and Legato holds for a while")
  eq(drag_gate(30), "mixed", "then Mixed")
end)

test("Gate marks its Legato and Mixed stops with dots, like Length's steps", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  local circles = {}
  local circle = g.circle
  g.circle = function(x, y, r, ...)
    circles[#circles + 1] = { x = x, y = y, r = r }
    circle(x, y, r, ...)
  end
  step()
  local ui = require("rearmg_ui")
  local function dots_in(id)
    local rect, n = ui.rects[id], 0
    for _, c in ipairs(circles) do
      if c.r == 4 and c.x >= rect.x * 2 and c.x <= (rect.x + rect.w) * 2 and c.y >= rect.y * 2 and c.y <= (rect.y + rect.h) * 2 then
        n = n + 1
      end
    end
    return n
  end
  eq(dots_in("length"), 4)
  eq(dots_in("gate"), 2)
  eq(dots_in("rests"), 0)
end)

test("the presets menu separates Surprise me and Save, and separators don't shift the choice", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step()
  local ui = require("rearmg_ui")
  local presets = ui.rects.presets
  g.menu_choice = 6
  click(g, presets.x + 5, presets.y + 5, step)
  eq(g.last_menu, "Melody|Bassline|Arp|Sparse pad||Surprise me||Save current settings...")
  local settings = require("rearmg_settings")
  eq(settings.preset_names()[1], "4242", "item 6 is Save, not shifted by the two separators")
end)

test("nothing is drawn past the right edge at any width", function()
  for _, mode in ipairs({ "generate", "repitch" }) do
    local opts = mode == "generate" and { ts = { 0, 8 }, track = "track" } or { section = 32060 }
    local step, g = run_dialog(opts)
    if mode == "repitch" then
      local _, take = fake.add_item(0, 8, { { s = 0, e = 1, p = 60, sel = true } })
      fake.open_editor(take)
      step(16)
    end
    step()
    for logical_w = 700, 240, -20 do
      g.w = logical_w * 2
      step()
      g.max_right = 0
      step()
      ok(g.max_right <= g.w, string.format("%s: drew to %d at width %d", mode, g.max_right / 2, logical_w))
    end
  end
end)

test("right-clicking the panel docks and undocks it", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step()
  g.menu_choice = 1
  g.mouse_x, g.mouse_y, g.mouse_cap = 400, 600, 2
  step()
  g.mouse_cap = 0
  step()
  eq(g.dock_state & 1, 1, "docked")
  g.mouse_cap = 2
  step()
  g.mouse_cap = 0
  step()
  eq(g.dock_state, 0, "undocked")
end)

test("resource usage shows under the hint once turned on from the right-click menu", function()
  local clock = 2000
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  reaper.time_precise = function()
    clock = clock + 0.01
    return clock
  end
  local texts = {}
  local drawstr = g.drawstr
  g.drawstr = function(str)
    texts[#texts + 1] = str
    drawstr(str)
  end
  local function shown(pattern)
    for _, t in ipairs(texts) do
      if t:match(pattern) then
        return t
      end
    end
  end
  step(3)
  ok(not shown("CPU") and not shown("Measuring"), "off by default")
  g.menu_choice = 7
  g.mouse_x, g.mouse_y, g.mouse_cap = 400, 600, 2
  step()
  g.mouse_cap = 0
  step()
  texts = {}
  for _ = 1, 60 do
    step()
  end
  local line = shown("CPU")
  ok(line, "usage line drawn")
  ok(line:match("^ReaRMG is using [%d.]+%% of a CPU core and %d+ KB of memory%.$"), line)
  eq(require("rearmg_settings").load_show_resources(), true, "remembered")
end)

test("the right-click menu picks an accent color and remembers it", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  step()
  local ui = require("rearmg_ui")
  eq(ui.accent, "amber", "amber by default")
  g.menu_choice = 3
  g.mouse_x, g.mouse_y, g.mouse_cap = 400, 600, 2
  step()
  g.mouse_cap = 0
  step()
  eq(g.last_menu, "Dock panel||!Accent: Amber|Accent: Teal|Accent: Coral|Accent: Violet|Accent: Lime||Show resource usage")
  eq(ui.accent, "teal")
  eq(ui.C.accent, 0x2EC4B6FF)
  local settings = require("rearmg_settings")
  eq(settings.load_accent(), "teal")
end)

test("dialog shows an error instead of crashing when there's nothing to work on", function()
  local step, g = run_dialog({})
  ok(step(3))
  g.mouse_x, g.mouse_y = 600, 30
  click(g, 300, 15, step)
  g.chars = { -1 }
  step()
end)

test("Dynamics reads as the velocity range it produces", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  local seen = drawn_strings(g)
  step(2)
  ok(seen.Dynamics, "Velocity is labeled Dynamics")
  ok(seen["68–105"], "30% shows the range it produces")
end)

test("Gate reads a percent, then Legato, then Mixed one step further", function()
  local step, g = run_dialog({ ts = { 0, 8 }, track = "track" })
  local seen = drawn_strings(g)
  step(2)
  ok(seen["90%"], "Gate below full shows a percent")
  local r = require("rearmg_ui").rects.gate
  g.mouse_x, g.mouse_y = (r.x + r.w / 2) * 2, (r.y + 20) * 2
  for _ = 1, 10 do
    g.mouse_wheel = 120
    step()
  end
  g.mouse_wheel = 0
  step()
  ok(seen.Legato, "100% gate shows Legato")
  g.mouse_wheel = 120
  step()
  g.mouse_wheel = 0
  step()
  g.chars = { -1 }
  step()
  ok(fake.state.ext["ReaRMG/last"]:match("gate_mixed=true"), "past Legato the knob turns on Mixed")
end)
