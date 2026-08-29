local T = require("core.tests.minitest")
local YamlLoader = require("core.yaml_loader")

local root = "."
local contractPath = root .. "/docs/00_治理与正典/state/Global_State_Registry_Draft.yaml"

T.describe("yaml_loader", function()
    T.it("加载全局注册表并得到 chapter.ch00 状态", function()
        local result = YamlLoader.Load(contractPath)
        T.assert_true(result.ok)
        T.assert_true(type(result.data.states) == "table")
        local found = false
        for _, state in ipairs(result.data.states) do
            if type(state.state_id) == "string" and state.state_id:sub(1, 13) == "chapter.ch00." then
                found = true
                break
            end
        end
        T.assert_true(found)
    end)

    T.it("不存在路径返回 file not found 错误", function()
        local result = YamlLoader.Load(root .. "/missing/not-found.yaml")
        T.assert_eq(result.ok, false)
        T.assert_contains(result.err, "file not found")
    end)
end)

return true
