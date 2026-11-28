-- @noindex

local M = {}

function M.parse(str)
  if not str then
    return nil
  end
  local s = str:lower():gsub(",", ".")
  if s:match("%-%s*inf") then
    return -math.huge
  end
  if s:match("^%s*%+?%s*inf") then
    return math.huge
  end
  local num, suffix = s:match("([%+%-]?%d*%.?%d+)%s*(%a*)")
  local v = tonumber(num)
  if not v then
    return nil
  end
  if suffix:sub(1, 1) == "k" then
    v = v * 1000
  end
  return v
end

-- Finds the 0-1 value whose formatted text reads as `target`, assuming the
-- parameter is monotonic. Returns the value and whether target was in range.
function M.find(format, target, opts)
  opts = opts or {}
  local iterations = opts.iterations or 40
  local lo_v, hi_v = M.parse(format(0)), M.parse(format(1))
  if not lo_v or not hi_v then
    return nil, false
  end
  local rising = hi_v >= lo_v
  local min_v, max_v = math.min(lo_v, hi_v), math.max(lo_v, hi_v)
  if target <= min_v then
    return rising and 0 or 1, target == min_v
  end
  if target >= max_v then
    return rising and 1 or 0, target == max_v
  end
  local lo, hi = 0, 1
  for _ = 1, iterations do
    local mid = (lo + hi) / 2
    local v = M.parse(format(mid)) or 0
    if (v < target) == rising then
      lo = mid
    else
      hi = mid
    end
  end
  return (lo + hi) / 2, true
end

function M.q_to_octaves(q)
  local x = 1 / (2 * q)
  return 2 / math.log(2) * math.log(x + math.sqrt(x * x + 1))
end

function M.octaves_to_q(bw)
  local p = 2 ^ bw
  return math.sqrt(p) / (p - 1)
end

return M
