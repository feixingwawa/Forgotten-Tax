local ConditionEvaluator = {}

local function resultError(code, id)
    return nil, { code = code, id = id }
end

local function get(reader, id)
    if reader.Has and not reader:Has(id) then return nil, { code = "UNREGISTERED_IN_EXPR", id = id } end
    local result = reader:Get(id)
    if type(result) == "table" and result.ok == false then return nil, result.err end
    if type(result) == "table" and result.ok == true then return result.value, nil end
    return result, nil
end

local function contains(values, value)
    for _, item in ipairs(values or {}) do if item == value then return true end end
    return false
end

function ConditionEvaluator.Eval(expr, reader)
    if type(expr) ~= "table" then return resultError("INVALID_EXPR") end
    local op = expr[1]
    if op == "equals" or op == "any_of" then
        local actual, err = get(reader, expr[2])
        if err then return nil, err end
        if op == "equals" then return actual == expr[3] end
        return contains(expr[3], actual)
    elseif op == "not" then
        local value, err = ConditionEvaluator.Eval(expr[2], reader)
        if err then return nil, err end
        return not value
    elseif op == "and" or op == "or" then
        local list = expr[2] or {}
        if op == "and" then
            for _, child in ipairs(list) do
                local value, err = ConditionEvaluator.Eval(child, reader)
                if err then return nil, err end
                if not value then return false end
            end
            return true
        end
        for _, child in ipairs(list) do
            local value, err = ConditionEvaluator.Eval(child, reader)
            if err then return nil, err end
            if value then return true end
        end
        return false
    end
    return resultError("INVALID_EXPR")
end

function ConditionEvaluator.new(store)
    assert(store and store.Get, "ConditionEvaluator requires StateStore")
    return setmetatable({ store = store }, { __index = ConditionEvaluator })
end

function ConditionEvaluator:eval(expr)
    return ConditionEvaluator.Eval(expr, {
        Get = function(_, id) return self.store:Get(id) end,
        Has = function(_, id) return self.store:Has(id) end,
    })
end

return ConditionEvaluator
