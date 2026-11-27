-- @description ReaRMG: random MIDI generator
-- @author Daniel Marino
-- @version 0.0.0
-- @changelog
--   First release.
-- @link https://github.com/starzonmyarmz/rearmg
-- @about
--   # ReaRMG
--
--   Reaper Random MIDI Generator. Writes random notes in a key over a time
--   selection, or re-pitches selected notes into a key while keeping their
--   rhythm. Results come from a seed, so a take can be reproduced, and the
--   preview updates live until you apply it as a single undo step.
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

local MOTIFS = {
  { 0, "Off" },
  { 4, "1 bar" },
  { 8, "2 bars" },
}

local PAD = 22
local ROW_H = 28
local ROW_GAP = 10
local SECTION_GAP = 22
local REROLL_H = 44
local MORE_ROW_H = 36
local MORE_LABEL_W = 190
local MORE_VALUE_W = 56
local SEED_MAX_W = 220
local WIN_W, WIN_H = 460, 470
local CONTEXT_CHECK_FRAMES = 15
local KEY_ESC, KEY_R, KEY_R_UPPER = 27, 114, 82
local CLOSE_SIZE = 26
local KNOB_MIN_CELL = 92
local STATUS_MIN_W = 70
local SMALL_LINE_H = 18
local STACK_GAP = 14
local MORE_STACK_BELOW = 330
local UNDO_KEYS = ui.IS_MAC and "Cmd+Z" or "Ctrl+Z"

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
rio.apply_editor_key(s)

local resolved, snap, err
local key_picked = false
local pooled_ok = false
local last_key
local context_sig
local frame_count = 0
local finished = false
local selected_preset
local more_open = false
local close_requested = false
local knob_state = {}

local dock, win_x, win_y = settings.load_window()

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

local function near(a, b)
  return math.abs(a - b) < 1e-6
