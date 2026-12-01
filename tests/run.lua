local root = arg[0]:match("^(.*)/tests/run%.lua$") or "."
local libs = io.popen('ls -d "' .. root .. '"/*/lib 2>/dev/null')
for dir in libs:lines() do
  package.path = dir .. "/?.lua;" .. package.path
end
libs:close()
package.path = root .. "/tests/?.lua;" .. package.path

local passed, failed = 0, 0

function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. "\n  " .. tostring(err) .. "\n")
  end
end

function eq(actual, expected, msg)
  if actual ~= expected then
    error((msg and msg .. ": " or "") .. "expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
  end
end

function near(actual, expected, tolerance, msg)
  if math.abs(actual - expected) > tolerance then
    error((msg and msg .. ": " or "") .. "expected " .. expected .. " ± " .. tolerance .. ", got " .. actual, 2)
  end
end

function ok(cond, msg)
  if not cond then
    error(msg or "assertion failed", 2)
  end
end

local list = io.popen('ls "' .. root .. '/tests"')
for file in list:lines() do
  local name = file:match("^(test_.+)%.lua$")
  if name then
    require(name)
  end
end
list:close()

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
