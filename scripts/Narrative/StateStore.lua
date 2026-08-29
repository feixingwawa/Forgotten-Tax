local StateStore = {}
StateStore.__index = StateStore

local function clone(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do
        copy[clone(key, seen)] = clone(item, seen)
    end
    return copy
end

local function asSet(values)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[value] = true
    end
    return result
end

local function validateMemoryDebt(value, enumValues)
    assert(type(value.debt_id) == "string" and value.debt_id ~= "", "memory debt requires debt_id")
    assert(enumValues.chapter_id[value.source_chapter], "memory debt rejects source_chapter")
    assert(value.source_anchor_id == nil or type(value.source_anchor_id) == "string", "memory debt rejects source_anchor_id")
    assert(type(value.detail_id) == "string" and value.detail_id ~= "", "memory debt requires detail_id")
    assert(enumValues.memory_debt_tag[value.tag], "memory debt rejects tag")
    assert(type(value.intensity) == "number" and value.intensity >= 0 and value.intensity <= 1,
        "memory debt intensity must be between 0 and 1")
    assert(type(value.channels) == "table" and #value.channels > 0, "memory debt requires channels")
    assert(type(value.permanent) == "boolean", "memory debt requires permanent boolean")
    assert(type(value.accessibility_fallback_key) == "string" and value.accessibility_fallback_key ~= "",
        "memory debt requires accessibility_fallback_key")
end

function StateStore.New(registry)
    assert(type(registry) == "table", "StateStore requires a registry table")
    local self = setmetatable({}, StateStore)
    self:init(registry)
    return self
end

function StateStore:init(registry)
    self.registry = registry
    self.definitions = {}
    self.enumValues = {}
    self.values = {}

    for enumId, values in pairs(registry.enums or {}) do
        self.enumValues[enumId] = asSet(values)
    end
    for _, definition in ipairs(registry.states or {}) do
        assert(type(definition.id) == "string", "State definition requires id")
        assert(self.definitions[definition.id] == nil, "Duplicate state id: " .. definition.id)
        self.definitions[definition.id] = definition
        self.values[definition.id] = clone(definition.default)
    end
end

function StateStore:GetDefinition(stateId)
    local definition = self.definitions[stateId]
    assert(definition ~= nil, "Unregistered state id: " .. tostring(stateId))
    return definition
end

function StateStore:Get(stateId)
    self:GetDefinition(stateId)
    return clone(self.values[stateId])
end

function StateStore:Validate(stateId, value)
    local definition = self:GetDefinition(stateId)
    local valueType = type(value)

    if definition.type == "enum" then
        if value == nil then
            return true
        end
        assert(valueType == "string", "State " .. stateId .. " requires an enum value")
        assert(self.enumValues[definition.enum] and self.enumValues[definition.enum][value],
            "State " .. stateId .. " rejects enum value: " .. tostring(value))
    elseif definition.type == "set" then
        assert(valueType == "table", "State " .. stateId .. " requires a set table")
        local seen = {}
        for _, item in ipairs(value) do
            assert(not seen[item], "State " .. stateId .. " rejects duplicate set value: " .. tostring(item))
            seen[item] = true
            if definition.itemEnum then
                local allowed = self.enumValues[definition.itemEnum]
                assert(allowed and allowed[item], "State " .. stateId .. " rejects set value: " .. tostring(item))
            end
        end
    elseif definition.type == "array" then
        assert(valueType == "table", "State " .. stateId .. " requires an array table")
        if definition.itemSchema == "memory_debt" then
            for _, item in ipairs(value) do
                validateMemoryDebt(item, self.enumValues)
            end
        end
    elseif definition.type == "object" then
        assert(valueType == "table", "State " .. stateId .. " requires an object table")
    elseif definition.type == "integer" then
        assert(valueType == "number" and value % 1 == 0, "State " .. stateId .. " requires an integer")
        if definition.range then
            assert(value >= definition.range.min and value <= definition.range.max,
                "State " .. stateId .. " is outside allowed range")
        end
    elseif definition.type == "semver" then
        assert(valueType == "string" and value:match("^%d+%.%d+%.%d+$"),
            "State " .. stateId .. " requires semver X.Y.Z")
    else
        error("Unsupported state type: " .. tostring(definition.type))
    end
    return true
end

function StateStore:Set(stateId, value)
    local definition = self:GetDefinition(stateId)
    assert(definition.scope == "campaign", "State is not campaign scoped: " .. stateId)
    self:Validate(stateId, value)
    self.values[stateId] = clone(value)
end

function StateStore:Clone()
    local copy = StateStore.New(self.registry)
    copy.values = clone(self.values)
    return copy
end

function StateStore:ReplaceFrom(candidate)
    assert(getmetatable(candidate) == StateStore, "Candidate must be a StateStore")
    self.values = clone(candidate.values)
end

return StateStore
