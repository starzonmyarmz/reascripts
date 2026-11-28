-- @description ReaRMG: random MIDI generator
-- @author Daniel Marino
-- @version 0.2.0
-- @changelog
--   - The panel no longer has Motif and Mutate knobs, so every phrase is generated fresh rather than repeated.
--   - The Quantize knob is gone: notes always land on the MIDI editor's grid and swing. For a looser feel, run REAPER's Humanize notes on the result. Existing seeds give different notes than before.
--   - The floating panel drops its own title and close button, since the window's title bar already has them. The version now shows in the window title. Docked, the panel keeps both.
--   - The Velocity knob is now Dynamics, and it shows the velocity range you'll get, from Even to 1–127, so loud and soft notes are clearly different at the top. Lower settings narrow the range toward each note's usual level.
--   - A selected MIDI item now gets the notes even when the time selection is somewhere else. Before, a newly drawn item was skipped in favor of the time selection.
--   - Generating over a time selection on a track again, from the panel or Re-roll, now rewrites the MIDI item already there instead of stacking a new item on top of it, which showed up as overlapping and grayed-out notes.
--   - Space plays and stops the project while the panel has focus, so you can audition re-rolls without clicking back into REAPER.
--   - Gate reads Legato when notes fill their whole step. Turn it one step further to Mixed, and each note gets a short, normal or held length for more phrased lines. Both stops take a wider slice of the knob's travel, so they're easy to land on.
--
-- @link https://github.com/starzonmyarmz/rearmg
-- @about
--   # ReaRMG
--
--   Reaper Random MIDI Generator. Writes random notes in a key over a time
--   selection, or re-pitches selected notes into a key while keeping their
--   rhythm. Results come from a seed, so a take can be reproduced. The
--   preview updates live, and closing the panel keeps the notes as a single
--   undo step.
--
--   - ReaRMG: the panel, with live preview.
--   - ReaRMG - Re-roll: runs with the last settings and a new seed.
--   - ReaRMG - Repeat last: runs with the last settings and seed.
--
--   Select notes, run it, press R until you like what you hear.
--   Needs nothing but REAPER.
-- @provides
--   [main=main,midi_editor] .
--   [main=main,midi_editor] ReaRMG - Repeat last.lua
--   [main=main,midi_editor] ReaRMG - Re-roll.lua
--   lib/core.lua
--   lib/reaper_io.lua
--   lib/settings.lua
--   lib/ui.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local core = require("core")
local settings = require("settings")
local rio = require("reaper_io")
local ui = require("ui")

local C = ui.C

local function read_version()
  local file = io.open(dir .. "ReaRMG.lua", "r")
  if not file then
    return nil
  end
  for line in file:lines() do
    local v = line:match("^%-%- @version%s+(%S+)")
    if v then
      file:close()
      return "v" .. v
    end
    if not line:match("^%-%-") then
      break
    end
  end
  file:close()
end

local VERSION = read_version()

local PAD = 22
local ROW_H = 28
local ROW_GAP = 10
local SECTION_GAP = 22
local REROLL_H = 44
local WIN_W, WIN_H = 362, 608
local CONTEXT_CHECK_FRAMES = 15
local USAGE_WINDOW_SECONDS = 1
local KEY_ESC, KEY_R, KEY_R_UPPER, KEY_SPACE = 27, 114, 82, 32
local CMD_PLAY_STOP = 40044
local GATE_MIXED = 101
local GATE_STOP_WIDTH = 10
local CLOSE_SIZE = 26
local KNOB_COLUMNS = 3
local KNOB_MIN_R, KNOB_MAX_R = 12, 24
local SMALL_LINE_H = 16
local UNDO_KEYS = ui.IS_MAC and "Cmd+Z" or "Ctrl+Z"

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
rio.apply_editor_key(s)

