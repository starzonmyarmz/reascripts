-- @description Stockpot (experimental): master to a reference with stock plugins
-- @author Daniel Marino
-- @version 0.3.0
-- @changelog
--   Added:
--
--   - ReaRMG, the random MIDI generator, moved here from its own repository, which is gone. Install it from ReaScripts and remove the old repository. Your settings carry over, but assign your shortcuts again.
--   - Stockpot (experimental) masters a song toward a reference track: it matches the tone with ReaEQ and the loudness with ReaLimit, in one FX container on the master. Aim for one song or a folder of songs. A report explains every EQ move, what it couldn't reach, and checks for clipping, phase problems, DC offset and lossy references. Compare Original and Stockpot level-matched, so louder doesn't win.
--   - Render selected takes to MP3 opens the macOS folder browser to pick where the files go, without needing js_ReaScriptAPI, so ⌘D for the Desktop works.
--
--   Fixed:
--
--   - ReaPack's History tab shows release notes as plain text, without stray ### and  marks.
--
-- @link https://github.com/starzonmyarmz/reascripts/blob/main/docs/stockpot.md
-- @about
--   # Stockpot (experimental)
--
--   Experimental: it works, but its results and controls may still change
--   a lot between versions. Check what it does by ear.
--
--   Masters your song toward a reference track you love, using only
--   REAPER's stock plugins. It builds a real ReaEQ and ReaLimit chain on
--   the master, in one FX container, and explains every move it made.
--
--   Pick a reference, press Master, compare.
--   Needs REAPER 7.06 or newer and nothing else.
-- @provides
--   [main] .
--   lib/stockpot_analysis.lua
--   lib/stockpot_dsp.lua
--   lib/stockpot_engine.lua
--   lib/stockpot_eqfit.lua
--   lib/stockpot_params.lua
--   lib/stockpot_plan.lua
--   lib/stockpot_reaper_io.lua
--   lib/stockpot_report.lua
--   lib/stockpot_settings.lua
--   lib/stockpot_ui.lua

local dir = debug.getinfo(1, "S").source:match("@?(.*[/\\])")
package.path = dir .. "lib/?.lua;" .. package.path

local engine = require("stockpot_engine")
local rio = require("stockpot_reaper_io")
local settings = require("stockpot_settings")
local ui = require("stockpot_ui")

local C = ui.C

local function read_version()
  local file = io.open(dir .. "Stockpot.lua", "r")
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
local MAIN_H = 44
local WIN_W, WIN_H = 380, 680
local CLOSE_SIZE = 26
local KNOB_COLUMNS = 3
local KNOB_MIN_R, KNOB_MAX_R = 12, 22
local SMALL_LINE_H = 16
local LABEL_GAP = 10
local KEY_ESC, KEY_A, KEY_A_UPPER, KEY_SPACE = 27, 97, 65, 32
local CMD_PLAY_STOP = 40044
local UNDO_KEYS = ui.IS_MAC and "Cmd+Z" or "Ctrl+Z"

local s = settings.load()
local cache = {}
local job, progress, status
local result
local err
local ab = "stockpot"
local match_db = tonumber(select(2, reaper.GetProjExtState(0, settings.SECTION, "match_db"))) or 0
local finished = false
local close_requested = false
local last_redraw_sig
local knob_state = {}
local song_count = {}

local dock, win_x, win_y = settings.load_window()
ui.set_accent(settings.load_global("accent", "amber"))

local function file_name(path)
  return path:match("([^/\\]+)$") or path
end

local function folder_of(path)
  return path:match("^(.*)[/\\][^/\\]+$") or path
end

local function parts()
  return rio.parts(rio.master())
end

local function set_ab(mode)
  local p = parts()
  if not p then
    ab = "stockpot"
    return
  end
  ab = mode
  rio.set_ab(rio.master(), p, mode == "original" and "original" or "stockpot_matched", match_db)
end

local function end_compare()
  local p = parts()
  if p then
    rio.set_ab(rio.master(), p, "stockpot", 0)
  end
  ab = "stockpot"
end

local function start_job()
  if job then
    return
  end
  end_compare()
  settings.save(s)
  err, status, progress = nil, "Starting", 0
  job = coroutine.create(engine.run)
end

local function step_job()
  if not job then
    return
  end
  local ok, a, b = coroutine.resume(job, s, cache)
  if not ok then
    job, err = nil, tostring(a)
    return
  end
  if coroutine.status(job) == "dead" then
    job, progress, status = nil, nil, nil
    if a then
      result = a
      match_db = a.match_db
      reaper.SetProjExtState(0, settings.SECTION, "match_db", tostring(match_db))
    else
      err = b
    end
    return
  end
  progress, status = a, b
