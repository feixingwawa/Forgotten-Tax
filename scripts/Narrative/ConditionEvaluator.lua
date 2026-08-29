local ConditionEvaluator = {}

local function countValues(value)
    local count = 0
    for _ in pairs(value) do
        count = count + 1
    end
    return count
end

local function contains(value, expected)
    if type(value) ~= "table" then
        return false
    end
    for _, item in ipairs(value) do
        if item == expected then
            return true
        end
    end
    return value[expected] == true
end

function ConditionEvaluator.Evaluate(condition, store)
    assert(type(condition) == "table", "Condition must be a table")
    assert(type(store) == "table" and type(store.Get) == "function", "Condition requires StateStore")
    local op = condition.op

    if op == "equals" then
        assert(type(condition.stateId) == "string", "equals requires stateId")
        store:GetDefinition(condition.stateId)
        return store:Get(condition.stateId) == condition.value
    elseif op == "contains" then
        assert(type(condition.stateId) == "string", "contains requires stateId")
        store:GetDefinition(condition.stateId)
        return contains(store:Get(condition.stateId), condition.value)
    elseif op == "atLeast" then
        assert(type(condition.stateId) == "string", "atLeast requires stateId")
        assert(type(condition.value) == "number", "atLeast requires numeric value")
        store:GetDefinition(condition.stateId)
        local value = store:Get(condition.stateId)
        if type(value) == "number" then
            return value >= condition.value
        end
        if type(value) == "table" then
            return countValues(value) >= condition.value
        end
        error("atLeast requires an integer or collection state: " .. condition.stateId)
    elseif op == "has" then
        assert(type(condition.stateId) == "string", "has requires stateId")
        store:GetDefinition(condition.stateId)
        local value = store:Get(condition.stateId)
        if type(value) == "table" then
            return next(value) ~= nil
        end
        return value ~= nil
    elseif op == "all" then
        assert(type(condition.children) == "table", "all requires children")
        for _, child in ipairs(condition.children) do
            if not ConditionEvaluator.Evaluate(child, store) then
                return false
            end
        end
        return true
    elseif op == "any" then
        assert(type(condition.children) == "table", "any requires children")
        for _, child in ipairs(condition.children) do
            if ConditionEvaluator.Evaluate(child, store) then
                return true
            end
        end
        return false
    elseif op == "not" then
        assert(type(condition.child) == "table", "not requires child")
        return not ConditionEvaluator.Evaluate(condition.child, store)
    end

    error("Unsupported condition operator: " .. tostring(op))
end

return ConditionEvaluator
