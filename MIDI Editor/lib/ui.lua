-- @noindex

local M = {}

local os_name = reaper.GetOS()
M.IS_MAC = (os_name:match("^OSX") or os_name:match("^macOS")) ~= nil
local FACE = M.IS_MAC and "Helvetica Neue" or "Arial"
local BOLD = string.byte("b")

M.FONTS = {
  regular = { 1, 14, 0 },
  small = { 2, 13, 0 },
  label = { 3, 12, BOLD },
  bold = { 4, 14, BOLD },
  title = { 5, 18, BOLD },
  button = { 6, 16, BOLD },
}

M.C = {
  panel = 0x1C1D21FF,
  frame = 0x2A2C32FF,
  frame_hi = 0x34373EFF,
  frame_active = 0x3D4048FF,
  border = 0x30333AFF,
  text = 0xE8E6E1FF,
  dim = 0xA3A7AFFF,
  faint = 0x5A5E66FF,
  accent = 0xF2A33AFF,
  accent_hi = 0xFFBD5CFF,
  accent_lo = 0xC98221FF,
  on_accent = 0x1C1D21FF,
  error = 0xFF7070FF,
  warn = 0xE0C060FF,
  knob_track = 0x34373EFF,
  knob_shadow = 0x00000073,
  knob_body = 0x2B2D33FF,
  knob_knurl = 0x17181BFF,
  knob_cap = 0x3B3E46FF,
  knob_shine = 0xFFFFFF26,
  knob_pointer = 0xF4F2EDFF,
}

M.ACCENTS = {
  { id = "amber", name = "Amber", base = 0xF2A33AFF, hi = 0xFFBD5CFF, lo = 0xC98221FF },
  { id = "teal", name = "Teal", base = 0x2EC4B6FF, hi = 0x5AD8CCFF, lo = 0x1F9A8FFF },
  { id = "coral", name = "Coral", base = 0xFF7A6BFF, hi = 0xFF9A8EFF, lo = 0xD85E50FF },
  { id = "violet", name = "Violet", base = 0xA98BFFFF, hi = 0xC0A9FFFF, lo = 0x8566E0FF },
  { id = "lime", name = "Lime", base = 0xA6D94AFF, hi = 0xBDE870FF, lo = 0x82B22FFF },
}

M.accent = "amber"

function M.set_accent(id)
  for _, a in ipairs(M.ACCENTS) do
    if a.id == id then
      M.C.accent, M.C.accent_hi, M.C.accent_lo = a.base, a.hi, a.lo
      M.accent = id
      return true
    end
  end
  return false
end

local KNOB_SWEEP_START = 0.75 * math.pi
local KNOB_SWEEP = 1.5 * math.pi
local KNOB_DRAG_PIXELS = 160
local KNOB_FINE_FACTOR = 5
local DOT_SPACING = 0.45
local KNOB_IMAGE = 32
local SHIFT = 8
local DOUBLE_CLICK_SECONDS = 0.35

local scale = 1
local font_scale
local prev_down = false
local prev_right = false
local last_click_id, last_click_time = nil, 0

M.mouse = { x = 0, y = 0, down = false, pressed = false, released = false, wheel = 0 }
M.active = nil
M.hint = nil
M.scroll = 0

local function S(v)
  return v * scale
end

function M.set(color)
  gfx.set(((color >> 24) & 0xFF) / 255, ((color >> 16) & 0xFF) / 255, ((color >> 8) & 0xFF) / 255, (color & 0xFF) / 255)
end

local function use_font(name)
  gfx.setfont(M.FONTS[name][1])
end

function M.begin_frame()
  scale = gfx.ext_retina and gfx.ext_retina > 0 and gfx.ext_retina or 1
  if scale ~= font_scale then
    for _, f in pairs(M.FONTS) do
      gfx.setfont(f[1], FACE, f[2] * scale, f[3])
    end
    font_scale = scale
  end
  local m = M.mouse
  m.x, m.y = gfx.mouse_x / scale, gfx.mouse_y / scale + M.scroll
  m.down = gfx.mouse_cap & 1 == 1
  m.pressed = m.down and not prev_down
  m.released = prev_down and not m.down
  prev_down = m.down
  local right = gfx.mouse_cap & 2 == 2
  m.right_clicked = prev_right and not right
  prev_right = right
  m.wheel = gfx.mouse_wheel / 120
  gfx.mouse_wheel = 0
  m.wheel_used = false
  M.hint = nil
  M.rects = {}
  gfx.clear = -1
  gfx.dest = -1
  M.set(M.C.panel)
  gfx.rect(0, 0, gfx.w, gfx.h, 1)
end

