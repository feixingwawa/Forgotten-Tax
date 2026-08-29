local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader_p1")
local StateStore = require("core.state_store_p1")
local EventBus = require("core.event_bus_p1")
local EvidenceStore = require("systems.investigation.evidence_store")
local InvestigationRunner = require("systems.investigation.investigation_runner")
local contract = ContractLoader.LoadAll(".").contract

local function setup()
    local store, bus = StateStore.New(contract), EventBus.New(contract)
    local evidence = EvidenceStore.New(contract, store, bus)
    return store, bus, evidence
end

T.describe("P3 evidence integration", function()
    T.it("热点调查写入 EvidenceStore 并发布事件", function()
        local store, bus, evidence = setup()
        local runner = InvestigationRunner.New({ store = store, evidence_store = evidence, hotspots = {
            bell = { evidence_id = "CLUE_BELL", evidence = { source = "market", text = "铃声", tags = {}, chapter_source = "CH01" } },
        } })
        T.assert_true(runner:Interact("bell").ok)
        T.assert_eq(evidence:GetBoard().evidence.CLUE_BELL.text, "铃声")
        T.assert_eq(#bus:PersistentLog(), 1)
    end)
    T.it("玩家矛盾标记写入证据标签并发布合法事件", function()
        local _, bus, evidence = setup()
        evidence:AddEvidence("a", { source = "market", text = "A", tags = {}, chapter_source = "CH01" })
        evidence:AddEvidence("b", { source = "ledger", text = "B", tags = {}, chapter_source = "CH01" })
        local result = evidence:MarkContradiction("a", "b", "时间段重叠")
        if not result.ok then print("[evidence] " .. tostring(result.err and result.err.code)) end
        T.assert_true(result.ok)
        T.assert_eq(evidence:GetBoard().contradictions[1].annotation, "时间段重叠")
        T.assert_true(#bus:PersistentLog() >= 1)
    end)
end)
return true