local resolved, snap, err
local key_picked = false
local pooled_ok = false
local last_key
local settings_key = ""
local context_sig
local frame_count = 0
local finished = false
local selected_preset
local close_requested = false
local last_redraw_sig
local show_resources = settings.load_show_resources()
local usage = { busy = 0, window_start = reaper.time_precise() }
local knob_state = {}

local dock, win_x, win_y = settings.load_window()
ui.set_accent(settings.load_accent())

local function restore_preview()
  if resolved and snap then
    rio.restore(snap)
  end
end

local function teardown()
  restore_preview()
  if resolved then
    rio.discard_created(resolved)
  end
  resolved, snap = nil, nil
end

local function build()
  teardown()
  last_key = nil
  if not key_picked then
    rio.apply_editor_key(s)
  end
  local r, e = rio.resolve()
  err = e
  if r and r.pooled and not pooled_ok then
    if rio.confirm_pooled(r) then
      pooled_ok = true
    else
      r, err = nil, "The item is pooled. Pick another item, or confirm to edit the whole pool."
    end
  end
  if r then
    resolved = r
    reaper.PreventUIRefresh(1)
    for _, t in ipairs(resolved.targets) do
      rio.ensure_item(t)
    end
    reaper.PreventUIRefresh(-1)
    snap = rio.snapshot(resolved)
  end
  context_sig = rio.context_signature()
end

local function preview()
  if not resolved then
    return
  end
  restore_preview()
  rio.write_all(s, resolved)
  context_sig = rio.context_signature()
end

local function targets_valid()
  for _, t in ipairs(resolved.targets) do
    if t.take and not reaper.ValidatePtr2(0, t.take, "MediaItem_Take*") then
      return false
    end
  end
  return true
end

local function save_window()
  local d, x, y = gfx.dock(-1, 0, 0, 0, 0)
  if d then
    settings.save_window(d, x or 0, y or 0)
  end
end

local function commit()
  if not resolved then
    return
  end
  restore_preview()
  rio.discard_created(resolved)
  rio.apply(s, resolved)
  settings.save_last(s)
  resolved, snap = nil, nil
end

local function finish()
  if finished then
    return
  end
  finished = true
  save_window()
  commit()
  gfx.quit()
end

reaper.atexit(finish)

local function new_seed()
  s.seed = core.new_seed(rio.entropy())
end

local function apply_preset(values)
  s = settings.sanitize(settings.merge(s, values))
end

local function surprise()
  s = settings.sanitize(core.surprise(core.rng(core.new_seed(rio.entropy())), s))
  key_picked = true
  selected_preset = nil
end

local function ask(title, label, default)
  local ok, value = reaper.GetUserInputs(title, 1, label .. ",extrawidth=120", default or "")
  if ok then
    return value
  end
end

