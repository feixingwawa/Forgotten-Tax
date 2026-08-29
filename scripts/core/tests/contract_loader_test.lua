local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader_p1")

local function baseDir()
    return "."
end

T.describe("contract_loader", function()
    T.it("合并五份契约并注册 CH00 状态", function()
        local result = ContractLoader.LoadAll(baseDir())
        if not result.ok then
            for _, errorItem in ipairs(result.errors) do print("[contract_loader] " .. tostring(errorItem.kind) .. ":" .. tostring(errorItem.id or errorItem.message)) end
        end
        T.assert_true(result.ok)
        T.assert_true(result.contract.states["chapter.ch00.first_case_outcome"] ~= nil)
        T.assert_eq(result.contract.states["chapter.ch00.first_case_outcome"].scope, "campaign")
        T.assert_true(result.contract.events["Chapter00.FirstCaseConfirmed"] ~= nil)
    end)

    T.it("重复 state_id 返回 duplicate_state", function()
        local result = ContractLoader.LoadAll(baseDir() .. "/src/core/tests/fixtures/duplicate")
        T.assert_eq(result.ok, false)
        local found = false
        for _, err in ipairs(result.errors) do
            if err.kind == "duplicate_state" then found = true end
        end
        T.assert_true(found)
    end)

    T.it("成就引用不存在 event 时返回错误", function()
        local result = ContractLoader.ValidateAchievements({
            achievement_sets = {
                TEST = { entries = {
                    { id = "A", trigger = { event = "Dialogue.Completed" } },
                } },
            },
        }, { events = {} })
        T.assert_eq(result.ok, false)
        T.assert_eq(result.errors[1].kind, "unknown_event")
    end)
end)

return true
