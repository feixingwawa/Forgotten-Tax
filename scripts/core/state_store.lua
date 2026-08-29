local StateStore = {}
StateStore.__index = StateStore

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do if value == expected then return true end end
    return false
end

local function errorResult(code, fields)
    local err = { code = code }
    for key, value in pairs(fields or {}) do err[key] = clone(value) end
    return { ok = false, err = err }
end

function StateStore.New(contract)
    return setmetatable({ contract = contract, values = {} }, StateStore)
end

function StateStore:_definition(id)
    return self.contract.states[id]
end

function StateStore:_validate(definition, value)
    if definition.type == "enum" then
        local allowed = definition.allowedValues or definition.values
        if not contains(allowed, value) then return errorResult("INVALID_ENUM", { id = definition.stateId or definition.state_id, value = value, allowed = allowed }) end
    elseif definition.type == "integer" then
        local range = definition.range or {}
        if type(value) ~= "number" or value % 1 ~= 0 or (range.min and value < range.min) or (range.max and value > range.max) then
            return errorResult("INVALID_TYPE", { id = definition.stateId or definition.state_id, value = value })
        end
    elseif definition.type == "set<chapter_id>" or definition.type == "set<string>" or definition.type == "set" then
        if type(value) ~= "table" then return errorResult("INVALID_TYPE", { id = definition.stateId or definition.state_id, value = value }) end
    elseif definition.type == "array<object>" or definition.type == "array" or definition.type == "object" then
        if type(value) ~= "table" then return errorResult("INVALID_TYPE", { id = definition.stateId or definition.state_id, value = value }) end
    end
    return { ok = true }
end

function StateStore:Set(id, value)
    local definition = self:_definition(id)
    if not definition then return errorResult("UNREGISTERED_STATE", { id = id }) end
    local valid = self:_validate(definition, value)
    if not valid.ok then return valid end
    local old = self.values[id]
    if definition.irreversible == true and old ~= nil then
        if old == value then return { ok = true } end
        return errorResult("IRREVERSIBLE_CHANGE", { id = id, old = old, new = value })
    end
    self.values[id] = clone(value)
    return { ok = true }
end

function StateStore:Get(id)
    local definition = self:_definition(id)
    if not definition then return errorResult("UNREGISTERED_STATE", { id = id }) end
    local value = self.values[id]
    if value == nil then value = clone(definition.defaultValue) end
    return { ok = true, value = clone(value) }
end

function StateStore:Snapshot()
    return clone(self.values)
end

function StateStore:Restore(snapshot)
    if type(snapshot) ~= "table" then return errorResult("INVALID_SNAPSHOT") end
    self.values = clone(snapshot)
    return { ok = true }
end

function StateStore:Has(id)
    return self:_definition(id) ~= nil
end

function StateStore.new(contract)
    return StateStore.New(contract)
end

function StateStore:get(id)
    local result = self:Get(id)
    if not result.ok then error(result.err.code .. ": " .. tostring(id)) end
    return result.value
end

function StateStore:set(id, value)
    local result = self:Set(id, value)
    if not result.ok then error(result.err.code .. ": " .. tostring(id)) end
    return result
end

function StateStore:snapshot()
    return self:Snapshot()
end

function StateStore:restore(snapshot)
    return self:Restore(snapshot)
end

return StateStore
