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
--   - ReaRMG: the dialog. Requires ReaImGui (ReaTeam Extensions).
--   - ReaRMG - Re-roll: runs with the last settings and a new seed.
--   - ReaRMG - Repeat last: runs with the last settings and seed.
--
--   Select notes, run it, press R until you like what you hear.
-- @provides
--   [main=main,midi_editor] .
--   [main=main,midi_editor] ReaRMG - Repeat last.lua
--   [main=main,midi_editor] ReaRMG - Re-roll.lua
--   lib/core.lua
--   lib/reaper_io.lua
--   lib/settings.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

if not reaper.ImGui_GetBuiltinPath then
  local msg = "The ReaRMG dialog needs ReaImGui. Install it from ReaPack (ReaTeam Extensions), restart REAPER, then run ReaRMG again.\n\nAlready installed it? Restart REAPER: extensions only load at startup."
  if reaper.ReaPack_BrowsePackages then
    reaper.MB(msg .. "\n\nReaPack will open on the ReaImGui package.", "ReaRMG", 0)
    reaper.ReaPack_BrowsePackages("ReaImGui")
  else
    reaper.MB(msg, "ReaRMG", 0)
  end
  return
end

package.path = reaper.ImGui_GetBuiltinPath() .. "/?.lua;" .. package.path
local ImGui = require("imgui")("0.10")

local core = require("core")
local settings = require("settings")
local rio = require("reaper_io")

local GRIDS = {
  { 0, "Editor grid" },
  { 1, "1/4" },
  { 0.5, "1/8" },
  { 0.25, "1/16" },
  { 0.125, "1/32" },
  { 1 / 3, "1/8 triplet" },
  { 1 / 6, "1/16 triplet" },
}

local MOTIFS = {
  { 0, "Off" },
  { 4, "1 bar" },
  { 8, "2 bars" },
}

local MODES = {
  { "auto", "Auto" },
  { "generate", "Generate" },
  { "repitch", "Re-pitch" },
}

local ERROR_COLOR = 0xFF7070FF
local WARN_COLOR = 0xE0C060FF
local REAPER_DOCKER = ~0
local CONTEXT_CHECK_FRAMES = 15

local ctx = ImGui.CreateContext("ReaRMG")

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
rio.apply_editor_key(s)

local resolved, snap, err
local built_mode
local pooled_ok = false
local last_key
local context_sig
local frame_count = 0
local finished = false
local preset_name = ""
local selected_preset
local dock_id = settings.load_dock()
local pending_dock = dock_id ~= 0 and dock_id or nil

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
  built_mode = s.mode
  last_key = nil
  local r, e = rio.resolve(s)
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

local function finish(apply)
  if finished then
    return
  end
  finished = true
  if apply and resolved then
    restore_preview()
    rio.discard_created(resolved)
    rio.apply(s, resolved)
    settings.save_last(s)
    resolved, snap = nil, nil
  else
    teardown()
    reaper.UpdateArrange()
  end
end

reaper.atexit(function()
  finish(false)
end)

local function near(a, b)
  return math.abs(a - b) < 1e-6
end

local function combo(label, list, value, width)
  local preview_label = tostring(value)
  for _, entry in ipairs(list) do
    if entry[1] == value or (type(value) == "number" and near(entry[1], value)) then
      preview_label = entry[2]
    end
  end
  if width then
    ImGui.SetNextItemWidth(ctx, width)
  end
  if ImGui.BeginCombo(ctx, label, preview_label) then
    for _, entry in ipairs(list) do
      if ImGui.Selectable(ctx, entry[2], preview_label == entry[2]) then
        value = entry[1]
      end
    end
    ImGui.EndCombo(ctx)
  end
  return value
end

local function slider(label, key, lo, hi, fmt, tip)
  local _, v = ImGui.SliderInt(ctx, label, s[key], lo, hi, fmt)
  s[key] = v
  if tip then
    ImGui.SetItemTooltip(ctx, tip)
  end
end

local function new_seed()
  s.seed = core.new_seed(rio.entropy())
end

local function apply_preset(values)
  local mode = s.mode
  s = settings.sanitize(settings.merge(s, values))
  s.mode = mode
end

local function draw_status()
  if err then
    ImGui.PushTextWrapPos(ctx, 0)
    ImGui.TextColored(ctx, ERROR_COLOR, err)
    ImGui.PopTextWrapPos(ctx)
    return
  end
  if resolved then
    ImGui.TextDisabled(ctx, rio.describe(resolved))
    for _, w in ipairs(resolved.warnings) do
      ImGui.PushTextWrapPos(ctx, 0)
      ImGui.TextColored(ctx, WARN_COLOR, w)
      ImGui.PopTextWrapPos(ctx)
    end
  end
end

