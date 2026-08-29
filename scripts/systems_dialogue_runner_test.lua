local T = require("core.tests.minitest_p1")
local DialogueRunner = require("systems.dialogue_runner")
local ContractLoader = require("core.contract_loader_p1")
local StateStore = require("core.state_store_p1")
local EventBus = require("core.event_bus_p1")
local ConditionEvaluator = require("core.condition_evaluator_p1")
local ResultCommitter = require("core.result_committer_p1")

local contract = ContractLoader.LoadAll(".").contract
local function deps()
    local store = StateStore.New(contract)
    local bus = EventBus.New(contract)
    local reader = { Get = function(_, id) return store:Get(id) end, Has = function(_, id) return store:Has(id) end }
    return store, bus, reader
end

T.describe("dialogue_runner", function()
    T.it("加载合法图并执行分支 effects", function()
        local store, bus, reader = deps()
        local graph = {
            start = "intro",
            nodes = {
                intro = { speaker = "林澈", text = "先听谁？", choices = {
                    { text = "贺枝", target = "end", effects = {
                        { set_state = "chapter.ch00.hezhi_contact_basis", value = "SHARED_WITNESS" },
                        { publish_event = "Chapter00.LetterRead", payload = {} },
                    } },
                } },
                finish = { speaker = "系统", text = "完成" },
                ["end"] = { speaker = "贺枝", text = "我在。" },
            },
        }
        local dr = DialogueRunner.New({ store = store, bus = bus, evaluator = { Eval = function(_, expr) return ConditionEvaluator.Eval(expr, reader) end } })
        T.assert_true(dr:LoadGraph(graph).ok)
        T.assert_eq(dr:Start().id, "intro")
        T.assert_eq(dr:Choose(1).id, "end")
        T.assert_eq(store:Get("chapter.ch00.hezhi_contact_basis").value, "SHARED_WITNESS")
        T.assert_eq(#bus:PersistentLog(), 1)
    end)
    T.it("拦截未注册 state", function()
        local store, bus, reader = deps()
        local dr = DialogueRunner.New({ store = store, bus = bus, evaluator = { Eval = function(_, expr) return ConditionEvaluator.Eval(expr, reader) end } })
        local result = dr:LoadGraph({ start = "a", nodes = { a = { effects = {{ set_state = "local.ch01.commitments", value = true }} } } })
        T.assert_eq(result.ok, false)
        T.assert_eq(result.violations[1].kind, "UNREGISTERED_STATE")
    end)
    T.it("拦截未注册 event", function()
        local store, bus, reader = deps()
        local dr = DialogueRunner.New({ store = store, bus = bus, evaluator = { Eval = function(_, expr) return ConditionEvaluator.Eval(expr, reader) end } })
        local result = dr:LoadGraph({ start = "a", nodes = { a = { choices = {{ text = "x", target = "a", on_enter = "Dialogue.Completed" }} } } })
        T.assert_eq(result.ok, false)
        T.assert_eq(result.violations[1].kind, "UNREGISTERED_EVENT")
    end)
    T.it("effect 失败时整体回滚", function()
        local store, bus, reader = deps()
        local dr = DialogueRunner.New({ store = store, bus = bus, evaluator = { Eval = function(_, expr) return ConditionEvaluator.Eval(expr, reader) end } })
        dr:LoadGraph({ start = "a", nodes = { a = { choices = {{ text = "x", target = "b", effects = {{ set_state = "chapter.ch00.hezhi_contact_basis", value = "BAD" }} } } }, b = {} } })
        dr:Start()
        local result = dr:Choose(1)
        T.assert_eq(result.err.code, "INVALID_ENUM")
        T.assert_eq(store:Get("chapter.ch00.hezhi_contact_basis").value, nil)
    end)
end)
return true
