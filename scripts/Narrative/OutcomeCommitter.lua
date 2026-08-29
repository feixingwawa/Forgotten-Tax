local OutcomeCommitter = {}

local REQUIRED_FIELDS = {
    "chapterId",
    "canonRevision",
    "completedAt",
    "irreversibleChoices",
    "coreFactsGuaranteed",
    "campaignWrites",
    "presentationTags",
    "eventIds",
    "readableSummaryKey",
}

local function asSet(values)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[value] = true
    end
    return result
end

local function assertRequiredFields(outcome)
    for _, field in ipairs(REQUIRED_FIELDS) do
        assert(outcome[field] ~= nil, "Outcome missing required field: " .. field)
    end
end

local function validateCoreFacts(outcome, contract)
    local actual = asSet(outcome.coreFactsGuaranteed)
    for _, factId in ipairs(contract.guarantees or {}) do
        assert(actual[factId], "Outcome missing guaranteed core fact: " .. factId)
    end
end

local function validateRequiredInputs(store, contract)
    for _, stateId in ipairs(contract.requiredInputs or {}) do
        assert(store:Get(stateId) ~= nil, "Chapter input state has not been resolved: " .. stateId)
    end
end

local function validateWrites(store, outcome, contract)
    local allowedWrites = asSet(contract.writes)
    for stateId, value in pairs(outcome.campaignWrites) do
        assert(allowedWrites[stateId], "Outcome writes state outside contract: " .. stateId)
        local definition = store:GetDefinition(stateId)
        assert(definition.scope == "campaign", "Outcome writes non-campaign state: " .. stateId)
        store:Validate(stateId, value)
    end

    for _, stateId in ipairs(contract.writes or {}) do
        if stateId ~= "progress.completed_chapters" then
            assert(outcome.campaignWrites[stateId] ~= nil, "Outcome missing contract write: " .. stateId)
        end
    end
end

local function validateIrreversibleChoices(outcome)
    for stateId, value in pairs(outcome.irreversibleChoices) do
        assert(outcome.campaignWrites[stateId] == value,
            "Irreversible choice must match campaign write: " .. stateId)
    end
end

local function validateEvents(bus, outcome, contract)
    local actual = asSet(outcome.eventIds)
    for _, eventId in ipairs(contract.requiredEvents or {}) do
        assert(actual[eventId], "Outcome missing required event: " .. eventId)
    end
    for _, eventId in ipairs(outcome.eventIds) do
        assert(bus.catalog[eventId], "Outcome references unknown event: " .. eventId)
        assert(bus.catalog[eventId].persistent, "Outcome references non-persistent event: " .. eventId)
    end
end

local function validateOutcome(store, bus, outcome, contracts)
    assert(type(outcome) == "table", "Outcome must be a table")
    assertRequiredFields(outcome)
    assert(outcome.canonRevision == store.registry.canonRevision, "Outcome canon revision mismatch")
    assert(type(outcome.chapterId) == "string" and contracts[outcome.chapterId],
        "Outcome chapter is not contracted: " .. tostring(outcome.chapterId))
    assert(type(outcome.completedAt) == "string" and outcome.completedAt ~= "", "Outcome requires completedAt")
    assert(type(outcome.readableSummaryKey) == "string" and outcome.readableSummaryKey ~= "", "Outcome requires readableSummaryKey")

    local contract = contracts[outcome.chapterId]
    validateRequiredInputs(store, contract)
    validateCoreFacts(outcome, contract)
    validateWrites(store, outcome, contract)
    validateIrreversibleChoices(outcome)
    validateEvents(bus, outcome, contract)
end

function OutcomeCommitter.Commit(store, bus, outcome, contracts)
    validateOutcome(store, bus, outcome, contracts)

    local candidateStore = store:Clone()
    local candidateBus = bus:Clone()
    for stateId, value in pairs(outcome.campaignWrites) do
        candidateStore:Set(stateId, value)
    end

    local completed = candidateStore:Get("progress.completed_chapters")
    for _, chapterId in ipairs(completed) do
        assert(chapterId ~= outcome.chapterId, "Chapter is already completed: " .. outcome.chapterId)
    end
    table.insert(completed, outcome.chapterId)
    candidateStore:Set("progress.completed_chapters", completed)

    local pendingEvents = {}
    for _, eventId in ipairs(outcome.eventIds) do
        local event = {
            eventId = eventId,
            chapterId = outcome.chapterId,
            occurredAt = outcome.completedAt,
            idempotencyKey = outcome.chapterId .. ":" .. eventId,
            payload = { readableSummaryKey = outcome.readableSummaryKey },
        }
        candidateBus:Dispatch(event, true)
        table.insert(pendingEvents, event)
    end

    store:ReplaceFrom(candidateStore)
    bus:ReplaceFrom(candidateBus)
    for _, event in ipairs(pendingEvents) do
        bus:Notify(event)
    end
    return { committed = true, chapterId = outcome.chapterId }
end

return OutcomeCommitter
