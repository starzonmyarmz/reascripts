local fake = require("fake_reaper")
local settings = require("rearmg_settings")

local function load_io(opts)
  _G.reaper = fake.new(opts)
  package.loaded["rearmg_reaper_io"] = nil
  return require("rearmg_reaper_io")
end

local function defaults(over)
  return settings.sanitize(settings.merge(settings.DEFAULTS, over))
end

test("arrange view with a track and time selection but no item creates one", function()
  local rio = load_io({ ts = { 4, 12 }, track = "track" })
  local s = defaults({ seed = 3 })
  ok(rio.run_headless(s))
  eq(#fake.state.items, 1)
  local take = fake.state.items[1].take
  ok(#take.notes > 0)
  eq(fake.state.undo[1].desc, "ReaRMG: generate notes")
end)

test("re-rolling a track and time selection again rewrites the item it made", function()
  local rio = load_io({ ts = { 4, 12 }, track = "track" })
  ok(rio.run_headless(defaults({ seed = 3 })))
  local first = #fake.state.items[1].take.notes
  ok(rio.run_headless(defaults({ seed = 3 })))
  eq(#fake.state.items, 1, "no second item stacked on the first")
  eq(#fake.state.items[1].take.notes, first, "notes were replaced, not added")
end)

test("a selected item outside the time selection gets the notes, not the item under it", function()
  local rio = load_io({ ts = { 0, 8 }, track = "track" })
  local _, old = fake.add_item(0, 8, {}, { selected = false })
  local _, new = fake.add_item(16, 4, {})
  ok(rio.run_headless(defaults({ seed = 2 })))
  eq(#old.notes, 0, "the old item is left alone")
  ok(#new.notes > 0, "the new item is filled")
  for _, n in ipairs(new.notes) do
    ok(n.sp >= 0 and n.ep <= 4 * 960 + 1e-6, "notes span the whole new item")
  end
end)

test("nothing selected fails with a message, not a Lua error", function()
  local rio = load_io({})
  ok(not rio.run_headless(defaults()))
  ok(fake.state.messages[1]:match("Select a MIDI item"))
end)

test("MIDI editor with selected notes re-pitches only those, in the editor's key", function()
  local rio = load_io({ section = 32060, key = { root = 2, scale = "102034050607" } })
  local _, take = fake.add_item(0, 8, {
    { s = 0, e = 1, p = 30, sel = true },
    { s = 1, e = 2, p = 30, sel = true },
    { s = 2, e = 3, p = 30, sel = false },
  })
  fake.open_editor(take)
  local s = defaults({ seed = 9, root = 7, scale = "minor" })
  rio.apply_editor_key(s)
  eq(s.root, 2, "key snap wins over the saved key")
  eq(s.scale, "major")
  local resolved = rio.resolve()
  eq(resolved.mode, "repitch")
  eq(#resolved.targets[1].notes, 2)
  rio.apply(s, resolved)
  eq(#take.notes, 3)
  eq(take.notes[3].pitch, 30, "unselected note untouched")
  ok(take.notes[1].pitch ~= 30 and take.notes[2].pitch ~= 30)
end)

test("without key snap the saved key stays", function()
  local rio = load_io({ section = 32060 })
  local _, take = fake.add_item(0, 8, {})
  fake.open_editor(take)
  local s = defaults({ root = 7, scale = "dorian" })
  rio.apply_editor_key(s)
  eq(s.root, 7)
  eq(s.scale, "dorian")
end)

test("generate replaces notes in the time selection and keeps the rest", function()
  local rio = load_io({ section = 32060, ts = { 2, 6 } })
  local _, take = fake.add_item(0, 8, {
    { s = 0, e = 1, p = 20 },
    { s = 3, e = 4, p = 21 },
    { s = 7, e = 8, p = 22 },
  })
  fake.open_editor(take)
  local s = defaults({ seed = 5, rest = 0 })
  local resolved = rio.resolve()
  eq(resolved.mode, "generate")
  rio.apply(s, resolved)
  local kept = {}
  for _, n in ipairs(take.notes) do
    local qn = n.sp / 960
    if n.pitch == 20 or n.pitch == 22 then
      kept[#kept + 1] = n.pitch
    end
    ok(n.pitch ~= 21, "old note in range removed")
    if n.pitch ~= 20 and n.pitch ~= 22 then
      ok(qn >= 2 - 1e-9 and n.ep / 960 <= 6 + 1e-9, "new note inside the time selection")
    end
  end
  eq(#kept, 2)
end)

test("preview restores the snapshot so re-rolls replace rather than stack", function()
  local rio = load_io({ section = 32060, ts = { 0, 8 } })
  local _, take = fake.add_item(0, 8, {})
  fake.open_editor(take)
  local s = defaults({ seed = 1 })
  local resolved = rio.resolve()
  local snap = rio.snapshot(resolved)
  rio.write_all(s, resolved)
  local first = #take.notes
  for seed = 2, 6 do
    s.seed = seed
    rio.restore(snap)
    rio.write_all(s, resolved)
  end
  s.seed = 1
  rio.restore(snap)
  rio.write_all(s, resolved)
  eq(#take.notes, first)
  rio.restore(snap)
  eq(#take.notes, 0)
end)

test("discarding a preview-created item removes it", function()
  local rio = load_io({ ts = { 0, 4 }, track = "track" })
  local s = defaults()
  local resolved = rio.resolve()
  rio.ensure_item(resolved.targets[1])
  eq(#fake.state.items, 1)
  rio.discard_created(resolved)
  eq(#fake.state.items, 0)
  rio.apply(s, resolved)
  eq(#fake.state.items, 1, "apply creates the item inside the undo block")
end)

test("pooled items ask first and cancel cleanly", function()
  local rio = load_io({ mb_answer = 2 })
  local chunk = "<ITEM\n<SOURCE MIDI\nPOOLEDEVTS {ABC}\n>\n>"
  local _, take = fake.add_item(0, 4, { { s = 0, e = 1, p = 60 } }, { chunk = chunk })
  fake.add_item(8, 4, { { s = 8, e = 9, p = 60 } }, { chunk = chunk, selected = false })
  ok(not rio.run_headless(defaults({ seed = 2 })))
  ok(fake.state.messages[1]:match("pooled"))
  eq(take.notes[1].pitch, 60)
end)

test("arrange view always generates, even when notes are selected", function()
  local rio = load_io({})
  fake.add_item(0, 4, { { s = 0, e = 1, p = 1, sel = true }, { s = 1, e = 2, p = 1, sel = true } })
  eq(rio.resolve().mode, "generate")
end)

local function starts(take)
  local out = {}
  for _, n in ipairs(take.notes) do
    out[#out + 1] = n.sp
  end
  return table.concat(out, ",")
end

test("re-rolling an item keeps generating new rhythms", function()
  for _, section in ipairs({ 0, 32060 }) do
    local rio = load_io({ section = section })
    local _, take = fake.add_item(0, 8, { { s = 0, e = 1, p = 60 } })
    if section == 32060 then
      fake.open_editor(take)
    end
    local seen = {}
    for seed = 1, 4 do
      local resolved = rio.resolve()
      eq(resolved.mode, "generate", "section " .. section .. ", run " .. seed)
      rio.apply(defaults({ seed = seed }), resolved)
      seen[starts(take)] = true
    end
    local distinct = 0
    for _ in pairs(seen) do
      distinct = distinct + 1
    end
    ok(distinct >= 3, "rhythms should differ across re-rolls")
  end
end)

test("context signature changes with the selection but not with our own preview", function()
  local rio = load_io({ section = 32060, ts = { 0, 8 } })
  local _, take = fake.add_item(0, 8, { { s = 0, e = 1, p = 60 } })
  fake.open_editor(take)
  local s = defaults({ seed = 1 })
  local resolved = rio.resolve()
  local snap = rio.snapshot(resolved)
  rio.write_all(s, resolved)
  local sig = rio.context_signature()
  s.seed = 2
  rio.restore(snap)
  rio.write_all(s, resolved)
  eq(rio.context_signature(), sig, "re-rolling must not look like a new selection")
  take.notes[1].sel = true
  ok(rio.context_signature() ~= sig, "selecting notes is a new context")
  take.notes[1].sel = false
  fake.state.ts = { 2, 6 }
  ok(rio.context_signature() ~= sig, "a new time selection is a new context")
end)

test("settings persist through ExtState", function()
  load_io({})
  local s = defaults({ seed = 77, root = 5 })
  settings.save_last(s)
  local back = settings.load_last()
  eq(back.seed, 77)
  eq(back.root, 5)
  settings.save_preset("Mine", s)
  eq(settings.preset_names()[1], "Mine")
  eq(settings.load_preset("Mine").root, 5)
  settings.delete_preset("Mine")
  eq(#settings.preset_names(), 0)
end)
