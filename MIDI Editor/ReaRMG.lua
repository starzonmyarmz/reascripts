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

local LENGTHS = {
  { 0.25, "1/16" },
  { 0.5, "1/8" },
  { 0.75, "Dotted 1/8" },
  { 1, "1/4" },
  { 1.5, "Dotted 1/4" },
  { 2, "1/2" },
  { 3, "Dotted 1/2" },
  { 4, "Whole" },
}

local MOTIFS = {
  { 0, "Off" },
  { 1, "1 beat" },
  { 2, "2 beats" },
  { 4, "4 beats" },
  { 8, "8 beats" },
  { 16, "16 beats" },
}

local MODES = {
  { "auto", "Auto" },
  { "generate", "Generate" },
  { "repitch", "Re-pitch" },
}

local ERROR_COLOR = 0xFF7070FF
local WARN_COLOR = 0xE0C060FF

local ctx = ImGui.CreateContext("ReaRMG")

local s = settings.load_last() or settings.sanitize(settings.DEFAULTS)
rio.apply_editor_key(s)

local resolved, snap, err
local built_mode
local pooled_ok = false
local last_key
local finished = false
local preset_name = ""
local selected_preset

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
  if not r then
    return
  end
  if r.pooled and not pooled_ok then
    if not rio.confirm_pooled(r) then
      err = "The item is pooled. Pick another item, or confirm to edit the whole pool."
      return
    end
    pooled_ok = true
  end
  resolved = r
  reaper.PreventUIRefresh(1)
  for _, t in ipairs(resolved.targets) do
    rio.ensure_item(t)
  end
  reaper.PreventUIRefresh(-1)
  snap = rio.snapshot(resolved)
end

local function preview()
  if not resolved then
    return
  end
  restore_preview()
  rio.write_all(s, resolved)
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

local function label_for(list, value)
  for _, entry in ipairs(list) do
    if near(entry[1], value) then
      return entry[2]
    end
  end
  return tostring(value)
end

local function combo(label, list, value)
  local changed = false
  if ImGui.BeginCombo(ctx, label, label_for(list, value)) then
    for _, entry in ipairs(list) do
      if ImGui.Selectable(ctx, entry[2], near(entry[1], value)) then
        value, changed = entry[1], true
      end
    end
    ImGui.EndCombo(ctx)
  end
  return changed, value
end

local function slider(label, key, lo, hi, fmt, tip)
  local _, v = ImGui.SliderInt(ctx, label, s[key], lo, hi, fmt)
  s[key] = v
  if tip then
    ImGui.SetItemTooltip(ctx, tip)
  end
end

local function slider_double(label, key, lo, hi, fmt, tip)
  local _, v = ImGui.SliderDouble(ctx, label, s[key], lo, hi, fmt)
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

local function draw_mode()
  local mode_label = "Auto"
  for _, m in ipairs(MODES) do
    if m[1] == s.mode then
      mode_label = m[2]
    end
  end
  ImGui.SetNextItemWidth(ctx, 140)
  if ImGui.BeginCombo(ctx, "Mode", mode_label) then
    for _, m in ipairs(MODES) do
      if ImGui.Selectable(ctx, m[2], m[1] == s.mode) then
        s.mode = m[1]
      end
    end
    ImGui.EndCombo(ctx)
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Refresh target") then
    build()
  end
  ImGui.SetItemTooltip(ctx, "Pick up a new item, note or time selection")

  if err then
    ImGui.PushTextWrapPos(ctx, 0)
    ImGui.TextColored(ctx, ERROR_COLOR, err)
    ImGui.PopTextWrapPos(ctx)
  elseif resolved then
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
  ImGui.SeparatorText(ctx, "Key")
  local changed, follow = ImGui.Checkbox(ctx, "Follow the MIDI editor's key snap", s.follow_key)
  if changed then
    s.follow_key = follow
    if follow then
      rio.apply_editor_key(s)
    end
  end
  ImGui.SetItemTooltip(ctx, "When key snap is on in the MIDI editor, use its key and scale")

  ImGui.SetNextItemWidth(ctx, 80)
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
  ImGui.SetNextItemWidth(ctx, 180)
  if ImGui.BeginCombo(ctx, "Key and scale", core.scale_name(s)) then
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