end

local function cancel_job()
  if job then
    engine.canceled = true
    step_job()
    if job then
      step_job()
    end
  end
end

local function save_window()
  local d, x, y = gfx.dock(-1, 0, 0, 0, 0)
  if d then
    settings.save_window(d, x or 0, y or 0)
  end
end

local function finish()
  if finished then
    return
  end
  finished = true
  cancel_job()
  end_compare()
  settings.save(s)
  save_window()
  gfx.quit()
end

reaper.atexit(finish)

local function pick_reference()
  local ok, path = reaper.GetUserFileNameForRead(s.reference, "Choose a reference track (WAV or FLAC is best)", "wav")
  if ok and path ~= "" then
    s.reference, s.source = path, "file"
    settings.save(s)
  end
end

local function pick_folder()
  local start = s.folder ~= "" and (s.folder .. "/") or ""
  local ok, path = reaper.GetUserFileNameForRead(start, "Choose any song in the folder of songs to aim for", "wav")
  if ok and path ~= "" then
    s.folder, s.source = folder_of(path), "folder"
    settings.save(s)
  end
end

local function field_label(text, x, y)
  local _, th = ui.measure(text, "label")
  ui.text(text, x, y + (ROW_H - th) / 2, "label", C.dim)
end

local function field_column(w)
  local label_w = 0
  for _, label in ipairs({ "Aim for", "Reference", "Songs", "Loudness" }) do
    label_w = math.max(label_w, ui.measure(label, "label"))
  end
  local x = PAD + label_w + LABEL_GAP + 4
  return x, w - PAD - x
end

local function draw_title_bar(w)
  local y = 18
  local title_w, title_h = ui.measure("Stockpot", "title")
  local title_y = y + (ROW_H - title_h) / 2
  ui.text("Stockpot", PAD, title_y, "title", C.accent)
  if VERSION then
    local _, vh = ui.measure(VERSION, "small")
    ui.text(VERSION, PAD + title_w + 8, title_y + title_h - vh - 1, "small", C.text)
  end
  if ui.close_button("close", w - PAD - CLOSE_SIZE + 6, y + (ROW_H - CLOSE_SIZE) / 2, CLOSE_SIZE, "Close. The chain stays on the master.") then
    close_requested = true
  end
  return y + ROW_H + ROW_GAP
end

local function draw_header(w)
  local y = gfx.dock(-1) & 1 == 1 and draw_title_bar(w) or PAD
  if err then
    y = y + ui.text_wrapped(err, PAD, y, w - 2 * PAD, "small", C.error, SMALL_LINE_H) + ROW_GAP
  end
  return y
end

local function loudness_name(id)
  for _, l in ipairs(settings.LOUDNESS) do
    if l.id == id then
      return l.name
    end
  end
  return id
end