function M.hover_id()
  local s = gfx.ext_retina and gfx.ext_retina > 0 and gfx.ext_retina or 1
  local mx, my = gfx.mouse_x / s, gfx.mouse_y / s + M.scroll
  for id, r in pairs(M.rects) do
    if mx >= r.x and mx < r.x + r.w and my >= r.y and my < r.y + r.h then
      return id
    end
  end
  return ""
end

function M.end_frame()
  if M.mouse.released then
    M.active = nil
  end
end

function M.width()
  return gfx.w / scale
end

function M.height()
  return gfx.h / scale
end

local function Y(y)
  return S(y - M.scroll)
end

function M.hit(x, y, w, h)
  local m = M.mouse
  return m.x >= x and m.x < x + w and m.y >= y and m.y < y + h
end

M.rects = {}

local function press(id, x, y, w, h)
  M.rects[id] = { x = x, y = y, w = w, h = h }
  local m = M.mouse
  local hovered = M.hit(x, y, w, h)
  local double = false
  if hovered and m.pressed then
    M.active = id
    local now = reaper.time_precise()
    double = last_click_id == id and now - last_click_time < DOUBLE_CLICK_SECONDS
    last_click_id, last_click_time = id, now
  end
  local clicked = m.released and M.active == id and hovered
  return hovered, M.active == id, clicked, double
end

function M.rect(x, y, w, h, color)
  M.set(color)
  gfx.rect(S(x), Y(y), S(w), S(h), 1)
end

local function round(v)
  return math.floor(v + 0.5)
end

