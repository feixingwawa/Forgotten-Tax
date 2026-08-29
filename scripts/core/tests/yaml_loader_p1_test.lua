local T = require("core.tests.minitest_p1")
local YamlLoader = require("core.yaml_loader_p1")

local contractPath = "Data/state/Global_State_Registry_Draft.yaml"

T.describe("yaml_loader", function()
    T.it("加载全局注册表并得到 chapter.ch00 状态", function()
        local result = YamlLoader.Load(contractPath)
        if not result.ok then print("[yaml_loader] " .. tostring(result.err)) end
        if result.ok then print("[yaml_loader] states=" .. tostring(result.data.states)) end
        T.assert_true(result.ok)
        T.assert_true(type(result.data.states) == "table")
        T.assert_true(type(result.data.registry) == "table")
    end)

    T.it("不存在路径返回 file not found 错误", function()
        local result = YamlLoader.Load("missing/not-found.yaml")
        T.assert_eq(result.ok, false)
        T.assert_contains(result.err, "file not found")
    end)
end)

return true