local function draw_presets()
  local user = settings.preset_names()
  ImGui.SetNextItemWidth(ctx, 200)
  if ImGui.BeginCombo(ctx, "##presets", selected_preset or "Presets") then
    for _, p in ipairs(settings.PRESETS) do
      if ImGui.Selectable(ctx, p.name, selected_preset == p.name) then
        apply_preset(p.values)
        selected_preset = p.name
      end
    end
    if #user > 0 then
      ImGui.Separator(ctx)
      for _, name in ipairs(user) do
        if ImGui.Selectable(ctx, name .. "##user", selected_preset == name) then
          local values = settings.load_preset(name)
          if values then
            apply_preset(values)
            selected_preset = name
          end
        end
      end
    end
    ImGui.EndCombo(ctx)
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Save...") then
    preset_name = selected_preset or ""
    ImGui.OpenPopup(ctx, "Save preset")
  end
  local is_user = false
  for _, name in ipairs(user) do
    if name == selected_preset then
      is_user = true
    end
  end
  if is_user then
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Delete") then
      settings.delete_preset(selected_preset)
      selected_preset = nil
    end
  end

  if ImGui.BeginPopupModal(ctx, "Save preset", true, ImGui.WindowFlags_AlwaysAutoResize) then
    if ImGui.IsWindowAppearing(ctx) then
      ImGui.SetKeyboardFocusHere(ctx)
    end
    local _, name = ImGui.InputText(ctx, "Name", preset_name)
    preset_name = name
    local trimmed = preset_name:match("^%s*(.-)%s*$")
    local can_save = trimmed ~= ""
    if not can_save then
      ImGui.BeginDisabled(ctx)
    end
    if ImGui.Button(ctx, "Save") or (can_save and ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)) then
      settings.save_preset(trimmed, s)
      selected_preset = trimmed
      ImGui.CloseCurrentPopup(ctx)
    end
    if not can_save then
      ImGui.EndDisabled(ctx)
    end
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Cancel") then
      ImGui.CloseCurrentPopup(ctx)
    end
    ImGui.EndPopup(ctx)
  end
end

local function draw_key()
  ImGui.SetNextItemWidth(ctx, 70)
  if ImGui.BeginCombo(ctx, "##root", core.NOTE_NAMES[s.root + 1]) then
    for i, name in ipairs(core.NOTE_NAMES) do
      if ImGui.Selectable(ctx, name, s.root == i - 1) then
        s.root = i - 1
        s.follow_key = false
      end
    end
    ImGui.EndCombo(ctx)
  end
  ImGui.SameLine(ctx)
  ImGui.SetNextItemWidth(ctx, 170)
  if ImGui.BeginCombo(ctx, "Key", core.scale_name(s)) then
    for _, scale in ipairs(core.SCALES) do
      if ImGui.Selectable(ctx, scale.name, s.scale == scale.id) then
        s.scale = scale.id
        s.follow_key = false
      end
    end
    if core.parse_scale_string(s.scale_string) then
      if ImGui.Selectable(ctx, "Custom (editor)", s.scale == "custom") then
        s.scale = "custom"
      end
    end
    ImGui.EndCombo(ctx)
  end

  slider("Lowest octave", "low_octave", -1, 9, "C%d")
  slider("Highest octave", "high_octave", -1, 9, "B%d")
  if s.low_octave > s.high_octave then
    s.high_octave = s.low_octave
  end
end

local function draw_main(mode)
  if mode == "repitch" then
    slider("Thin out", "thin", 0, 100, "%d%%", "Mutes this share of the notes")
  else
    local lengths = {}
    for i, l in ipairs(core.LENGTHS) do
      lengths[i] = { l.id, l.name }
    end
    s.lengths = combo("Note lengths", lengths, s.lengths)
    slider("Rests", "rest", 0, 95, "%d%%", "The share of steps left silent")
  end
  slider("Max leap", "max_leap", 1, 8, "%d scale steps", "The biggest jump between neighbouring notes")
  slider("Stick to root and fifth", "tonal_pull", 0, 100, "%d%%", "How much more often the root and fifth come up")
  if mode ~= "repitch" then
    s.motif_len = combo("Motif", MOTIFS, s.motif_len)
    ImGui.SetItemTooltip(ctx, "Generate a short phrase and repeat it with small changes")
    if s.motif_len > 0 then
      slider("Mutate", "mutate", 0, 100, "%d%%", "How much each repeat of the motif changes")
    end
  end
end

