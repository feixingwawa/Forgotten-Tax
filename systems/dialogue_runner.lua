local DialogueRunner = {}
DialogueRunner.__index = DialogueRunner

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function addViolation(list, kind, id, location)
    list[#list + 1] = { kind = kind, id = id, location = location }
end

function DialogueRunner.New(deps)
    return setmetatable({ store = deps.store, bus = deps.bus, evaluator = deps.evaluator, graph = nil, current_id = nil, visited = {}, violations = {} }, DialogueRunner)
end

function DialogueRunner:_scan(value, location, violations)
    if type(value) ~= "table" then return end
    for key, child in pairs(value) do
        local childLocation = location .. "." .. tostring(key)
        if key == "set_state" then
            if not self.store:Has(child) then addViolation(violations, "UNREGISTERED_STATE", child, childLocation) end
        elseif key == "publish_event" or key == "on_enter" or key == "on_enter_publish" then
            if not self.bus.contract.events[child] then addViolation(violations, "UNREGISTERED_EVENT", child, childLocation) end
        elseif key == "conditions" then
            self:_scanCondition(child, childLocation, violations)
        else
            self:_scan(child, childLocation, violations)
        end
    end
end

function DialogueRunner:_scanCondition(expr, location, violations)
    if type(expr) ~= "table" then return end
    if type(expr[2]) == "string" and not self.store:Has(expr[2]) then addViolation(violations, "UNREGISTERED_STATE", expr[2], location) end
    for key, child in pairs(expr) do if type(child) == "table" then self:_scanCondition(child, location .. "." .. tostring(key), violations) end end
end

function DialogueRunner:LoadGraph(graph)
    local violations = {}
    for id, node in pairs(graph.nodes or {}) do self:_scan(node, "nodes." .. tostring(id), violations) end
    self.graph = graph; self.violations = violations
    return { ok = #violations == 0, violations = violations }
end

function DialogueRunner:Start()
    self.current_id = self.graph.start
    self.visited = { self.current_id }
    return self:DebugCurrent()
end

function DialogueRunner:DebugCurrent()
    local node = clone(self.graph.nodes[self.current_id])
    node.id = self.current_id
    return node
end

function DialogueRunner:_apply(node, choice)
    local storeSnapshot, busSnapshot = self.store:Snapshot(), self.bus:Snapshot()
    for _, effect in ipairs(choice.effects or node.effects or {}) do
        if effect.set_state then
            local result = self.store:Set(effect.set_state, effect.value)
            if not result.ok then self.store:Restore(storeSnapshot); self.bus:Restore(busSnapshot); return result end
        elseif effect.publish_event then
            local result = self.bus:Publish(effect.publish_event, effect.payload or {})
            if not result.ok then self.store:Restore(storeSnapshot); self.bus:Restore(busSnapshot); return result end
        end
    end
    if node.on_enter_publish then
        local result = self.bus:Publish(node.on_enter_publish, {})
        if not result.ok then self.store:Restore(storeSnapshot); self.bus:Restore(busSnapshot); return result end
    end
    return { ok = true }
end

function DialogueRunner:Choose(index)
    local node = self.graph.nodes[self.current_id]
    local choice = (node.choices or {})[index]
    if not choice then return { ok = false, err = { code = "INVALID_CHOICE" } } end
    if choice.conditions then
        local allowed, err = self.evaluator:Eval(choice.conditions)
        if err or not allowed then return { ok = false, err = err or { code = "CONDITION_NOT_MET" } } end
    end
    local applied = self:_apply(node, choice)
    if not applied.ok then return applied end
    self.current_id = choice.target
    self.visited[#self.visited + 1] = self.current_id
    return { ok = true, id = self.current_id, node = self:DebugCurrent() }
end

function DialogueRunner:DebugState()
    return { current_id = self.current_id, visited_ids = clone(self.visited), last_violations = clone(self.violations) }
end

return DialogueRunner