local function draw_melody()
  ImGui.SeparatorText(ctx, "Melody")
  slider("Max leap", "max_leap", 1, 8, "%d scale steps", "The biggest jump between neighbouring notes")
  slider_double("Root weight", "root_weight", 0, 6, "%.1f", "How much more often the root comes up than other notes")
  slider_double("Fifth weight", "fifth_weight", 0, 6, "%.1f")
  slider_double("Repeat weight", "repeat_weight", 0, 2, "%.1f", "How likely a note repeats the one before it")
  local _, motif = combo("Motif length", MOTIFS, s.motif_len)
  s.motif_len = motif
  ImGui.SetItemTooltip(ctx, "Generate a short phrase and repeat it with small changes")
  if s.motif_len > 0 then
    slider("Mutate", "mutate", 0, 100, "%d%%", "How much each repeat of the motif changes")
  end
end

local function draw_rhythm(mode)
  ImGui.SeparatorText(ctx, "Rhythm")
  if mode == "repitch" then
    slider("Thin out", "thin", 0, 100, "%d%%", "Mutes this share of the notes")
    local _, v = ImGui.Checkbox(ctx, "Re-roll velocities", s.repitch_velocity)
    s.repitch_velocity = v
    return
  end
  local _, grid = combo("Grid", GRIDS, s.grid)
  s.grid = grid
  slider("Quantize", "quantize", 0, 100, "%d%%", "100% puts notes on the grid. 0% keeps free lengths, like dotted notes off the beat.")
  local _, lmin = combo("Shortest note", LENGTHS, s.len_min)
  local _, lmax = combo("Longest note", LENGTHS, s.len_max)
  s.len_min, s.len_max = lmin, math.max(lmin, lmax)
  slider("Gate", "gate", 5, 100, "%d%%", "How much of each step a note fills")
  slider("Rests at start", "rest", 0, 95, "%d%%")
  slider("Rests at end", "rest_end", 0, 95, "%d%%", "Ramp the rests across the selection to thin out or build up")
  local _, replace = ImGui.Checkbox(ctx, "Replace notes in the range", s.replace)
  s.replace = replace
end

local function draw_velocity(mode)
  if mode == "repitch" and not s.repitch_velocity then
    return
  end
  ImGui.SeparatorText(ctx, "Velocity")
  slider("Lowest", "vel_min", 1, 127, "%d")
  slider("Highest", "vel_max", 1, 127, "%d")
  if s.vel_min > s.vel_max then
    s.vel_max = s.vel_min
  end
  slider("Drift by end", "vel_end", -60, 60, "%+d", "Adds this much velocity by the end of the selection")
end

local function draw_footer()
  ImGui.Separator(ctx)
  ImGui.SetNextItemWidth(ctx, 140)
  local changed, seed = ImGui.InputInt(ctx, "Seed", s.seed, 0, 0)
  if changed then
    s.seed = math.max(1, math.min(0x7fffffff, seed))
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Re-roll (R)") then
    new_seed()
  end
  if ImGui.Button(ctx, "Surprise me") then
    local mode = s.mode
    s = settings.sanitize(core.surprise(core.rng(core.new_seed(rio.entropy())), s))
    s.mode, s.follow_key = mode, false
    selected_preset = nil
  end
  ImGui.SetItemTooltip(ctx, "Randomize the settings themselves, within musical bounds")
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Reset to defaults") then
    local mode, seed = s.mode, s.seed
    s = settings.sanitize(settings.DEFAULTS)
    s.mode, s.seed = mode, seed
    rio.apply_editor_key(s)
    selected_preset = nil
  end
  ImGui.Spacing(ctx)
  local apply = false
  if not resolved then
    ImGui.BeginDisabled(ctx)
  end
  if ImGui.Button(ctx, "Apply (Enter)", 130) then
    apply = true
  end
  if not resolved then
    ImGui.EndDisabled(ctx)
  end
  ImGui.SameLine(ctx)
  local cancel = ImGui.Button(ctx, "Cancel (Esc)", 130)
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

  if s.mode ~= built_mode then
    build()
  end
  if resolved and not targets_valid() then
    resolved, snap = nil, nil
    err = "The MIDI item was deleted. Select another and press Refresh target."
  end

  ImGui.SetNextWindowSize(ctx, 460, 720, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, "ReaRMG", true)
  local apply, cancel = false, false
  if visible then
    draw_mode()
    draw_presets()
    local mode = resolved and resolved.mode or s.mode
    draw_key()
    draw_melody()
    draw_rhythm(mode)
    draw_velocity(mode)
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
