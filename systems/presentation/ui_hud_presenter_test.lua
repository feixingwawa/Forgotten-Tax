local T = require("core.tests.minitest_p1")
local path = "systems/presentation/ui_hud_presenter.lua"
local file = io.open(path, "r")
local text = file:read("*a"); file:close()
for _, forbidden in ipairs({":Set(", "store:Set", "bus:Publish", ":Publish(", "ConditionEvaluator.Eval", ":Eval("}) do
    T.it("静态禁令 " .. forbidden, function() T.assert_eq(text:find(forbidden, 1, true), nil) end)
end
T.it("使用 art tokens 而非颜色字面量", function() T.assert_eq(text:find("#%x%x%x%x%x%x", 1), nil) end)
return true