end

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
  items[#items + 1] = { label = "Save current settings...", action = "save" }
  if is_user then
    items[#items + 1] = { label = "Delete \"" .. selected_preset .. "\"", action = "delete" }
  end
  items[#items + 1] = { label = "Surprise me (random settings)", action = "surprise" }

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

local function draw_header(w)
  local y = 18
  ui.text("ReaRMG", PAD, y + 4, "title", C.accent)
  local title_w = ui.measure("ReaRMG", "title")
  local close_x = w - PAD - CLOSE_SIZE + 6
  local status = resolved and rio.describe(resolved) or ""
  local status_w = close_x - ROW_GAP - PAD - title_w - 10
  local status_inline = status_w >= STATUS_MIN_W and ui.measure(status, "small") <= status_w
  if status_inline then
    local _, th = ui.measure(status, "small")
    ui.text(status, PAD + title_w + 10, y + (ROW_H - th) / 2, "small", C.dim)
  end
  if ui.close_button("close", close_x, y + (ROW_H - CLOSE_SIZE) / 2, CLOSE_SIZE, "Close and keep the notes. " .. UNDO_KEYS .. " undoes them in one step.") then
    close_requested = true
  end
  y = y + ROW_H + ROW_GAP
  if not status_inline and status ~= "" then
    y = y + ui.text_wrapped(status, PAD, y, w - 2 * PAD, "small", C.dim, SMALL_LINE_H)
  end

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

local function draw_fields(y, w)
  local label_w = 0
  for _, label in ipairs({ "PRESET", "KEY", "RANGE" }) do
    label_w = math.max(label_w, ui.measure(label, "label"))
  end
  label_w = label_w + LABEL_GAP + 4
  local field_x = PAD + label_w
  local field_w = math.min(FIELD_MAX_W, w - PAD - field_x)
  local scale_w = math.max(0, field_w - ROOT_W - GAP)
  local octave_w = math.max(OCTAVE_W, (field_w - TO_W) / 2)

  field_label("PRESET", PAD, y)
  if ui.dropdown("presets", field_x, y, field_w, ROW_H, selected_preset or "Choose a starting point", "Presets, saving your own, and random settings") then
    presets_menu(field_x, y + ROW_H)
  end
  y = y + ROW_H + ROW_GAP

  field_label("KEY", PAD, y)
  local x = field_x
  local key_hint = (not key_picked and rio.editor_key()) and "Key: following the MIDI editor's key snap. Pick one to override it."
    or "Key: root note and scale"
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

  field_label("RANGE", PAD, y)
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
  s.low_octave = octave_menu("lo", "C", s.low_octave, x, "Lowest note")
  local _, to_h = ui.measure("to", "small")
  ui.text("to", x + octave_w, y + (ROW_H - to_h) / 2, "small", C.dim, "center", TO_W)
  s.high_octave = octave_menu("hi", "B", s.high_octave, x + octave_w + TO_W, "Highest note")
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

local function motif_index(len)
  for i, m in ipairs(MOTIFS) do
    if near(m[1], len) then
      return i
    end
  end
  return 1
end

local function percent(v)
  return v .. "%"
end

local function knobs_for(mode)
  local leap = {
    id = "leap",
    label = "LEAP",
    value = s.max_leap,
    lo = 1,
    hi = 8,
    default = settings.DEFAULTS.max_leap,
    hint = "Leap: the biggest jump between neighbouring notes, in scale steps",
    format = function(v)
      return v == 1 and "1 step" or v .. " steps"
    end,
    set = function(v)
      s.max_leap = v
    end,
  }
  if mode == "repitch" then
    return {
      {
        id = "thin",
        label = "THIN",
        value = s.thin,
        lo = 0,
        hi = 100,
        default = 0,
        hint = "Thin: mutes this share of the notes",
        format = percent,
        set = function(v)
          s.thin = v
        end,
      },
      leap,
      {
        id = "pull",
        label = "PULL",
        value = s.tonal_pull,
        lo = 0,
        hi = 100,
        default = settings.DEFAULTS.tonal_pull,
        hint = "Pull: how much more often the root and fifth come up",
        format = percent,
        set = function(v)
          s.tonal_pull = v
        end,
      },
    }
  end
  return {
    {
      id = "length",
      label = "LENGTH",
      value = lengths_index(s.lengths),
      lo = 1,
      hi = #core.LENGTHS,
      steps = true,
      default = lengths_index(settings.DEFAULTS.lengths),
      hint = "Length: Short, Mixed, Long or Very long notes",
      format = function(v)
        return core.LENGTHS[v].name:match("^(.-) %(") or core.LENGTHS[v].name
      end,
      set = function(v)
        s.lengths = core.LENGTHS[v].id
      end,
    },
    {
      id = "rests",
      label = "RESTS",
      value = s.rest,
      lo = 0,
      hi = 95,
      default = settings.DEFAULTS.rest,
      hint = "Rests: the share of steps left silent",
      format = percent,
      set = function(v)
        s.rest = v
      end,
    },
    leap,
    {
      id = "motif",
      label = "MOTIF",
      value = motif_index(s.motif_len),
      lo = 1,
      hi = #MOTIFS,
      steps = true,
      default = 1,
      hint = "Motif: repeat a short phrase with small changes",
      format = function(v)
        return MOTIFS[v][2]
      end,
      set = function(v)
        s.motif_len = MOTIFS[v][1]
      end,
    },
  }
end

local function draw_knobs(y, w, mode)
  local knobs = knobs_for(mode)
  local avail = w - 2 * PAD
  local cols = ui.columns(#knobs, avail, KNOB_MIN_CELL)
  local cell = avail / cols
  local row_h = 0
  for i, k in ipairs(knobs) do
    knob_state[k.id] = knob_state[k.id] or {}
    k.state = knob_state[k.id]
    local col, row = (i - 1) % cols, (i - 1) // cols
    local v, kh = ui.knob(k.id, PAD + col * cell, y + row * (row_h + ROW_GAP), cell, k)
    k.set(v)
    row_h = kh
  end
  local rows = math.ceil(#knobs / cols)
  return y + rows * row_h + (rows - 1) * ROW_GAP + SECTION_GAP
end

local function draw_actions(y, w)
  if ui.button("reroll", PAD, y, w - 2 * PAD, REROLL_H, "RE-ROLL", {
    font = "bold",
    bg = C.accent,
    bg_hover = C.accent_hi,
    bg_active = C.accent_lo,
    color = C.on_accent,
    radius = 7,
    hint = "Re-roll with a new seed (R)",
  }) then
    new_seed()
  end

  return y + REROLL_H + SECTION_GAP
end

local function more_layout(y, w, label)
  local avail = w - 2 * PAD
  local _, th = ui.measure(label)
  if w < MORE_STACK_BELOW then
    ui.text(ui.fit(label, "regular", avail), PAD, y, "regular", C.dim)
    local cy = y + th + 4
    return PAD, cy, avail, cy + MORE_ROW_H + STACK_GAP
  end
  local label_w = clamp(avail * 0.42, 120, MORE_LABEL_W)
  ui.text(ui.fit(label, "regular", label_w - 8), PAD, y + (MORE_ROW_H - th) / 2, "regular", C.dim)
  return PAD + label_w, y, avail - label_w, y + MORE_ROW_H
end

local function more_slider(y, w, label, key, lo, hi, opts)
  local fmt = opts.format or percent
  local cx, cy, cw, next_y = more_layout(y, w, label)
  local sw = cw - MORE_VALUE_W
  s[key] = ui.slider("more_" .. key, cx, cy + 4, sw, MORE_ROW_H - 8, s[key], lo, hi, opts)
  local text = fmt(s[key])
  local _, th = ui.measure(text)
  ui.text(text, cx + sw, cy + (MORE_ROW_H - th) / 2, "regular", C.text, "right", MORE_VALUE_W)
  return next_y
end

local function more_seed(y, w)
  local cx, cy, cw, next_y = more_layout(y, w, "Seed")
  local dy = cy + (MORE_ROW_H - ROW_H) / 2
  if ui.button("seed", cx, dy, math.min(SEED_MAX_W, cw), ROW_H, tostring(s.seed), { align = "left", hint = "The seed behind these notes. Click to type one and get a result back." }) then
    local value = ask("ReaRMG", "Seed", tostring(s.seed))
    local n = value and math.tointeger(tonumber(value))
    if n then
      s.seed = math.max(1, math.min(0x7fffffff, n))
    end
  end
  return next_y
end

local function more_toggle(y, w, label, on, id, hint)
  local toggle_w = 34
  local _, th = ui.measure(label)
  ui.text(ui.fit(label, "regular", w - 2 * PAD - toggle_w - ROW_GAP), PAD, y + (MORE_ROW_H - th) / 2, "regular", C.dim)
  local v = ui.toggle(id, w - PAD - toggle_w, y + (MORE_ROW_H - 18) / 2, on, hint)
  return v, y + MORE_ROW_H
end

local function draw_more(y)
  local x = PAD
  local _, th = ui.measure("More")
  if ui.button("more", x, y, 84, ROW_H, "", { hint = "Grid, quantize, velocity and more" }) then
    more_open = not more_open
  end
  local ax, ay = x + 16, y + ROW_H / 2
  if more_open then
    ui.triangle(ax - 4, ay - 2, ax + 4, ay - 2, ax, ay + 3, C.dim)
  else
    ui.triangle(ax - 2, ay - 4, ax - 2, ay + 4, ax + 3, ay, C.dim)
  end
  ui.text("More", x + 30, y + (ROW_H - th) / 2, "regular", C.text)
  return y + ROW_H + (more_open and SECTION_GAP - 6 or ROW_GAP)
end

local function draw_more_rows(y, w, mode)
  if not more_open then
    return y
  end
  y = more_seed(y, w)
  if mode ~= "repitch" then
    y = more_slider(y, w, "Stick to root and fifth", "tonal_pull", 0, 100, { default = settings.DEFAULTS.tonal_pull, hint = "How much more often the root and fifth come up" })
    if s.motif_len > 0 then
      y = more_slider(y, w, "Mutate motif", "mutate", 0, 100, { default = settings.DEFAULTS.mutate, hint = "How much each repeat of the motif changes" })
    end
    y = more_slider(y, w, "Quantize", "quantize", 0, 100, { default = 100, hint = "100% puts notes on the MIDI editor's grid. 0% keeps free lengths, like dotted notes off the beat." })
    y = more_slider(y, w, "Gate", "gate", 5, 100, { default = settings.DEFAULTS.gate, hint = "How much of each step a note fills" })
  else
    s.repitch_velocity, y = more_toggle(y, w, "Re-roll velocities", s.repitch_velocity, "repitch_vel", "Give re-pitched notes new velocities too")
  end
  if mode ~= "repitch" or s.repitch_velocity then
    y = more_slider(y, w, "Velocity", "velocity", 1, 127, { format = tostring, default = settings.DEFAULTS.velocity, hint = "How hard notes play. Each note varies a little around this." })
  end
  return y + 4
end

local function panel_menu()
  local docked = gfx.dock(-1) & 1 == 1
  local choice = ui.menu({
    { label = docked and "Undock panel" or "Dock panel", action = "dock" },
  }, ui.mouse.x, ui.mouse.y)
  if choice and choice.action == "dock" then
    if docked then
      gfx.dock(0)
    else
      local saved = settings.load_window()
      gfx.dock(saved & 1 == 1 and saved or 1)
    end
  end
end

local function frame()
  if finished then
    return
  end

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

  ui.begin_frame()
  local w = ui.width()
  local mode = resolved and resolved.mode or "generate"

  local y = draw_header(w)
  y = draw_fields(y, w)
  y = draw_knobs(y, w, mode)
  y = draw_actions(y, w)
  y = draw_more(y)
  y = draw_more_rows(y, w, mode)

  local idle_hint = gfx.dock(-1) & 1 == 1 and "Right-click the panel to undock it" or "Right-click the panel to dock it"
  y = y + ROW_GAP
  ui.rect(PAD, y, w - 2 * PAD, 1, C.border)
  y = y + ROW_GAP + 2
  local hint_h = ui.text_wrapped(ui.hint or idle_hint, PAD, y, w - 2 * PAD, "small", C.dim, SMALL_LINE_H)
  local content_h = y + hint_h + PAD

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

  if char == KEY_R or char == KEY_R_UPPER then
    new_seed()
  elseif char == KEY_ESC then
    close_requested = true
  end

  s = settings.sanitize(s)
  local key = settings.encode(s)
  if resolved and key ~= last_key then
    preview()
    last_key = key
  end

  if close_requested then
    finish()
    return
  end
  reaper.defer(frame)
end

gfx.ext_retina = 1
gfx.init("ReaRMG", WIN_W, WIN_H, dock, win_x or 200, win_y or 200)
build()
reaper.defer(frame)
