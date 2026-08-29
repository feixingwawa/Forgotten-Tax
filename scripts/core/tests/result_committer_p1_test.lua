local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader_p1")
local StateStore = require("core.state_store_p1")
local EventBus = require("core.event_bus_p1")
local ResultCommitter = require("core.result_committer_p1")

local contract = ContractLoader.LoadAll(".").contract

T.describe("result_committer", function()
    T.it("合法提交 CH00 写入状态并发布两个事件", function()
        local store, bus = StateStore.New(contract), EventBus.New(contract)
        local rc = ResultCommitter.New(contract, store, bus)
        local result = rc:TryCommitChapter("CH00", {
            first_case_outcome = "RETURNED_WITH_CONSENT",
            hezhi_contact_basis = "SHARED_WITNESS",
        })
        T.assert_true(result.ok)
        T.assert_eq(store:Get("chapter.ch00.first_case_outcome").value, "RETURNED_WITH_CONSENT")
        T.assert_eq(store:Get("progress.completed_chapters").value[1], "CH00")
        T.assert_eq(#bus:PersistentLog(), 2)
    end)
    T.it("非法枚举预校验时零写入零事件", function()
        local store, bus = StateStore.New(contract), EventBus.New(contract)
        local rc = ResultCommitter.New(contract, store, bus)
        local result = rc:TryCommitChapter("CH00", { first_case_outcome = "BAD_VALUE", hezhi_contact_basis = "SHARED_WITNESS" })
        T.assert_eq(result.ok, false)
        T.assert_eq(store:Get("chapter.ch00.first_case_outcome").value, nil)
        T.assert_eq(#bus:PersistentLog(), 0)
    end)
    T.it("运行时第二次 Set 失败时回滚", function()
        local store, bus = StateStore.New(contract), EventBus.New(contract)
        local original = store.Set
        local calls = 0
        function store:Set(id, value)
            calls = calls + 1
            if calls == 2 then return { ok = false, err = { code = "INJECTED_FAILURE" } } end
            return original(self, id, value)
        end
        local rc = ResultCommitter.New(contract, store, bus)
        local result = rc:TryCommitChapter("CH00", { first_case_outcome = "RETURNED_WITH_CONSENT", hezhi_contact_basis = "SHARED_WITNESS" })
        T.assert_eq(result.ok, false)
        T.assert_true(result.report.rollback_used)
        T.assert_eq(store:Get("chapter.ch00.first_case_outcome").value, nil)
        T.assert_eq(#bus:PersistentLog(), 0)
    end)
end)

return true
