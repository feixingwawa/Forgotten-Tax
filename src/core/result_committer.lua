local ResultCommitter = {}
ResultCommitter.__index = ResultCommitter

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function merge(target, source)
    for key, value in pairs(source or {}) do target[key] = value end
end

local function errorReport(err, rollback)
    return { ok = false, report = { writes_applied = {}, events_fired = {}, rollback_used = rollback == true, errors = { err } } }
end

local function validateWrite(store, definition, value)
    if definition.type == "enum" then
        local allowed = definition.values or (definition.enum and store.contract.enums[definition.enum] and store.contract.enums[definition.enum].values) or {}
        for _, option in ipairs(allowed) do
            if option == value then return nil end
        end
        return { code = "INVALID_ENUM", id = definition.state_id, value = value, allowed = allowed }
    end
    if (definition.type == "integer" or definition.type == "object" or definition.type == "array<object>") and value == nil then
        return { code = "INVALID_TYPE", id = definition.state_id, value = value }
    end
    return nil
end

function ResultCommitter.New(contract, store, bus)
    return setmetatable({ contract = contract, store = store, bus = bus }, ResultCommitter)
end

function ResultCommitter:_resolveValue(chapterId, stateId, outcome)
    local short = stateId:match("^chapter%." .. chapterId:lower() .. "%.(.+)$")
    if short and outcome[short] ~= nil then return outcome[short] end
    return outcome[stateId]
end

function ResultCommitter:_validate(chapterId, outcome)
    local chapter = self.contract.outcome_contracts[chapterId]
    if not chapter then return nil, { code = "UNKNOWN_CHAPTER", id = chapterId } end
    for _, stateId in ipairs(chapter.inputs and chapter.inputs.required or {}) do
        if outcome[stateId] == nil then return nil, { code = "MISSING_REQUIRED_INPUT", id = stateId } end
    end
    local writes = {}
    for _, stateId in ipairs(chapter.writes or {}) do
        if stateId ~= "progress.completed_chapters" then
            local value = self:_resolveValue(chapterId, stateId, outcome)
            if value == nil then return nil, { code = "MISSING_WRITE", id = stateId } end
            local definition = self.contract.states[stateId]
            if not definition then return nil, { code = "UNREGISTERED_STATE", id = stateId } end
            local writeError = validateWrite(self.store, definition, value)
            if writeError then return nil, writeError end
            writes[stateId] = value
        end
    end
    return { chapter = chapter, writes = writes }, nil
end

function ResultCommitter:TryCommitChapter(chapterId, outcome)
    local storeSnapshot, busSnapshot = self.store:Snapshot(), self.bus:Snapshot()
    local report = { writes_applied = {}, events_fired = {}, rollback_used = false }
    local candidate, validationError = self:_validate(chapterId, outcome or {})
    self.store:Restore(storeSnapshot)
    if validationError then return errorReport(validationError, false) end
    local ok, runtimeError = pcall(function()
        for stateId, value in pairs(candidate.writes) do
            local result = self.store:Set(stateId, value)
            if not result.ok then error(result.err) end
            report.writes_applied[stateId] = clone(value)
        end
        local completed = self.store:Get("progress.completed_chapters").value or {}
        table.insert(completed, chapterId)
        local result = self.store:Set("progress.completed_chapters", completed)
        if not result.ok then error(result.err) end
        report.writes_applied["progress.completed_chapters"] = clone(completed)
        for stateId, value in pairs(candidate.writes) do
            local definition = self.contract.states[stateId]
            for _, eventId in ipairs(definition.writes or {}) do
                if self.contract.events[eventId] then
                    local eventResult = self.bus:Publish(eventId, { state_id = stateId, value = clone(value) })
                    if not eventResult.ok then error(eventResult.err) end
                    table.insert(report.events_fired, eventId)
                end
            end
        end
    end)
    if not ok then
        self.store:Restore(storeSnapshot)
        self.bus:Restore(busSnapshot)
        report.rollback_used = true
        report.errors = { runtimeError }
        return { ok = false, report = report }
    end
    return { ok = true, report = report }
end

return ResultCommitter