function M.rrect(x, y, w, h, r, color)
  M.set(color)
  local sx, sy = round(S(x)), round(Y(y))
  local sw, sh = round(S(x + w)) - sx, round(Y(y + h)) - sy
  local sr = math.min(round(S(r)), sw // 2, sh // 2)
  local right, bottom = sx + sw - 1 - sr, sy + sh - 1 - sr
  gfx.rect(sx + sr, sy, sw - 2 * sr, sh, 1)
  gfx.rect(sx, sy + sr, sw, sh - 2 * sr, 1)
  gfx.circle(sx + sr, sy + sr, sr, 1, 1)
  gfx.circle(right, sy + sr, sr, 1, 1)
  gfx.circle(sx + sr, bottom, sr, 1, 1)
  gfx.circle(right, bottom, sr, 1, 1)
end

function M.triangle(x1, y1, x2, y2, x3, y3, color)
  M.set(color)
  gfx.triangle(S(x1), Y(y1), S(x2), Y(y2), S(x3), Y(y3))
end

function M.measure(str, font)
  use_font(font or "regular")
  local w, h = gfx.measurestr(str)
  return w / scale, h / scale
end

function M.text(str, x, y, font, color, align, w)
  use_font(font or "regular")
  M.set(color or M.C.text)
  local tw = gfx.measurestr(str)
  local sx = S(x)
  if align == "center" then
    sx = S(x + (w or 0) / 2) - tw / 2
  elseif align == "right" then
    sx = S(x + (w or 0)) - tw
  end
  gfx.x, gfx.y = math.floor(sx + 0.5), math.floor(Y(y) + 0.5)
  gfx.drawstr(str)
end

function M.wrap(str, font, w)
  local lines, line = {}, ""
  for word in str:gmatch("%S+") do
    local candidate = line == "" and word or line .. " " .. word
    if line ~= "" and M.measure(candidate, font) > w then
      lines[#lines + 1] = line
      line = word
    else
      line = candidate
    end
  end
  if line ~= "" then
    lines[#lines + 1] = line
  end
  return lines
end

function M.text_wrapped(str, x, y, w, font, color, line_h)
  local lines = M.wrap(str, font, w)
  for i, line in ipairs(lines) do
    M.text(M.fit(line, font, w), x, y + (i - 1) * line_h, font, color)
  end
  return #lines * line_h
end

function M.fit(str, font, w)
  if M.measure(str, font) <= w then
    return str
  end
  while #str > 1 and M.measure(str .. "...", font) > w do
    str = str:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
  end
  return str .. "..."
end

local function dot(x, y, r)
  gfx.circle(x, y, r, 1, 1)
end

local function arc(cx, cy, r, a0, a1, thickness, color)
  if a1 - a0 < 1e-3 then
    return
  end
  M.set(color)
  local step = math.max(1, thickness * DOT_SPACING) / math.max(r, 1)
  local a = a0
  while a <= a1 do
    dot(cx + math.cos(a) * r, cy + math.sin(a) * r, thickness / 2)
    a = a + step
  end
  dot(cx + math.cos(a1) * r, cy + math.sin(a1) * r, thickness / 2)
end

local function thick_line(x1, y1, x2, y2, thickness)
  local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
  local n = math.max(1, math.ceil(len / math.max(1, thickness * DOT_SPACING)))
  for i = 0, n do
    local t = i / n
    dot(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t, thickness / 2)
  end
end

function M.hover_hint(x, y, w, h, text)
  if text and M.hit(x, y, w, h) then
    M.hint = text
  end
end

function M.button(id, x, y, w, h, label, opts)
  opts = opts or {}
  local hovered, active, clicked = press(id, x, y, w, h)
  local bg = opts.bg or M.C.frame
  if active and hovered then
    bg = opts.bg_active or M.C.frame_active
  elseif hovered then
    bg = opts.bg_hover or M.C.frame_hi
  end
  if opts.disabled then
    bg, clicked = M.C.frame, false
  end
  M.rrect(x, y, w, h, opts.radius or 5, bg)
  local font = opts.font or "regular"
  local tw, th = M.measure(label, font)
  local color = opts.disabled and M.C.faint or opts.color or M.C.text
  if opts.icon == "dice" then
    local size, gap = 16, 9
    local ix = x + (w - size - gap - tw) / 2
    M.dice(ix, y + (h - size) / 2, size, color, bg)
    M.text(label, ix + size + gap, y + (h - th) / 2, font, color)
  elseif opts.align == "left" then
    M.text(M.fit(label, font, w - 22), x + 11, y + (h - th) / 2, font, color)
  else
    M.text(label, x, y + (h - th) / 2, font, color, "center", w)
  end
  M.hover_hint(x, y, w, h, opts.hint)
  return clicked
end

function M.dice(x, y, size, color, pip_color)
  x, y = round(x), round(y)
  M.rrect(x, y, size, size, size * 0.22, color)
  M.set(pip_color)
  local pip = S(size * 0.09)
  local sx, sy, ss = round(S(x)), round(Y(y)), round(S(size)) - 1
  for _, p in ipairs({ { 0.27, 0.27 }, { 0.73, 0.27 }, { 0.5, 0.5 }, { 0.27, 0.73 }, { 0.73, 0.73 } }) do
    dot(sx + round(ss * p[1]), sy + round(ss * p[2]), pip)
  end
end

function M.close_button(id, x, y, size, hint)
  local hovered, active, clicked = press(id, x, y, size, size)
  if hovered or active then
    M.rrect(x, y, size, size, size / 2, active and M.C.frame_active or M.C.frame_hi)
  end
  M.set(hovered and M.C.text or M.C.dim)
  local inset = size * 0.34
  thick_line(S(x + inset), Y(y + inset), S(x + size - inset), Y(y + size - inset), S(1.6))
  thick_line(S(x + size - inset), Y(y + inset), S(x + inset), Y(y + size - inset), S(1.6))
  M.hover_hint(x, y, size, size, hint)
  return clicked
end

function M.dropdown(id, x, y, w, h, label, hint)
  local hovered, active, clicked = press(id, x, y, w, h)
  M.rrect(x, y, w, h, 5, (hovered or active) and M.C.frame_hi or M.C.frame)
  local _, th = M.measure(label)
  M.text(M.fit(label, "regular", w - 32), x + 11, y + (h - th) / 2, "regular", M.C.text)
  M.set(M.C.dim)
  local ax, ay = S(x + w - 15), Y(y + h / 2 - 2)
  gfx.triangle(ax - S(4), ay, ax + S(4), ay, ax, ay + S(5))
  M.hover_hint(x, y, w, h, hint)
  return clicked
end

function M.menu(items, x, y)
  local parts = {}
  for _, item in ipairs(items) do
    if item.separator then
      if #parts > 0 and parts[#parts] ~= "" then
        parts[#parts + 1] = ""
      end
    else
      local label = item.label:gsub("|", "/")
      parts[#parts + 1] = (item.disabled and "#" or "") .. (item.checked and "!" or "") .. label
    end
  end
  if parts[#parts] == "" then
    parts[#parts] = nil
  end
  gfx.x, gfx.y = S(x), Y(y)
  local choice = gfx.showmenu(table.concat(parts, "|"))
  prev_down = false
  M.active = nil
  if choice <= 0 then
    return nil
  end
  local n = 0
  for _, item in ipairs(items) do
    if not item.separator then
      n = n + 1
      if n == choice then
        return item
      end
    end
  end
end

local knob_cache = {}

local function knob_art(R, ring)
  local key = R .. ":" .. ring
  if knob_cache.key == key then
    return knob_cache.half
  end
  local half = math.ceil(ring + S(10))
  local size = half * 2
  gfx.setimgdim(KNOB_IMAGE, size, size)
  gfx.dest = KNOB_IMAGE
  M.set(M.C.panel)
  gfx.rect(0, 0, size, size, 1)
  local cx, cy = half, half
  arc(cx, cy, ring, KNOB_SWEEP_START, KNOB_SWEEP_START + KNOB_SWEEP, S(3), M.C.knob_track)
  M.set(M.C.knob_shadow)
  dot(cx + S(1), cy + S(3), R + S(1))
  M.set(M.C.knob_body)
  dot(cx, cy, R)
  M.set(M.C.knob_knurl)
  for i = 0, 35 do
    local ka = i / 36 * 2 * math.pi
    local co, si = math.cos(ka), math.sin(ka)
    gfx.line(cx + co * (R - S(4)), cy + si * (R - S(4)), cx + co * (R - S(0.5)), cy + si * (R - S(0.5)), 1)
  end
  M.set(M.C.knob_cap)
  dot(cx, cy, R * 0.74)
  M.set(M.C.knob_shine)
  gfx.circle(cx, cy - S(1), R * 0.74, 0, 1)
  gfx.dest = -1
  knob_cache.key, knob_cache.half = key, half
  return half
end

function M.knob_height(r)
  local _, line_h = M.measure("Ag", "label")
  return (r + 14) * 2 + line_h * 2 + 12
end

local function travel_width(k, v)
  return k.wide and k.wide[v] or 1
end

local function to_travel(k, v)
  local t = 0
  for u = k.lo, v - 1 do
    t = t + travel_width(k, u)
  end
  return t + travel_width(k, v) / 2
end

local function travel_total(k)
  return to_travel(k, k.hi) + travel_width(k, k.hi) / 2
end

local function from_travel(k, t)
  local acc = 0
  for u = k.lo, k.hi do
    acc = acc + travel_width(k, u)
    if t < acc then
      return u
    end
  end
  return k.hi
end

function M.knob(id, x, y, w, k)
  local r = k.radius or 22
  local dial_h = (r + 14) * 2
  local _, line_h = M.measure("Ag", "label")
  local h = dial_h + line_h * 2 + 12
  local hovered, active, _, double = press(id, x, y, w, h)
  local m = M.mouse
  local v = k.value
  local total = travel_total(k)
  if active and m.pressed then
    k.state.drag = to_travel(k, v)
  end
  if active and m.down and k.state.drag then
    local pixels = gfx.mouse_cap & SHIFT == SHIFT and KNOB_DRAG_PIXELS * KNOB_FINE_FACTOR or KNOB_DRAG_PIXELS
    k.state.drag = math.max(0, math.min(total, k.state.drag - (m.y - (k.state.last_y or m.y)) * total / pixels))
    v = from_travel(k, k.state.drag)
  end
  k.state.last_y = m.down and m.y or nil
  if hovered and m.wheel ~= 0 then
    v = math.max(k.lo, math.min(k.hi, v + (m.wheel > 0 and 1 or -1)))
    m.wheel_used = true
  end
  if double then
    v = k.default
    k.state.drag = nil
  end
  M.hover_hint(x, y, w, h, k.hint and k.hint .. " Shift-drag for fine control.")

  local R = S(r)
  local ring = R + S(7)
  local half = knob_art(R, ring)
  local left, top = round(S(x + w / 2) - half), round(Y(y + dial_h / 2) - half)
  gfx.blit(KNOB_IMAGE, 1, 0, 0, 0, half * 2, half * 2, left, top, half * 2, half * 2)
  local cx, cy = left + half, top + half
  local sweep = total - (travel_width(k, k.lo) + travel_width(k, k.hi)) / 2
  local function sweep_at(u)
    return sweep > 0 and (to_travel(k, u) - travel_width(k, k.lo) / 2) / sweep or 0
  end
  local t = sweep_at(v)
  local a = KNOB_SWEEP_START + t * KNOB_SWEEP
  local hot = hovered or active
  local accent = hot and M.C.accent_hi or M.C.accent
  arc(cx, cy, ring, KNOB_SWEEP_START, a, S(3), accent)
  local dots = k.dots
  if k.steps then
    dots = {}
    for u = k.lo, k.hi do
      dots[#dots + 1] = u
    end
  end
  for _, u in ipairs(dots or {}) do
    local st = sweep_at(u)
    local sa = KNOB_SWEEP_START + st * KNOB_SWEEP
    M.set(st <= t + 1e-6 and accent or M.C.knob_track)
    dot(cx + math.cos(sa) * (ring + S(6)), cy + math.sin(sa) * (ring + S(6)), S(2))
  end
  M.set(M.C.knob_pointer)
  local co, si = math.cos(a), math.sin(a)
  thick_line(cx + co * R * 0.22, cy + si * R * 0.22, cx + co * R * 0.66, cy + si * R * 0.66, S(2.5))

  M.text(M.fit(k.label, "label", w - 4), x, y + dial_h + 2, "label", M.C.dim, "center", w)
  M.text(M.fit(k.format(v), "small", w - 4), x, y + dial_h + line_h + 6, "small", M.C.text, "center", w)
  return v, h
end

return M
