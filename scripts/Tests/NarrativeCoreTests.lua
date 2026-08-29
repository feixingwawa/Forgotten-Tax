local luaunit = require("urhox-libs/Testing/luaunit")
local ContractData = require("Narrative.ContractData")
local StateStore = require("Narrative.StateStore")
local EventBus = require("Narrative.EventBus")
local ConditionEvaluator = require("Narrative.ConditionEvaluator")
local OutcomeCommitter = require("Narrative.OutcomeCommitter")

local REGISTRY, OUTCOMES, EVENTS = ContractData.Load()

local function makeStore()
    return StateStore.New(REGISTRY)
end

local function makeCh00Outcome()
    return {
        chapterId = "CH00",
        canonRevision = "R1",
        completedAt = "2026-08-19T00:00:00Z",
        irreversibleChoices = {
            ["chapter.ch00.first_case_outcome"] = "DECLARED_BLANK",
            ["chapter.ch00.hezhi_contact_basis"] = "REFUSED_SHORTCUT",
        },
        coreFactsGuaranteed = {
            "FACT_LINXUN_LETTER_IS_BLANK_BY_DESIGN",
            "FACT_MEMORY_TAX_REQUIRES_A_HOLDER_OR_A_TRACE",
            "FACT_LIN_CHE_CAN_REFUSE_A_SHORTCUT",
            "FACT_HEZHI_KNOWS_THE_FIRST_CASE",
        },
        campaignWrites = {
            ["chapter.ch00.first_case_outcome"] = "DECLARED_BLANK",
            ["chapter.ch00.hezhi_contact_basis"] = "REFUSED_SHORTCUT",
        },
        presentationTags = {},
        eventIds = {
            "Chapter00.FirstCaseConfirmed",
            "Chapter00.HezhiContactEstablished",
        },
        readableSummaryKey = "FT.CHAPTER.CH00.OUTCOME",
    }
end

TestStateStore = {}

function TestStateStore:testLoadsCH00DefinitionsAndDefaults()
    local store = makeStore()
    luaunit.assertEquals(store:GetDefinition("chapter.ch00.first_case_outcome").scope, "campaign")
    luaunit.assertEquals(store:Get("chapter.ch00.first_case_outcome"), nil)
    luaunit.assertEquals(store:Get("relationship.wen_xu.stance"), "GUARDED")
end

function TestStateStore:testRejectsUnknownStateAndInvalidEnum()
    local store = makeStore()
    luaunit.assertError(function()
        store:Set("chapter.ch00.unregistered", "DECLARED_BLANK")
    end)
    luaunit.assertError(function()
        store:Set("chapter.ch00.first_case_outcome", "INVENTED_OUTCOME")
    end)
end

function TestStateStore:testRejectsChapterScopeAsCampaignWrite()
    local store = makeStore()
    luaunit.assertError(function()
        store:Set("local.ch01.clues", { "CLUE_BELL" })
    end)
end

function TestStateStore:testLoadsAllCH00ContractStates()
    local store = makeStore()
    local expected = {
        "chapter.ch00.first_case_outcome",
        "chapter.ch00.hezhi_contact_basis",
    }
    for _, stateId in ipairs(expected) do
        luaunit.assertEquals(store:GetDefinition(stateId).scope, "campaign")
    end
    luaunit.assertEquals(store:Get("progress.completed_chapters"), {})
    luaunit.assertEquals(REGISTRY.schemaVersion, "1.1.0")
    luaunit.assertEquals(REGISTRY.canonRevision, "R1")
end

function TestStateStore:testValidatesIntegerRangeAndMemoryDebtShape()
    local store = makeStore()
    store:Set("memory.narrative_privileges", 4)
    luaunit.assertEquals(store:Get("memory.narrative_privileges"), 4)
    luaunit.assertError(function()
        store:Set("memory.narrative_privileges", 5)
    end)
    luaunit.assertError(function()
        store:Set("memory.debts", { { debt_id = "d1" } })
    end)
    store:Set("memory.debts", {
        {
            debt_id = "d1",
            source_chapter = "CH01",
            source_anchor_id = nil,
            detail_id = "PLEA",
            tag = "CHILD_VOICE",
            intensity = 0.5,
            channels = { "AUDIO", "SUBTITLE" },
            permanent = true,
            accessibility_fallback_key = "FT.ACCESSIBILITY.MEMORY_DEBT.PLEA",
        },
    })
end
TestEventBus = {}

