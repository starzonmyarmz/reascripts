local settings = require("settings")

test("encode and decode round-trip every default", function()
  local s = settings.merge(settings.DEFAULTS, { scale_string = "a;b=c%d|e", repeat_weight = 0.35, seed = 2147483647 })
  local back = settings.decode(settings.encode(s))
  for k, v in pairs(s) do
    eq(back[k], v, k)
  end
  eq(math.type(back.seed), "integer")
end)

test("decode ignores unknown keys and malformed pairs", function()
  local back = settings.decode("nope=1;;garbage;root=5")
  eq(back.nope, nil)
  eq(back.root, 5)
end)

test("sanitize fills defaults, clamps and orders ranges", function()
  local s = settings.sanitize({ root = 14, low_octave = 6, high_octave = 2, vel_min = 120, vel_max = 20, mode = "bogus", quantize = "x" })
  eq(s.root, 11)
  eq(s.low_octave, 2)
  eq(s.high_octave, 6)
  eq(s.vel_min, 20)
  eq(s.vel_max, 120)
  eq(s.mode, "auto")
  eq(s.quantize, 100)
  eq(s.gate, settings.DEFAULTS.gate)
end)

test("preset lists round-trip names with separators", function()
  local names = { "Bass | dark", "100% arp", "plain" }
  local back = settings.decode_list(settings.encode_list(names))
  for i, n in ipairs(names) do
    eq(back[i], n)
  end
end)

test("shipped presets only name known settings", function()
  for _, preset in ipairs(settings.PRESETS) do
    for k in pairs(preset.values) do
      ok(settings.DEFAULTS[k] ~= nil, preset.name .. " sets unknown " .. k)
    end
  end
end)