local function presets_menu(x, y)
  local items = {}
  for _, p in ipairs(settings.PRESETS) do
    items[#items + 1] = { label = p.name, checked = selected_preset == p.name, preset = p.values, name = p.name }
  end
  local user = settings.preset_names()
  local is_user = false
  if #user > 0 then
    items[#items + 1] = { separator = true }
    for _, name in ipairs(user) do
      is_user = is_user or name == selected_preset
      items[#items + 1] = { label = name, checked = selected_preset == name, user = name }
    end
  end
  items[#items + 1] = { separator = true }
  items[#items + 1] = { label = "Surprise me", action = "surprise" }
  items[#items + 1] = { separator = true }
  items[#items + 1] = { label = "Save current settings...", action = "save" }
  if is_user then
    items[#items + 1] = { label = "Delete \"" .. selected_preset .. "\"", action = "delete" }
  end

  local choice = ui.menu(items, x, y)
  if not choice then
    return
  end
  if choice.preset then
    apply_preset(choice.preset)
    selected_preset = choice.name
  elseif choice.user then
    local values = settings.load_preset(choice.user)
    if values then
      apply_preset(values)
      selected_preset = choice.user
    end
  elseif choice.action == "save" then
    local name = ask("Save preset", "Name", selected_preset)
    name = name and name:match("^%s*(.-)%s*$")
    if name and name ~= "" then
      settings.save_preset(name, s)
      selected_preset = name
    end
  elseif choice.action == "delete" then
    settings.delete_preset(selected_preset)
    selected_preset = nil
  elseif choice.action == "surprise" then
    surprise()
  end
end

local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function draw_title_bar(w)
  local y = 18
  local title_w, title_h = ui.measure("ReaRMG", "title")
  local title_y = y + (ROW_H - title_h) / 2
  ui.text("ReaRMG", PAD, title_y, "title", C.accent)
  if VERSION then
    local _, version_h = ui.measure(VERSION, "small")
    ui.text(VERSION, PAD + title_w + 8, title_y + title_h - version_h - 1, "small", C.text)
  end
  local close_x = w - PAD - CLOSE_SIZE + 6
  if ui.close_button("close", close_x, y + (ROW_H - CLOSE_SIZE) / 2, CLOSE_SIZE, "Close and keep the notes. " .. UNDO_KEYS .. " undoes them in one step.") then
    close_requested = true
  end
  return y + ROW_H + ROW_GAP
end

local function draw_header(w)
  local y = gfx.dock(-1) & 1 == 1 and draw_title_bar(w) or PAD

  local messages = {}
  if err then
    messages[1] = { err, C.error }
  elseif resolved then
    for _, m in ipairs(resolved.warnings) do
      messages[#messages + 1] = { m, C.warn }
    end
  end
  for _, m in ipairs(messages) do
    y = y + ui.text_wrapped(m[1], PAD, y, w - 2 * PAD, "small", m[2], SMALL_LINE_H)
  end
  return y + SECTION_GAP - ROW_GAP - 4
end

local ROOT_W, OCTAVE_W, TO_W, GAP, LABEL_GAP, FIELD_MAX_W = 56, 52, 20, 6, 10, 320

local function field_label(text, x, y)
  local _, th = ui.measure(text, "label")
  ui.text(text, x, y + (ROW_H - th) / 2, "label", C.dim)
end

local function field_column(w)
  local label_w = 0
  for _, label in ipairs({ "Preset", "Key", "Range", "Seed" }) do
    label_w = math.max(label_w, ui.measure(label, "label"))
  end
  local field_x = PAD + label_w + LABEL_GAP + 4
  return field_x, math.min(FIELD_MAX_W, w - PAD - field_x)
end

local function draw_fields(y, w)
  local field_x, field_w = field_column(w)
  local scale_w = math.max(0, field_w - ROOT_W - GAP)
  local octave_w = math.max(OCTAVE_W, (field_w - TO_W) / 2)

  field_label("Preset", PAD, y)
  if ui.dropdown("presets", field_x, y, field_w, ROW_H, selected_preset or "Choose a starting point", "Presets, saving your own, and random settings.") then
    presets_menu(field_x, y + ROW_H)
  end
  y = y + ROW_H + ROW_GAP

  field_label("Key", PAD, y)
  local x = field_x
  local key_hint = (not key_picked and rio.editor_key()) and "Key: following the MIDI editor's key snap. Pick one to override it."
    or "Key: root note and scale."
  if ui.dropdown("root", x, y, ROOT_W, ROW_H, core.NOTE_NAMES[s.root + 1], key_hint) then
    local items = {}
    for i, name in ipairs(core.NOTE_NAMES) do
      items[i] = { label = name, checked = s.root == i - 1, value = i - 1 }
    end
    local choice = ui.menu(items, x, y + ROW_H)
    if choice then
      s.root, key_picked = choice.value, true
    end
  end
  x = x + ROOT_W + GAP
  if ui.dropdown("scale", x, y, scale_w, ROW_H, core.scale_name(s), key_hint) then
    local items = {}
    for _, scale in ipairs(core.SCALES) do
      items[#items + 1] = { label = scale.name, checked = s.scale == scale.id, value = scale.id }
    end
    if core.parse_scale_string(s.scale_string) then
      items[#items + 1] = { label = "Custom (editor)", checked = s.scale == "custom", value = "custom" }
    end
    local choice = ui.menu(items, x, y + ROW_H)
    if choice then
      s.scale, key_picked = choice.value, true
    end
  end
  y = y + ROW_H + ROW_GAP

  field_label("Range", PAD, y)
  x = field_x
  local octaves = {}
  for o = -1, 9 do
    octaves[#octaves + 1] = o
  end
  local function octave_menu(id, prefix, value, ox, hint)
    if ui.dropdown(id, ox, y, octave_w, ROW_H, prefix .. value, hint) then
      local items = {}
      for _, o in ipairs(octaves) do
        items[#items + 1] = { label = prefix .. o, checked = o == value, value = o }
      end
      local choice = ui.menu(items, ox, y + ROW_H)
      if choice then
        return choice.value
      end
    end
    return value
  end
  s.low_octave = octave_menu("lo", "C", s.low_octave, x, "Lowest note.")
  local _, to_h = ui.measure("to", "small")
  ui.text("to", x + octave_w, y + (ROW_H - to_h) / 2, "small", C.dim, "center", TO_W)
  s.high_octave = octave_menu("hi", "B", s.high_octave, x + octave_w + TO_W, "Highest note.")
  if s.high_octave < s.low_octave then
    s.high_octave = s.low_octave
  end
  return y + ROW_H + SECTION_GAP
end

local function lengths_index(id)
  for i, l in ipairs(core.LENGTHS) do
    if l.id == id then
      return i
    end
  end
  return 2
end

local function percent(v)
  return v .. "%"
end

local function percent_knob(id, label, key, lo, hi, hint)
  return {
    id = id,
    label = label,
    value = s[key],
    lo = lo,
    hi = hi,
    default = settings.DEFAULTS[key],
    hint = hint,
    format = percent,
    set = function(v)
      s[key] = v
    end,
  }
end

local function dynamics_knob(hint, format)
  local knob = percent_knob("velocity", "Dynamics", "vel_variation", 0, 100, hint)
  knob.format = format
  return knob
end

local function knobs_for(mode)
  local leap = {
    id = "leap",
    label = "Leap",
    value = s.max_leap,
    lo = 1,
    hi = 8,
    default = settings.DEFAULTS.max_leap,
    hint = "Leap: the biggest jump between neighboring notes, in scale steps.",
    format = function(v)
      return v == 1 and "1 step" or v .. " steps"
    end,
    set = function(v)
      s.max_leap = v
    end,
  }
  local pull = percent_knob("pull", "Pull", "tonal_pull", 0, 100, "Pull: how much more often the root and fifth come up.")
  local gate = percent_knob("gate", "Gate", "gate", 5, GATE_MIXED, "Gate: how much of each step a note fills. Legato fills it all; Mixed gives each note a short, normal or held length.")
  gate.value = s.gate_mixed and GATE_MIXED or s.gate
  gate.wide = { [100] = GATE_STOP_WIDTH, [GATE_MIXED] = GATE_STOP_WIDTH }
  gate.dots = { 100, GATE_MIXED }
  gate.format = function(v)
    if v == GATE_MIXED then
      return "Mixed"
    end
    return v == 100 and "Legato" or percent(v)
  end
  gate.set = function(v)
    s.gate_mixed = v == GATE_MIXED
    if not s.gate_mixed then
      s.gate = v
    end
  end
  if mode == "repitch" then
    return {
      percent_knob("thin", "Thin", "thin", 0, 100, "Thin: mutes this share of the notes."),
      leap,
      pull,
      dynamics_knob("Dynamics: how far each note's velocity can move from where it is. Even keeps them as they are.", function(v)
        return v == 0 and "Even" or percent(v)
      end),
    }
  end
  return {
    {
      id = "length",
      label = "Length",
      value = lengths_index(s.lengths),
      lo = 1,
      hi = #core.LENGTHS,
      steps = true,
      default = lengths_index(settings.DEFAULTS.lengths),
      hint = "Length: Short, Medium, Long or Mixed notes.",
      format = function(v)
        return core.LENGTHS[v].name
      end,
      set = function(v)
        s.lengths = core.LENGTHS[v].id
      end,
    },
    percent_knob("rests", "Rests", "rest", 0, 95, "Rests: the share of steps left silent."),
    gate,
    leap,
    pull,
    dynamics_knob("Dynamics: the range of velocities the notes can get. Even plays every note at the same level.", function(v)
      if v == 0 then
        return "Even"
      end
      local lo, hi = core.velocity_range(v, core.BASE_VELOCITY)
      return string.format("%d–%d", math.floor(lo + 0.5), math.floor(hi + 0.5))
    end),
  }
end

local function draw_knobs(y, w, mode)
  local knobs = knobs_for(mode)
  local avail = w - 2 * PAD
  local cols = KNOB_COLUMNS
  local cell = avail / cols
  local radius = clamp(math.floor(cell / 2) - 16, KNOB_MIN_R, KNOB_MAX_R)
  local row_h = ui.knob_height(radius)
  local rows = math.ceil(#knobs / cols)
  for i, k in ipairs(knobs) do
    knob_state[k.id] = knob_state[k.id] or {}
    k.state = knob_state[k.id]
    k.radius = radius
    local col, row = (i - 1) % cols, (i - 1) // cols
    k.set((ui.knob(k.id, PAD + col * cell, y + row * (row_h + ROW_GAP), cell, k)))
  end
  return y + rows * row_h + (rows - 1) * ROW_GAP + SECTION_GAP
end

local function draw_seed(y, w)
  local field_x, field_w = field_column(w)
  field_label("Seed", PAD, y)
  if ui.button("seed", field_x, y, field_w, ROW_H, tostring(s.seed), { align = "left", hint = "The seed behind these notes. Click to type one and get a result back." }) then
    local value = ask("ReaRMG", "Seed", tostring(s.seed))
    local n = value and math.tointeger(tonumber(value))
    if n then
      s.seed = math.max(1, math.min(0x7fffffff, n))
    end
  end
  return y + ROW_H + ROW_GAP + 4
end

local function draw_actions(y, w)
  if ui.button("reroll", PAD, y, w - 2 * PAD, REROLL_H, "Re-roll", {
    icon = "dice",
    font = "button",
    bg = C.accent,
    bg_hover = C.accent_hi,
    bg_active = C.accent_lo,
    color = C.on_accent,
    radius = 7,
    hint = "Re-roll with a new seed. Shortcut: R.",
  }) then
    new_seed()
  end

  return y + REROLL_H + SECTION_GAP
end

local function panel_menu()
  local docked = gfx.dock(-1) & 1 == 1
  local items = {
    { label = docked and "Undock panel" or "Dock panel", action = "dock" },
    { separator = true },
  }
  for _, a in ipairs(ui.ACCENTS) do
    items[#items + 1] = { label = "Accent: " .. a.name, checked = ui.accent == a.id, accent = a.id }
  end
  items[#items + 1] = { separator = true }
  items[#items + 1] = { label = "Show resource usage", checked = show_resources, action = "resources" }
  local choice = ui.menu(items, ui.mouse.x, ui.mouse.y)
  if not choice then
    return
  end
  if choice.action == "resources" then
    show_resources = not show_resources
    settings.save_show_resources(show_resources)
  elseif choice.accent then
    ui.set_accent(choice.accent)
    settings.save_accent(choice.accent)
  elseif docked then
    gfx.dock(0)
  else
    local saved = settings.load_window()
    gfx.dock(saved & 1 == 1 and saved or 1)
  end
end

local function draw_panel()
  ui.begin_frame()
  local w = ui.width()
  local mode = resolved and resolved.mode or "generate"

  local y = draw_header(w)
  y = draw_fields(y, w)
  y = draw_knobs(y, w, mode)
  y = draw_seed(y, w)
  y = draw_actions(y, w)

  local idle_hint = gfx.dock(-1) & 1 == 1 and "Right-click the panel to undock it or change its color."
    or "Right-click the panel to dock it or change its color."
  y = y + ROW_GAP
  ui.rect(PAD, y, w - 2 * PAD, 1, C.border)
  y = y + ROW_GAP + 2
  y = y + ui.text_wrapped(ui.hint or idle_hint, PAD, y, w - 2 * PAD, "small", C.dim, SMALL_LINE_H)
  if show_resources then
    y = y + 6 + ui.text_wrapped(usage.text or "Measuring resource usage...", PAD, y + 6, w - 2 * PAD, "small", C.dim, SMALL_LINE_H)
  end
  local content_h = y + PAD

  local max_scroll = math.max(0, content_h - ui.height())
  if ui.mouse.wheel ~= 0 and not ui.mouse.wheel_used then
    ui.scroll = ui.scroll - ui.mouse.wheel * 30
  end
  ui.scroll = math.max(0, math.min(max_scroll, ui.scroll))
  ui.end_frame()
  gfx.update()

  if ui.mouse.right_clicked then
    panel_menu()
  end
end

local function measure_usage(started)
  local now = reaper.time_precise()
  usage.busy = usage.busy + (now - started)
  local elapsed = now - usage.window_start
  if elapsed >= USAGE_WINDOW_SECONDS then
    usage.text = string.format("ReaRMG is using %.1f%% of a CPU core and %d KB of memory.", usage.busy / elapsed * 100, math.floor(collectgarbage("count") + 0.5))
    usage.busy, usage.window_start = 0, now
  end
end

local function frame()
  if finished then
    return
  end
  local started = reaper.time_precise()

  frame_count = frame_count + 1
  if frame_count % CONTEXT_CHECK_FRAMES == 0 and rio.context_signature() ~= context_sig then
    commit()
    build()
  end
  if resolved and not targets_valid() then
    resolved, snap = nil, nil
    err = "The MIDI item was deleted. Select another one."
  end

  local char = gfx.getchar()
  if char < 0 then
    finish()
    return
  end

  local dragging = gfx.mouse_cap & 3 ~= 0
  local redraw_sig = table.concat({
    ui.hover_id(),
    dragging and gfx.mouse_x or "",
    dragging and gfx.mouse_y or "",
    gfx.mouse_cap,
    gfx.mouse_wheel,
    gfx.w,
    gfx.h,
    gfx.ext_retina,
    gfx.dock(-1),
    char,
    ui.scroll,
    ui.accent,
    settings_key,
    tostring(resolved),
    tostring(err),
    tostring(selected_preset),
    tostring(key_picked),
    show_resources and usage.text or "",
  }, "|")
  if redraw_sig ~= last_redraw_sig then
    last_redraw_sig = redraw_sig
    draw_panel()
  end

  if char == KEY_R or char == KEY_R_UPPER then
    new_seed()
  elseif char == KEY_SPACE then
    reaper.Main_OnCommand(CMD_PLAY_STOP, 0)
  elseif char == KEY_ESC then
    close_requested = true
  end

  if settings.encode(s) ~= settings_key then
    s = settings.sanitize(s)
    settings_key = settings.encode(s)
  end
  if resolved and settings_key ~= last_key then
    preview()
    last_key = settings_key
  end

  if close_requested then
    finish()
    return
  end
  measure_usage(started)
  reaper.defer(frame)
end

gfx.ext_retina = 1
gfx.init(VERSION and "ReaRMG " .. VERSION or "ReaRMG", WIN_W, WIN_H, dock, win_x or 200, win_y or 200)
build()
reaper.defer(frame)