function TestEventBus:testRejectsUnknownEventAndDeduplicatesByIdempotencyKey()
    local bus = EventBus.New(EVENTS)
    luaunit.assertError(function()
        bus:Dispatch({ eventId = "Presentation.PlaySound", idempotencyKey = "bad" })
    end)

    local event = {
        eventId = "Compilation.Confirmed",
        chapterId = "CH01",
        occurredAt = "2026-08-19T00:00:00Z",
        idempotencyKey = "save-1:CH01:Compilation.Confirmed:framework",
        payload = { framework = "PUBLIC_WITNESS" },
    }
    luaunit.assertTrue(bus:Dispatch(event))
    luaunit.assertFalse(bus:Dispatch(event))
    luaunit.assertEquals(#bus:GetLog(), 1)
end

function TestEventBus:testReturnsImmutableEventLogSnapshots()
    local bus = EventBus.New(EVENTS)
    bus:Dispatch({
        eventId = "Evidence.CarriedOut",
        chapterId = "CH01",
        occurredAt = "2026-08-19T00:00:00Z",
        idempotencyKey = "save-1:CH01:Evidence.CarriedOut:bell",
        payload = { item = "BELL" },
    })

    local snapshot = bus:GetLog()
    snapshot[1].payload.item = "FREIGHT_RECORD"
    snapshot[2] = { eventId = "Compilation.Confirmed" }
    local protected = bus:GetLog()
    luaunit.assertEquals(protected[1].payload.item, "BELL")
    luaunit.assertEquals(#protected, 1)
end

function TestEventBus:testNotifiesOnlyAfterDirectDispatch()
    local bus = EventBus.New(EVENTS)
    local notifications = 0
    bus:Subscribe("Compilation.Confirmed", function(event)
        notifications = notifications + 1
        luaunit.assertEquals(event.payload.framework, "PUBLIC_WITNESS")
    end)
    bus:Dispatch({
        eventId = "Compilation.Confirmed",
        chapterId = "CH01",
        occurredAt = "2026-08-19T00:00:00Z",
        idempotencyKey = "direct-1",
        payload = { framework = "PUBLIC_WITNESS" },
    })
    luaunit.assertEquals(notifications, 1)
end
TestConditionEvaluator = {}

function TestConditionEvaluator:testEvaluatesWhitelistedBooleanAst()
    local store = makeStore()
    store:Set("chapter.ch00.first_case_outcome", "DECLARED_BLANK")
    local condition = {
        op = "all",
        children = {
            { op = "equals", stateId = "chapter.ch00.first_case_outcome", value = "DECLARED_BLANK" },
            { op = "not", child = { op = "equals", stateId = "relationship.wen_xu.stance", value = "HOSTILE" } },
        },
    }
    luaunit.assertTrue(ConditionEvaluator.Evaluate(condition, store))
end

function TestConditionEvaluator:testEvaluatesSetContainsAndIntegerAtLeast()
    local store = makeStore()
    store:Set("progress.completed_chapters", { "CH00", "CH01" })
    local condition = {
        op = "all",
        children = {
            { op = "contains", stateId = "progress.completed_chapters", value = "CH01" },
            { op = "atLeast", stateId = "progress.completed_chapters", value = 2 },
        },
    }
    luaunit.assertTrue(ConditionEvaluator.Evaluate(condition, store))
end

function TestConditionEvaluator:testRejectsUnregisteredStateAndUnsupportedOperator()
    local store = makeStore()
    luaunit.assertError(function()
        ConditionEvaluator.Evaluate({ op = "equals", stateId = "legacy.CH01_APPROACH", value = "PUBLIC" }, store)
    end)
    luaunit.assertError(function()
        ConditionEvaluator.Evaluate({ op = "script", source = "return true" }, store)
    end)
end

TestOutcomeCommitter = {}

function TestOutcomeCommitter:testCommitsCH00AtomicallyAndUpdatesProgress()
    local store = makeStore()
    local bus = EventBus.New(EVENTS)
    local result = OutcomeCommitter.Commit(store, bus, makeCh00Outcome(), OUTCOMES)

    luaunit.assertTrue(result.committed)
    luaunit.assertEquals(store:Get("chapter.ch00.first_case_outcome"), "DECLARED_BLANK")
    luaunit.assertEquals(store:Get("chapter.ch00.hezhi_contact_basis"), "REFUSED_SHORTCUT")
    luaunit.assertTrue(ConditionEvaluator.Evaluate({ op = "contains", stateId = "progress.completed_chapters", value = "CH00" }, store))
    luaunit.assertEquals(#bus:GetLog(), 2)
end

function TestOutcomeCommitter:testNotifiesAfterAtomicStateSwap()
    local store = makeStore()
    local bus = EventBus.New(EVENTS)
    local observedValue = "not-called"
    bus:Subscribe("Chapter00.FirstCaseConfirmed", function()
        observedValue = store:Get("chapter.ch00.first_case_outcome")
    end)
    OutcomeCommitter.Commit(store, bus, makeCh00Outcome(), OUTCOMES)
    luaunit.assertEquals(observedValue, "DECLARED_BLANK")
end
function TestOutcomeCommitter:testRejectsMissingCoreFactWithoutPartialWrites()
    local store = makeStore()
    local bus = EventBus.New(EVENTS)
    local outcome = makeCh00Outcome()
    table.remove(outcome.coreFactsGuaranteed)

    luaunit.assertError(function()
        OutcomeCommitter.Commit(store, bus, outcome, OUTCOMES)
    end)
    luaunit.assertEquals(store:Get("chapter.ch00.first_case_outcome"), nil)
    luaunit.assertFalse(ConditionEvaluator.Evaluate({ op = "contains", stateId = "progress.completed_chapters", value = "CH00" }, store))
    luaunit.assertEquals(#bus:GetLog(), 0)
end

function TestOutcomeCommitter:testRejectsUnregisteredWriteWithoutPartialCommit()
    local store = makeStore()
    local bus = EventBus.New(EVENTS)
    local outcome = makeCh00Outcome()
    outcome.campaignWrites["chapter.ch00.unregistered"] = "INVALID"

    luaunit.assertError(function()
        OutcomeCommitter.Commit(store, bus, outcome, OUTCOMES)
    end)
    luaunit.assertEquals(store:Get("chapter.ch00.first_case_outcome"), nil)
    luaunit.assertEquals(#bus:GetLog(), 0)
end

function RunNarrativeCoreTests()
    local failures = luaunit.LuaUnit.run()
    if failures == 0 then
        print("[NarrativeTests] PASS")
    else
        print("[NarrativeTests] FAIL=" .. tostring(failures))
    end
    return failures
end

return RunNarrativeCoreTests
