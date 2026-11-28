local core = require("core")

test("greeting names the script", function()
  eq(core.greeting("Demo"), "Hello from Demo!")
end)
