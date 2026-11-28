-- @noindex

local core = require("core")

local M = {}

local EPS = 1e-6
local MIDI_SECTIONS = { [32060] = true, [32061] = true, [32062] = true }


function M.in_midi_editor()
  local _, _, section = reaper.get_action_context()
  return MIDI_SECTIONS[section] == true
end

function M.editor_key()
  local editor = reaper.MIDIEditor_GetActive()
  if not editor or reaper.MIDIEditor_GetSetting_int(editor, "scale_enabled") ~= 1 then
    return nil
  end
  local root = reaper.MIDIEditor_GetSetting_int(editor, "scale_root")
  local _, scale = reaper.MIDIEditor_GetSetting_str(editor, "scale", "")
  local intervals = core.parse_scale_string(scale)
  if not intervals then
    return nil
  end
  return { root = root % 12, scale = core.scale_id_for(intervals) or "custom", scale_string = scale }
end

function M.apply_editor_key(s)
  local key = M.editor_key()
  if not key then
    return s, false
  end
  s.root, s.scale, s.scale_string = key.root, key.scale, key.scale_string
  return s, true
end

local function time_selection()
  local ts, te = reaper.GetSet_LoopTimeRange2(0, false, false, 0, 0, false)
  if te > ts + EPS then
    return ts, te
  end
end

