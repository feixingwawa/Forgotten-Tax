local T = require("core.tests.minitest_p1")
local file = io.open("systems/investigation/evidence_board_presenter.lua", "r")
local text = file:read("*a"); file:close()
for _, forbidden in ipairs({":Set(", "store:Set", "bus:Publish", ":Publish(", "ConditionEvaluator.Eval", ":Eval("}) do
    T.it("静态禁令 " .. forbidden, function() T.assert_eq(text:find(forbidden, 1, true), nil) end)
end
return true
