local OutcomeCommitter = {}
OutcomeCommitter.__index = OutcomeCommitter

local function makeSet(values)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[value] = true
    end
    return result
end

local function sameSet(actual, expected)
    local actualSet, expectedSet = makeSet(actual), makeSet(expected)
    for value in pairs(actualSet) do
        if not expectedSet[value] then return false end
    end
    for value in pairs(expectedSet) do
        if not actualSet[value] then return false end
    end
    return #actual == #expected
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

function OutcomeCommitter.new(store, bus, contracts)
    assert(store and store.snapshot and store.restore, "OutcomeCommitter requires StateStore")
    assert(bus and bus.snapshot and bus.restore, "OutcomeCommitter requires EventBus")
    return setmetatable({ store = store, bus = bus, contracts = contracts }, OutcomeCommitter)
end

function OutcomeCommitter:_validate(outcome, contract)
    assert(type(outcome) == "table" and type(outcome.chapter) == "string", "outcome requires chapter")
    assert(type(outcome.core_facts) == "table", "outcome requires core_facts")
    assert(type(outcome.event_ids) == "table", "outcome requires event_ids")
    for _, eventName in ipairs(outcome.event_ids) do
        assert(self.contracts:isKnownEvent(eventName), "outcome contains unknown event: " .. tostring(eventName))
    end
    assert(type(outcome.campaign_writes) == "table", "outcome requires campaign_writes")
    assert(sameSet(outcome.core_facts, contract.guarantees), "core_facts must exactly match chapter contract")

    local requiredWrites = {}
    for _, stateId in ipairs(contract.campaignWrites) do
        if stateId ~= "progress.completed_chapters" then
            requiredWrites[stateId] = true
        end
    end
    for stateId, value in pairs(outcome.campaign_writes) do
        assert(requiredWrites[stateId], "campaign_writes contains uncontracted state: " .. stateId)
        local definition = self.contracts:getDefinition(stateId)
        assert(definition.scope == "campaign", "campaign_writes requires campaign state: " .. stateId)
        self.store:_validate(definition, value)
    end
    for stateId in pairs(requiredWrites) do
        assert(outcome.campaign_writes[stateId] ~= nil, "campaign_writes missing required state: " .. stateId)
    end
end

function OutcomeCommitter:_apply(outcome, contract)
    for stateId, value in pairs(outcome.campaign_writes) do
        self.store:set(stateId, value)
    end
    local completed = self.store:get("progress.completed_chapters")
    if not contains(completed, outcome.chapter) then
        table.insert(completed, outcome.chapter)
        self.store:set("progress.completed_chapters", completed)
    end
    local emitted = {}
    local function publishOnce(eventName, payload)
        local result = self.bus:Publish(eventName, payload)
        if not result.ok and result.err.code ~= "DUPLICATE_PERSISTENT" then
            error(result.err.code .. ": " .. tostring(eventName))
        end
        emitted[eventName] = true
    end
    for _, eventName in ipairs(outcome.event_ids) do
        publishOnce(eventName, { chapter = outcome.chapter, outcome = true })
    end
    for stateId in pairs(outcome.campaign_writes) do
        local definition = self.contracts:getDefinition(stateId)
        for _, eventName in ipairs(definition.writeEvents) do
            if self.contracts:isKnownEvent(eventName) and not emitted[eventName] then
                publishOnce(eventName, { stateId = stateId, value = outcome.campaign_writes[stateId] })
            end
        end
    end
end

function OutcomeCommitter:commit(outcome)
    local storeSnapshot, busSnapshot = self.store:snapshot(), self.bus:snapshot()
    local ok, err = pcall(function()
        local contract = self.contracts:getChapterContract(outcome.chapter)
        self:_validate(outcome, contract)
        self:_apply(outcome, contract)
    end)
    if not ok then
        self.store:restore(storeSnapshot)
        self.bus:restore(busSnapshot)
        return false, tostring(err)
    end
    return true
end

function OutcomeCommitter.New(store, bus, contracts)
    return OutcomeCommitter.new(store, bus, contracts)
end

return OutcomeCommitter