local function item_range(take, warnings)
  local item = reaper.GetMediaItemTake_Item(take)
  local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
  local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
  local start_qn = reaper.TimeMap2_timeToQN(0, pos)
  local end_qn = reaper.TimeMap2_timeToQN(0, pos + len)
  if reaper.GetMediaItemInfo_Value(item, "B_LOOPSRC") == 1 then
    local src_len, is_qn = reaper.GetMediaSourceLength(reaper.GetMediaItemTake_Source(take))
    if is_qn then
      local ppq0 = reaper.MIDI_GetPPQPosFromProjQN(take, start_qn)
      local ppq_per_qn = reaper.MIDI_GetPPQPosFromProjQN(take, start_qn + 1) - ppq0
      local src_end_qn = reaper.MIDI_GetProjQNFromPPQPos(take, src_len * ppq_per_qn)
      if src_end_qn < end_qn - EPS and src_end_qn > start_qn + EPS then
        end_qn = src_end_qn
        warnings[#warnings + 1] = "The item loops, so only its first loop is written."
      end
    end
  end
  return start_qn, end_qn
end

function M.read_notes(take, filter)
  local notes = {}
  local _, count = reaper.MIDI_CountEvts(take)
  for i = 0, count - 1 do
    local _, sel, muted, sp, ep, chan, pitch, vel = reaper.MIDI_GetNote(take, i)
    local note = {
      idx = i,
      sel = sel,
      muted = muted,
      start_qn = reaper.MIDI_GetProjQNFromPPQPos(take, sp),
      end_qn = reaper.MIDI_GetProjQNFromPPQPos(take, ep),
      chan = chan,
      pitch = pitch,
      vel = vel,
    }
    if not filter or filter(note) then
      notes[#notes + 1] = note
    end
  end
  return notes
end

local function pool_guid(item)
  local ok, chunk = reaper.GetItemStateChunk(item, "", false)
  return ok and chunk:match("POOLEDEVTS%s+(%b{})") or nil
end

function M.is_pooled(item)
  local guid = pool_guid(item)
  if not guid then
    return false
  end
  for i = 0, reaper.CountMediaItems(0) - 1 do
    local other = reaper.GetMediaItem(0, i)
    if other ~= item then
      local take = reaper.GetActiveTake(other)
      if take and reaper.TakeIsMIDI(take) and pool_guid(other) == guid then
        return true
      end
    end
  end
  return false
end

local function selected(n)
  return n.sel
end

local function editor_target(take, ts_qn, warnings)
  local item_s, item_e = item_range(take, warnings)
  local sel = M.read_notes(take, selected)
  if #sel > 0 then
    return { take = take, mode = "repitch", notes = sel }
  end
  local lo, hi = item_s, item_e
  if ts_qn then
    lo, hi = math.max(lo, ts_qn[1]), math.min(hi, ts_qn[2])
  end
  if hi <= lo + EPS then
    return nil, "The time selection doesn't overlap this MIDI item."
  end
  return { take = take, mode = "generate", start_qn = lo, end_qn = hi }
end

local function arrange_target(take, ts_qn, warnings)
  local item_s, item_e = item_range(take, warnings)
  local overlaps = ts_qn and ts_qn[2] > item_s + EPS and ts_qn[1] < item_e - EPS
  if ts_qn and not overlaps then
    return nil
  end
  local lo, hi = item_s, item_e
  if ts_qn then
    lo, hi = math.max(lo, ts_qn[1]), math.min(hi, ts_qn[2])
  end
  return { take = take, mode = "generate", start_qn = lo, end_qn = hi }
end

local function midi_take_covering(track, ts, te)
  for i = 0, reaper.CountTrackMediaItems(track) - 1 do
    local item = reaper.GetTrackMediaItem(track, i)
    local take = reaper.GetActiveTake(item)
    local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
    local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
    if take and reaper.TakeIsMIDI(take) and pos <= ts + EPS and pos + len >= te - EPS then
      return take
    end
  end
end

function M.resolve()
  local warnings = {}
  local targets = {}
  local ts, te = time_selection()
  local ts_qn = ts and { reaper.TimeMap2_timeToQN(0, ts), reaper.TimeMap2_timeToQN(0, te) } or nil

  local editor = reaper.MIDIEditor_GetActive()
  local editor_take = editor and reaper.MIDIEditor_GetTake(editor)
  if M.in_midi_editor() and editor_take and reaper.ValidatePtr2(0, editor_take, "MediaItem_Take*") then
    local target, err = editor_target(editor_take, ts_qn, warnings)
    if not target then
      return nil, err
    end
    targets[1] = target
  else
    local takes = {}
    for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
      local take = reaper.GetActiveTake(reaper.GetSelectedMediaItem(0, i))
      if take and reaper.TakeIsMIDI(take) then
        takes[#takes + 1] = take
      end
    end
    for _, take in ipairs(takes) do
      targets[#targets + 1] = arrange_target(take, ts_qn, warnings)
    end
    if #targets == 0 then
      for _, take in ipairs(takes) do
        targets[#targets + 1] = arrange_target(take, nil, warnings)
      end
    end
    if #targets == 0 then
      local track = reaper.GetSelectedTrack(0, 0)
      local existing = ts and track and midi_take_covering(track, ts, te)
      if existing then
        targets[1] = arrange_target(existing, ts_qn, warnings)
      elseif ts and track then
        targets[1] = { create = { track = track, ts = ts, te = te }, mode = "generate", start_qn = ts_qn[1], end_qn = ts_qn[2] }
      elseif reaper.CountSelectedMediaItems(0) > 0 then
        return nil, "Nothing to work on: the selected items aren't MIDI."
      else
        return nil, "Select a MIDI item, open one in the MIDI editor, or select a track and make a time selection."
      end
    end
  end

  local pooled = false
  for _, t in ipairs(targets) do
    if t.take and M.is_pooled(reaper.GetMediaItemTake_Item(t.take)) then
      pooled = true
    end
  end

  local mode = targets[1].mode
  for _, t in ipairs(targets) do
    if t.mode ~= mode then
      mode = "mixed"
    end
  end
  return { targets = targets, mode = mode, warnings = warnings, pooled = pooled }
end

local function count_selected_notes(take)
  local count, i = 0, reaper.MIDI_EnumSelNotes(take, -1)
  while i >= 0 do
    count = count + 1
    i = reaper.MIDI_EnumSelNotes(take, i)
  end
  return count
end

function M.context_signature()
  local ts, te = reaper.GetSet_LoopTimeRange2(0, false, false, 0, 0, false)
  local parts = { string.format("%.6f:%.6f", ts, te), tostring(reaper.GetSelectedTrack(0, 0)) }
  local editor = reaper.MIDIEditor_GetActive()
  local take = editor and reaper.MIDIEditor_GetTake(editor)
  if M.in_midi_editor() and take and reaper.ValidatePtr2(0, take, "MediaItem_Take*") then
    parts[#parts + 1] = tostring(take)
    parts[#parts + 1] = tostring(count_selected_notes(take) > 0)
  end
  for i = 0, reaper.CountSelectedMediaItems(0) - 1 do
    parts[#parts + 1] = tostring(reaper.GetSelectedMediaItem(0, i))
  end
  return table.concat(parts, "|")
end

function M.ensure_item(t)
  if t.take and reaper.ValidatePtr2(0, t.take, "MediaItem_Take*") then
    return t.take
  end
  if not t.create then
    return nil
  end
  local item = reaper.CreateNewMIDIItemInProj(t.create.track, t.create.ts, t.create.te, false)
  t.take = item and reaper.GetActiveTake(item)
  t.created = t.take ~= nil
  return t.take
end

function M.discard_created(resolved)
  for _, t in ipairs(resolved.targets) do
    if t.created and t.take and reaper.ValidatePtr2(0, t.take, "MediaItem_Take*") then
      local item = reaper.GetMediaItemTake_Item(t.take)
      reaper.DeleteTrackMediaItem(reaper.GetMediaItem_Track(item), item)
    end
    if t.create then
      t.take, t.created = nil, false
    end
  end
end

function M.grid_ctx(take)
  local grid, swing = reaper.MIDI_GetGrid(take)
  return grid, swing
end

local function delete_range(take, lo, hi)
  local _, count = reaper.MIDI_CountEvts(take)
  for i = count - 1, 0, -1 do
    local _, _, _, sp = reaper.MIDI_GetNote(take, i)
    local qn = reaper.MIDI_GetProjQNFromPPQPos(take, sp)
    if qn >= lo - EPS and qn < hi - EPS then
      reaper.MIDI_DeleteNote(take, i)
    end
  end
end

function M.write_target(s, t)
  local take = M.ensure_item(t)
  if not take then
    return
  end
  if t.mode == "repitch" then
    for _, c in ipairs(core.repitch(s, t)) do
      reaper.MIDI_SetNote(take, c.idx, nil, c.muted, nil, nil, nil, c.pitch, c.vel, true)
    end
  else
    local grid, swing = M.grid_ctx(take)
    local notes = core.generate(s, { start_qn = t.start_qn, end_qn = t.end_qn, grid = grid, swing = swing })
    delete_range(take, t.start_qn, t.end_qn)
    reaper.MIDI_SelectAll(take, false)
    for _, n in ipairs(notes) do
      local sp = reaper.MIDI_GetPPQPosFromProjQN(take, n.start_qn)
      local ep = reaper.MIDI_GetPPQPosFromProjQN(take, n.end_qn)
      reaper.MIDI_InsertNote(take, false, false, sp, ep, 0, n.pitch, n.vel, true)
    end
  end
  reaper.MIDI_Sort(take)
end

function M.write_all(s, resolved)
  reaper.PreventUIRefresh(1)
  for _, t in ipairs(resolved.targets) do
    M.write_target(s, t)
  end
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
end

function M.snapshot(resolved)
  local snap = { restored = false, takes = {} }
  for _, t in ipairs(resolved.targets) do
    if t.take then
      local _, buf = reaper.MIDI_GetAllEvts(t.take)
      snap.takes[#snap.takes + 1] = { take = t.take, buf = buf }
    end
  end
  return snap
end

function M.restore(snap)
  for _, entry in ipairs(snap.takes) do
    if reaper.ValidatePtr2(0, entry.take, "MediaItem_Take*") then
      reaper.MIDI_SetAllEvts(entry.take, entry.buf)
    end
  end
end

function M.confirm_pooled(resolved)
  if not resolved.pooled then
    return true
  end
  local answer = reaper.MB(
    "This MIDI item is pooled, so changing it changes every copy in the pool.\n\nContinue anyway?",
    "ReaRMG",
    1
  )
  return answer == 1
end

function M.undo_label(resolved)
  if resolved.mode == "repitch" then
    return "ReaRMG: re-pitch notes"
  end
  return "ReaRMG: generate notes"
end

function M.apply(s, resolved)
  reaper.Undo_BeginBlock2(0)
  M.write_all(s, resolved)
  reaper.Undo_EndBlock2(0, M.undo_label(resolved), -1)
end

function M.run_headless(s)
  local resolved, err = M.resolve()
  if not resolved then
    reaper.MB(err, "ReaRMG", 0)
    return false
  end
  if not M.confirm_pooled(resolved) then
    return false
  end
  M.apply(s, resolved)
  return true
end

function M.entropy()
  return reaper.time_precise() * 1000003 + os.time()
end

return M
