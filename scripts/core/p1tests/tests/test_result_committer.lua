local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader")
local ResultCommitter = require("core.result_committer")
local StateStore = require("core.state_store")
local EventBus = require("core.event_bus")
local contract = ContractLoader.LoadAll(".").contract

T.describe("result_committer", function()
    T.it("CH00 结果写入并发布稳定事件", function()
        local store, bus = StateStore.New(contract), EventBus.New(contract)
        local result = ResultCommitter.New(contract, store, bus):TryCommitChapter("CH00", {
            first_case_outcome = "RETURNED_WITH_CONSENT", hezhi_contact_basis = "SHARED_WITNESS",
        })
        T.assert_true(result.ok)
        T.assert_eq(store:Get("chapter.ch00.first_case_outcome").value, "RETURNED_WITH_CONSENT")
        T.assert_eq(#bus:PersistentLog(), 2)
    end)
    T.it("非法输入零写入零事件", function()
        local store, bus = StateStore.New(contract), EventBus.New(contract)
        local result = ResultCommitter.New(contract, store, bus):TryCommitChapter("CH00", {
            first_case_outcome = "BAD_VALUE", hezhi_contact_basis = "SHARED_WITNESS",
        })
        T.assert_eq(result.ok, false)
        T.assert_eq(#bus:PersistentLog(), 0)
    end)
end)
return true
