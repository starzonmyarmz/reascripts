local F = {}

local PPQ = 960
local SEC_PER_QN = 0.5

function F.new(opts)
  opts = opts or {}
  local state = {
    section = opts.section or 0,
    ts = opts.ts or { 0, 0 },
    items = {},
    selected_track = opts.track,
    editor = nil,
    undo = {},
    ext = {},
    messages = {},
  }

  local r = {}

  function F.add_item(pos_qn, len_qn, notes, o)
    o = o or {}
    local take = { notes = {}, grid = o.grid or 0.25, swing = o.swing or 0, start_qn = pos_qn }
    local item = { pos = pos_qn * SEC_PER_QN, len = len_qn * SEC_PER_QN, take = take, selected = o.selected ~= false, chunk = o.chunk or "<ITEM\n>", track = o.track or "track" }
    take.item = item
    for _, n in ipairs(notes or {}) do
      take.notes[#take.notes + 1] = {
        sel = n.sel or false,
        muted = false,
        sp = (n.s - pos_qn) * PPQ,
        ep = (n.e - pos_qn) * PPQ,
        chan = 0,
        pitch = n.p or 60,
        vel = n.v or 100,
      }
    end
    state.items[#state.items + 1] = item
    return item, take
  end

  function F.open_editor(take)
    state.editor = { take = take, key = opts.key }
  end

  F.state = state

  r.get_action_context = function()
    return false, "", state.section, 0
  end
  r.MIDIEditor_GetActive = function()
    return state.editor
  end
  r.MIDIEditor_GetTake = function(e)
    return e.take
  end
  r.MIDIEditor_GetSetting_int = function(e, k)
    local key = e.key
    if k == "scale_enabled" then
      return key and 1 or 0
    end
    if k == "scale_root" then
      return key and key.root or 0
    end
    return 0
  end
  r.MIDIEditor_GetSetting_str = function(e, k)
    return true, e.key and e.key.scale or ""
  end
  r.GetSet_LoopTimeRange2 = function()
    return state.ts[1] * SEC_PER_QN, state.ts[2] * SEC_PER_QN
  end
  r.TimeMap2_timeToQN = function(_, t)
    return t / SEC_PER_QN
  end
  r.ValidatePtr2 = function(_, take)
    for _, item in ipairs(state.items) do
      if item.take == take then
        return true
      end
    end
    return false
  end
  r.GetMediaItemTake_Item = function(take)
    return take.item
  end
  r.GetMediaItemInfo_Value = function(item, k)
    if k == "D_POSITION" then
      return item.pos
    end
    if k == "D_LENGTH" then
      return item.len
    end
    return 0
  end
  r.MIDI_GetPPQPosFromProjQN = function(take, qn)
    return (qn - take.start_qn) * PPQ
  end
  r.MIDI_GetProjQNFromPPQPos = function(take, ppq)
    return take.start_qn + ppq / PPQ
  end
  r.MIDI_CountEvts = function(take)
    return 1, #take.notes, 0, 0
  end
  r.MIDI_GetNote = function(take, i)
    local n = take.notes[i + 1]
    return true, n.sel, n.muted, n.sp, n.ep, n.chan, n.pitch, n.vel
  end
  r.MIDI_SetNote = function(take, i, sel, muted, sp, ep, chan, pitch, vel)
    local n = take.notes[i + 1]
    if sel ~= nil then n.sel = sel end
    if muted ~= nil then n.muted = muted end
    if sp then n.sp = sp end
    if ep then n.ep = ep end
    if chan then n.chan = chan end
    if pitch then n.pitch = pitch end
    if vel then n.vel = vel end
    return true
  end
  r.MIDI_DeleteNote = function(take, i)
    table.remove(take.notes, i + 1)
    return true
  end
  r.MIDI_InsertNote = function(take, sel, muted, sp, ep, chan, pitch, vel)
    take.notes[#take.notes + 1] = { sel = sel, muted = muted, sp = sp, ep = ep, chan = chan, pitch = pitch, vel = vel }
    return true
  end
  r.MIDI_SelectAll = function(take, sel)
    for _, n in ipairs(take.notes) do
      n.sel = sel
    end
  end
  r.MIDI_Sort = function(take)
    table.sort(take.notes, function(a, b)
      if a.sp ~= b.sp then
        return a.sp < b.sp
      end
      return a.pitch < b.pitch
    end)
  end
  r.MIDI_EnumSelNotes = function(take, after)
    for i = after + 2, #take.notes do
      if take.notes[i].sel then
        return i - 1
      end
    end
    return -1
  end
  r.MIDI_GetGrid = function(take)
    return take.grid, take.swing, 0
  end
  r.MIDI_GetAllEvts = function(take)
    local copy = {}
    for i, n in ipairs(take.notes) do
      copy[i] = { sel = n.sel, muted = n.muted, sp = n.sp, ep = n.ep, chan = n.chan, pitch = n.pitch, vel = n.vel }
    end
    return true, copy
  end
  r.MIDI_SetAllEvts = function(take, buf)
    take.notes = {}
    for i, n in ipairs(buf) do
      take.notes[i] = { sel = n.sel, muted = n.muted, sp = n.sp, ep = n.ep, chan = n.chan, pitch = n.pitch, vel = n.vel }
    end
    return true
  end
  r.GetItemStateChunk = function(item)
    return true, item.chunk
  end
  r.CountMediaItems = function()
    return #state.items
  end
  r.GetMediaItem = function(_, i)
    return state.items[i + 1]
  end
  local function track_items(track)
    local out = {}
    for _, item in ipairs(state.items) do
      if item.track == track then
        out[#out + 1] = item
      end
    end
    return out
  end
  r.CountTrackMediaItems = function(track)
    return #track_items(track)
  end
  r.GetTrackMediaItem = function(track, i)
    return track_items(track)[i + 1]
  end
  r.GetActiveTake = function(item)
    return item.take
  end
  r.TakeIsMIDI = function()
    return true
  end
  local function selected_items()
    local out = {}
    for _, item in ipairs(state.items) do
      if item.selected then
        out[#out + 1] = item
      end
    end
    return out
  end
  r.CountSelectedMediaItems = function()
    return #selected_items()
  end
  r.GetSelectedMediaItem = function(_, i)
    return selected_items()[i + 1]
  end
  r.GetSelectedTrack = function()
    return state.selected_track
  end
  r.CreateNewMIDIItemInProj = function(track, t0, t1)
    local item = F.add_item(t0 / SEC_PER_QN, (t1 - t0) / SEC_PER_QN, {}, { track = track, selected = false })
    return item
  end
  r.GetMediaItem_Track = function(item)
    return item.track
  end
  r.DeleteTrackMediaItem = function(_, item)
    for i, it in ipairs(state.items) do
      if it == item then
        table.remove(state.items, i)
        return true
      end
    end
    return false
  end
  r.PreventUIRefresh = function() end
  r.UpdateArrange = function() end
  r.Undo_BeginBlock2 = function()
    state.undo[#state.undo + 1] = { open = true }
  end
  r.Undo_EndBlock2 = function(_, desc)
    local u = state.undo[#state.undo]
    u.open, u.desc = false, desc
  end
  r.MB = function(msg)
    state.messages[#state.messages + 1] = msg
    return opts.mb_answer or 1
  end
  r.GetExtState = function(sec, k)
    return state.ext[sec .. "/" .. k] or ""
  end
  r.SetExtState = function(sec, k, v)
    state.ext[sec .. "/" .. k] = v
  end
  r.DeleteExtState = function(sec, k)
    state.ext[sec .. "/" .. k] = nil
  end
  r.time_precise = function()
    return 1234.5
  end

  return r
end

return F
