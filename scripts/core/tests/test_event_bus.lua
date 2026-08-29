local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader")
local EventBus = require("core.event_bus")
local contract = ContractLoader.LoadAll(".").contract

T.describe("event_bus", function()
    T.it("拒绝未注册事件", function()
        local result = EventBus.New(contract):Publish("Dialogue.Completed", {})
        T.assert_eq(result.err.code, "UNREGISTERED_EVENT")
    end)
    T.it("订阅回调收到 payload 与 meta", function()
        local bus, called = EventBus.New(contract), 0
        bus:Subscribe("Chapter00.FirstCaseConfirmed", function(payload, meta)
            called = called + 1
            T.assert_eq(payload.value, "ok")
            T.assert_true(meta.persistent)
        end)
        T.assert_true(bus:Publish("Chapter00.FirstCaseConfirmed", { value = "ok" }).ok)
        T.assert_eq(called, 1)
    end)
    T.it("持久事件同 ID 只能发布一次", function()
        local bus = EventBus.New(contract)
        bus:Publish("Chapter00.FirstCaseConfirmed", {})
        local result = bus:Publish("Chapter00.FirstCaseConfirmed", {})
        T.assert_eq(result.err.code, "DUPLICATE_PERSISTENT")
        T.assert_eq(#bus:PersistentLog(), 1)
    end)
end)
return true