local function draw_more(mode)
  if not ImGui.CollapsingHeader(ctx, "More") then
    return
  end
  s.mode = combo("Mode", MODES, s.mode)
  ImGui.SetItemTooltip(ctx, "Auto re-pitches selected notes in the MIDI editor and generates everywhere else")
  local _, follow = ImGui.Checkbox(ctx, "Follow the MIDI editor's key snap", s.follow_key)
  if follow and not s.follow_key then
    s.follow_key = true
    rio.apply_editor_key(s)
  end
  s.follow_key = follow
  if mode == "repitch" then
    local _, v = ImGui.Checkbox(ctx, "Re-roll velocities", s.repitch_velocity)
    s.repitch_velocity = v
  else
    s.grid = combo("Grid", GRIDS, s.grid)
    slider("Quantize", "quantize", 0, 100, "%d%%", "100% puts notes on the grid. 0% keeps free lengths, like dotted notes off the beat.")
    slider("Gate", "gate", 5, 100, "%d%%", "How much of each step a note fills")
    local _, replace = ImGui.Checkbox(ctx, "Replace notes in the range", s.replace)
    s.replace = replace
  end
  local _, repeat_weight = ImGui.SliderDouble(ctx, "Repeat notes", s.repeat_weight, 0, 2, "%.1f")
  s.repeat_weight = repeat_weight
  ImGui.SetItemTooltip(ctx, "How likely a note repeats the one before it")
  if mode ~= "repitch" or s.repitch_velocity then
    slider("Lowest velocity", "vel_min", 1, 127, "%d")
    slider("Highest velocity", "vel_max", 1, 127, "%d")
    if s.vel_min > s.vel_max then
      s.vel_max = s.vel_min
    end
  end
end

local function draw_footer()
  ImGui.Separator(ctx)
  ImGui.SetNextItemWidth(ctx, 120)
  local changed, seed = ImGui.InputInt(ctx, "Seed", s.seed, 0, 0)
  if changed then
    s.seed = math.max(1, math.min(0x7fffffff, seed))
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Re-roll (R)") then
    new_seed()
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Surprise me") then
    local mode = s.mode
    s = settings.sanitize(core.surprise(core.rng(core.new_seed(rio.entropy())), s))
    s.mode, s.follow_key = mode, false
    selected_preset = nil
  end
  ImGui.SetItemTooltip(ctx, "Randomize the settings themselves, within musical bounds")
  ImGui.Spacing(ctx)
  local apply = false
  if not resolved then
    ImGui.BeginDisabled(ctx)
  end
  if ImGui.Button(ctx, "Apply (Enter)", 120) then
    apply = true
  end
  if not resolved then
    ImGui.EndDisabled(ctx)
  end
  ImGui.SameLine(ctx)
  local cancel = ImGui.Button(ctx, "Cancel (Esc)", 120)
  ImGui.SameLine(ctx)
  local changed_dock, docked = ImGui.Checkbox(ctx, "Dock", dock_id < 0)
  if changed_dock then
    pending_dock = docked and REAPER_DOCKER or 0
  end
  ImGui.SetItemTooltip(ctx, "Dock the window in REAPER's docker")
  return apply, cancel
end

local function shortcuts()
  if not ImGui.IsWindowFocused(ctx, ImGui.FocusedFlags_RootAndChildWindows) or ImGui.IsAnyItemActive(ctx) then
    return false, false
  end
  if ImGui.IsPopupOpen(ctx, "", ImGui.PopupFlags_AnyPopupId) then
    return false, false
  end
  if ImGui.IsKeyPressed(ctx, ImGui.Key_R, false) then
    new_seed()
  end
  local apply = ImGui.IsKeyPressed(ctx, ImGui.Key_Enter, false) or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter, false)
  local cancel = ImGui.IsKeyPressed(ctx, ImGui.Key_Escape, false)
  return apply and resolved ~= nil, cancel
end

local function frame()
  if finished then
    return
  end

  frame_count = frame_count + 1
  if s.mode ~= built_mode then
    build()
  elseif frame_count % CONTEXT_CHECK_FRAMES == 0 and rio.context_signature() ~= context_sig then
    build()
  end
  if resolved and not targets_valid() then
    resolved, snap = nil, nil
    err = "The MIDI item was deleted. Select another one."
  end

  if pending_dock then
    ImGui.SetNextWindowDockID(ctx, pending_dock)
    pending_dock = nil
  end
  ImGui.SetNextWindowSize(ctx, 420, 520, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, "ReaRMG", true)
  local apply, cancel = false, false
  if visible then
    local current_dock = ImGui.GetWindowDockID(ctx)
    if current_dock ~= dock_id then
      dock_id = current_dock
      settings.save_dock(dock_id)
    end
    local mode = resolved and resolved.mode or s.mode
    draw_status()
    draw_presets()
    ImGui.Spacing(ctx)
    draw_key()
    draw_main(mode)
    ImGui.Spacing(ctx)
    draw_more(mode)
    local a, c = draw_footer()
    local ka, kc = shortcuts()
    apply, cancel = a or ka, c or kc
    ImGui.End(ctx)
  end

  s = settings.sanitize(s)
  local key = settings.encode(s)
  if resolved and key ~= last_key then
    preview()
    last_key = key
  end

  if apply then
    finish(true)
    return
  end
  if cancel or not open then
    finish(false)
    return
  end
  reaper.defer(frame)
end

build()
reaper.defer(frame)