local function draw_fields(y, w)
  local fx, fw = field_column(w)
  local folder = s.source == "folder"

  field_label("Aim for", PAD, y)
  if ui.dropdown("source", fx, y, fw, ROW_H, folder and "A folder of songs" or "A reference track", "What Stockpot steers your master toward: one song, or the average of a folder of songs.") then
    local choice = ui.menu({
      { label = "A reference track", checked = not folder, value = "file" },
      { label = "A folder of songs", checked = folder, value = "folder" },
    }, fx, y + ROW_H)
    if choice then
      s.source = choice.value
    end
  end
  y = y + ROW_H + ROW_GAP

  if folder then
    field_label("Songs", PAD, y)
    if song_count.folder ~= s.folder then
      song_count.folder, song_count.n = s.folder, s.folder ~= "" and #engine.folder_songs(s.folder) or 0
    end
    local label = s.folder ~= "" and (file_name(s.folder) .. " (" .. song_count.n .. " songs)") or "Choose a folder..."
    if ui.button("folder", fx, y, fw, ROW_H, label, { align = "left", hint = "Pick any song inside the folder. Stockpot averages up to 20 of them into a target." }) then
      pick_folder()
    end
  else
    field_label("Reference", PAD, y)
    local label = s.reference ~= "" and file_name(s.reference) or "Choose a file..."
    if ui.button("reference", fx, y, fw, ROW_H, label, { align = "left", hint = "A finished song you'd like yours to sound like. Use a WAV or FLAC, not a streaming rip." }) then
      pick_reference()
    end
  end
  y = y + ROW_H + ROW_GAP

  field_label("Loudness", PAD, y)
  if ui.dropdown("loudness", fx, y, fw, ROW_H, loudness_name(s.loudness), "How loud the loudest 30 seconds should end up.") then
    local items = {}
    for _, l in ipairs(settings.LOUDNESS) do
      items[#items + 1] = { label = l.name, checked = s.loudness == l.id, value = l.id }
    end
    local choice = ui.menu(items, fx, y + ROW_H)
    if choice then
      s.loudness = choice.value
    end
  end
  return y + ROW_H + SECTION_GAP
end

local function clamp(v, lo, hi)
  return math.max(lo, math.min(hi, v))
end

local function knobs()
  return {
    {
      id = "eq_cap",
      label = "EQ limit",
      value = s.eq_cap,
      lo = 1,
      hi = 8,
      default = settings.DEFAULTS.eq_cap,
      hint = "EQ limit: the most any one EQ move may boost or cut. Anything bigger is a mix problem, and the report says so.",
      format = function(v)
        return "±" .. v .. " dB"
      end,
      set = function(v)
        s.eq_cap = v
      end,
    },
    {
      id = "max_gr",
      label = "Limiting",
      value = s.max_gr,
      lo = 0,
      hi = 8,
      default = settings.DEFAULTS.max_gr,
      hint = "Limiting: the most the limiter may squash the loudest peak. More gets louder but flatter.",
      format = function(v)
        return v .. " dB"
      end,
      set = function(v)
        s.max_gr = v
      end,
    },
    {
      id = "ceiling",
      label = "Ceiling",
      value = s.ceiling10,
      lo = -30,
      hi = -1,
      default = settings.DEFAULTS.ceiling10,
      hint = "Ceiling: the highest true peak allowed. -1 dBTP leaves room for MP3 and AAC encoding.",
      format = function(v)
        return string.format("%.1f dBTP", v / 10)
      end,
      set = function(v)
        s.ceiling10 = v
      end,
    },
  }
end

local function draw_knobs(y, w)
  local list = knobs()
  local cell = (w - 2 * PAD) / KNOB_COLUMNS
  local radius = clamp(math.floor(cell / 2) - 16, KNOB_MIN_R, KNOB_MAX_R)
  for i, k in ipairs(list) do
    knob_state[k.id] = knob_state[k.id] or {}
    k.state, k.radius = knob_state[k.id], radius
    local v = ui.knob(k.id, PAD + (i - 1) * cell, y, cell, k)
    if not job then
      k.set(v)
    end
  end
  return y + ui.knob_height(radius) + SECTION_GAP
end

local function draw_main(y, w)
  local bw = w - 2 * PAD
  if job then
    ui.rrect(PAD, y, bw, MAIN_H, 7, C.frame)
    ui.rrect(PAD, y, math.max(14, bw * (progress or 0)), MAIN_H, 7, C.accent_lo)
    local text = (status or "Working") .. "..."
    local _, th = ui.measure(text, "button")
    ui.text(ui.fit(text, "button", bw - 20), PAD, y + (MAIN_H - th) / 2, "button", C.text, "center", bw)
    ui.hover_hint(PAD, y, bw, MAIN_H, "Working. Esc cancels.")
    return y + MAIN_H + SECTION_GAP
  end
  local label = s.source == "folder" and "Master to these songs" or "Master to reference"
  if ui.button("master", PAD, y, bw, MAIN_H, label, {
    font = "button",
    bg = C.accent,
    bg_hover = C.accent_hi,
    bg_active = C.accent_lo,
    color = C.on_accent,
    radius = 7,
    hint = "Render, analyze, and build the Stockpot chain on the master. " .. UNDO_KEYS .. " undoes it.",
  }) then
    start_job()
  end
  return y + MAIN_H + SECTION_GAP
end

local function draw_ab(y, w)
  if job or not parts() then
    return y
  end
  local half = (w - 2 * PAD - 6) / 2
  local function seg(id, x, label, mode, hint)
    local on = ab == mode
    if ui.button(id, x, y, half, ROW_H, label, {
      bg = on and C.accent or C.frame,
      bg_hover = on and C.accent_hi or C.frame_hi,
      bg_active = on and C.accent_lo or C.frame_active,
      color = on and C.on_accent or C.text,
      hint = hint,
    }) then
      set_ab(mode)
    end
  end
  local matched = string.format("Level-matched: Stockpot plays %.1f dB quieter while you compare, so louder doesn't win. Shortcut: A.", match_db)
  seg("ab_original", PAD, "Original", "original", "Hear the mix without Stockpot's EQ and limiter. " .. matched)
  seg("ab_stockpot", PAD + half + 6, "Stockpot", "stockpot", "Hear Stockpot's master. " .. matched)
  return y + ROW_H + SECTION_GAP
end

local function draw_report(y, w)
  if not result then
    return y
  end
  local r = result.report
  local col = (w - 2 * PAD) / 3
  ui.text("Before", PAD + col, y, "label", C.dim, "right", col - 8)
  ui.text("After", PAD + 2 * col, y, "label", C.dim, "right", col)
  y = y + SMALL_LINE_H + 4
  for _, row in ipairs(r.numbers) do
    ui.text(row.label, PAD, y, "small", C.dim)
    ui.text(row.before, PAD + col, y, "small", C.text, "right", col - 8)
    ui.text(row.after, PAD + 2 * col, y, "small", C.accent, "right", col)
    y = y + SMALL_LINE_H + 2
  end
  y = y + ROW_GAP
  for _, sec in ipairs(r.sections) do
    ui.text(sec.title, PAD, y, "label", C.accent)
    y = y + SMALL_LINE_H + 4
    for _, line in ipairs(sec.lines) do
      y = y + ui.text_wrapped("• " .. line, PAD, y, w - 2 * PAD, "small", C.text, SMALL_LINE_H) + 4
    end
    y = y + ROW_GAP
  end
  return y
end

local function panel_menu()
  local docked = gfx.dock(-1) & 1 == 1
  local items = { { label = docked and "Undock panel" or "Dock panel", action = "dock" }, { separator = true } }
  for _, a in ipairs(ui.ACCENTS) do
    items[#items + 1] = { label = "Accent: " .. a.name, checked = ui.accent == a.id, accent = a.id }
  end
  items[#items + 1] = { separator = true }
  items[#items + 1] = { label = "Remove the Stockpot chain", action = "remove" }
  local choice = ui.menu(items, ui.mouse.x, ui.mouse.y)
  if not choice then
    return
  end
  if choice.accent then
    ui.set_accent(choice.accent)
    settings.save_global("accent", choice.accent)
  elseif choice.action == "remove" then
    rio.remove_chain(rio.master())
    reaper.Undo_OnStateChange2(0, "Stockpot: remove chain")
    result, ab = nil, "stockpot"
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
  local y = draw_header(w)
  y = draw_fields(y, w)
  y = draw_knobs(y, w)
  y = draw_main(y, w)
  y = draw_ab(y, w)
  y = draw_report(y, w)

  local idle = "Right-click the panel to dock it, change its color, or remove the chain."
  ui.rect(PAD, y, w - 2 * PAD, 1, C.border)
  y = y + ROW_GAP + 2
  y = y + ui.text_wrapped(ui.hint or idle, PAD, y, w - 2 * PAD, "small", C.dim, SMALL_LINE_H)
  local content_h = y + PAD

  local max_scroll = math.max(0, content_h - ui.height())
  if ui.mouse.wheel ~= 0 and not ui.mouse.wheel_used then
    ui.scroll = ui.scroll - ui.mouse.wheel * 30
  end
  ui.scroll = math.max(0, math.min(max_scroll, ui.scroll))
  ui.end_frame()
  gfx.update()

  if ui.mouse.right_clicked and not job then
    panel_menu()
  end
end

local function frame()
  if finished then
    return
  end
  local char = gfx.getchar()
  if char < 0 then
    finish()
    return
  end

  local dragging = gfx.mouse_cap & 3 ~= 0
  local sig = table.concat({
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
    settings.encode(s),
    tostring(job),
    tostring(progress),
    tostring(status),
    tostring(result),
    tostring(err),
    ab,
  }, "|")
  if sig ~= last_redraw_sig then
    last_redraw_sig = sig
    draw_panel()
  end

  if char == KEY_ESC then
    if job then
      cancel_job()
    else
      close_requested = true
    end
  elseif char == KEY_SPACE then
    reaper.Main_OnCommand(CMD_PLAY_STOP, 0)
  elseif (char == KEY_A or char == KEY_A_UPPER) and not job and parts() then
    set_ab(ab == "original" and "stockpot" or "original")
  end

  step_job()

  if close_requested then
    finish()
    return
  end
  reaper.defer(frame)
end

if reaper.set_action_options then
  reaper.set_action_options(1)
end
gfx.ext_retina = 1
gfx.init(VERSION and "Stockpot " .. VERSION or "Stockpot", WIN_W, WIN_H, dock, win_x or 200, win_y or 200)
reaper.defer(frame)
