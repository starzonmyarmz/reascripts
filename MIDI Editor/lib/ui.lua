-- @noindex

local M = {}

local os_name = reaper.GetOS()
M.IS_MAC = (os_name:match("^OSX") or os_name:match("^macOS")) ~= nil
local FACE = M.IS_MAC and "Helvetica Neue" or "Arial"
local BOLD = string.byte("b")

M.FONTS = {
  regular = { 1, 13, 0 },
  small = { 2, 12, 0 },
  label = { 3, 11, BOLD },
  bold = { 4, 13, BOLD },
  title = { 5, 15, BOLD },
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

local KNOB_SWEEP_START = 0.75 * math.pi
local KNOB_SWEEP = 1.5 * math.pi
local KNOB_DRAG_PIXELS = 160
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
  gfx.clear = (M.C.panel >> 24 & 0xFF) + (M.C.panel >> 16 & 0xFF) * 256 + (M.C.panel >> 8 & 0xFF) * 65536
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

function M.columns(n, avail, min_cell)
  local fit = math.max(1, math.min(n, math.floor(avail / min_cell)))
  if fit >= n then
    return n
  end
  local rows = math.ceil(n / fit)
  return math.ceil(n / rows)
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

function M.rrect(x, y, w, h, r, color)
  M.set(color)
  local sx, sy, sw, sh, sr = S(x), Y(y), S(w), S(h), S(r)
  gfx.rect(sx + sr, sy, sw - 2 * sr, sh, 1)
  gfx.rect(sx, sy + sr, sw, sh - 2 * sr, 1)
  gfx.circle(sx + sr, sy + sr, sr, 1, 1)
  gfx.circle(sx + sw - sr - 1, sy + sr, sr, 1, 1)
  gfx.circle(sx + sr, sy + sh - sr - 1, sr, 1, 1)
  gfx.circle(sx + sw - sr - 1, sy + sh - sr - 1, sr, 1, 1)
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
    str = str:sub(1, -2)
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
  local step = 1 / math.max(r, 1)
  local a = a0
  while a <= a1 do
    dot(cx + math.cos(a) * r, cy + math.sin(a) * r, thickness / 2)
    a = a + step
  end
  dot(cx + math.cos(a1) * r, cy + math.sin(a1) * r, thickness / 2)
end

local function thick_line(x1, y1, x2, y2, thickness)
  local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
  local n = math.max(1, math.floor(len))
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
  local _, th = M.measure(label, font)
  local color = opts.disabled and M.C.faint or opts.color or M.C.text
  if opts.align == "left" then
    M.text(M.fit(label, font, w - 22), x + 11, y + (h - th) / 2, font, color)
  else
    M.text(label, x, y + (h - th) / 2, font, color, "center", w)
  end
  M.hover_hint(x, y, w, h, opts.hint)
  return clicked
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
    if not item.separator then
      local label = item.label:gsub("|", "/")
      parts[#parts + 1] = (item.disabled and "#" or "") .. (item.checked and "!" or "") .. label
    end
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

function M.knob(id, x, y, w, k)
  local r = 22
  local dial_h = (r + 14) * 2
  local _, line_h = M.measure("Ag", "label")
  local h = dial_h + line_h * 2 + 12
  local hovered, active, _, double = press(id, x, y, w, h)
  local m = M.mouse
  local v = k.value
  if active and m.pressed then
    k.state.drag = v
  end
  if active and m.down and k.state.drag then
    k.state.drag = math.max(k.lo, math.min(k.hi, k.state.drag - (m.y - (k.state.last_y or m.y)) * (k.hi - k.lo) / KNOB_DRAG_PIXELS))
    v = math.floor(k.state.drag + 0.5)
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
  M.hover_hint(x, y, w, h, k.hint)

  local cx, cy = S(x + w / 2), Y(y + dial_h / 2)
  local R = S(r)
  local t = k.hi > k.lo and (v - k.lo) / (k.hi - k.lo) or 0
  local a = KNOB_SWEEP_START + t * KNOB_SWEEP
  local ring = R + S(7)
  local hot = hovered or active
  arc(cx, cy, ring, KNOB_SWEEP_START, KNOB_SWEEP_START + KNOB_SWEEP, S(3), M.C.knob_track)
  arc(cx, cy, ring, KNOB_SWEEP_START, a, S(3), hot and M.C.accent_hi or M.C.accent)
  if k.steps then
    local steps = k.hi - k.lo + 1
    for i = 0, steps - 1 do
      local st = steps > 1 and i / (steps - 1) or 0
      local sa = KNOB_SWEEP_START + st * KNOB_SWEEP
      M.set(st <= t + 1e-6 and M.C.accent or M.C.knob_track)
      dot(cx + math.cos(sa) * (ring + S(6)), cy + math.sin(sa) * (ring + S(6)), S(2))
    end
  end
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
  M.set(M.C.knob_pointer)
  local co, si = math.cos(a), math.sin(a)
  thick_line(cx + co * R * 0.22, cy + si * R * 0.22, cx + co * R * 0.66, cy + si * R * 0.66, S(2.5))

  M.text(k.label, x, y + dial_h + 2, "label", M.C.dim, "center", w)
  M.text(k.format(v), x, y + dial_h + line_h + 6, "small", M.C.text, "center", w)
  return v, h
end

function M.slider(id, x, y, w, h, value, lo, hi, opts)
  local hovered, active, _, double = press(id, x, y, w, h)
  local m = M.mouse
  local v = value
  local step = opts.step or 1
  if active and m.down then
    local t = math.max(0, math.min(1, (m.x - x) / w))
    v = lo + math.floor(t * (hi - lo) / step + 0.5) * step
  end
  if hovered and m.wheel ~= 0 then
    v = math.max(lo, math.min(hi, v + (m.wheel > 0 and step or -step)))
    m.wheel_used = true
  end
  if double and opts.default then
    v = opts.default
  end
  local t = hi > lo and (v - lo) / (hi - lo) or 0
  local track_h = 4
  local ty = y + (h - track_h) / 2
  M.rrect(x, ty, w, track_h, 2, M.C.frame_hi)
  if t > 0 then
    M.rrect(x, ty, math.max(track_h, w * t), track_h, 2, M.C.accent)
  end
  M.set((hovered or active) and M.C.accent_hi or M.C.text)
  dot(S(x + w * t), Y(y + h / 2), S(6))
  M.hover_hint(x, y, w, h, opts.hint)
  return v
end

function M.toggle(id, x, y, on, hint)
  local w, h = 34, 18
  local hovered, _, clicked = press(id, x, y, w, h)
  if clicked then
    on = not on
  end
  M.rrect(x, y, w, h, h / 2, on and M.C.accent or (hovered and M.C.frame_active or M.C.frame_hi))
  M.set(on and M.C.on_accent or M.C.text)
  dot(S(on and x + w - h / 2 or x + h / 2), Y(y + h / 2), S(h / 2 - 3))
  M.hover_hint(x, y, w, h, hint)
  return on
end

return M
