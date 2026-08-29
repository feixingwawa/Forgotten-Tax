local cjson = require("cjson")

local SaveManager = {}
SaveManager.__index = SaveManager

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function validSlot(slotId)
    return type(slotId) == "string" and string.match(slotId, "^[%w%-_]+$") ~= nil
end

function SaveManager.new(contracts, storage)
    assert(contracts and contracts.getDefinition and contracts.isKnownEvent, "SaveManager requires contracts")
    assert(storage and storage.write and storage.read and storage.exists and storage.list, "SaveManager requires storage")
    return setmetatable({ contracts = contracts, storage = storage, schemaVersion = "1.0.0" }, SaveManager)
end

function SaveManager:_path(slotId)
    assert(validSlot(slotId), "Invalid save slot")
    return "saves/" .. slotId .. ".json"
end

function SaveManager:createSnapshot(context)
    local values = context.store:snapshot()
    return {
        meta = { schemaVersion = self.schemaVersion, canonRevision = "R1" },
        progress = clone(values.campaign),
        values = values,
        eventLog = context.bus:snapshot(),
        runtime = {
            dialogue = context.runners.dialogue:snapshot(),
            investigation = context.runners.investigation:snapshot(),
            recollection = context.runners.recollection:snapshot(),
            compilation = context.runners.compilation:snapshot(),
        },
        achievementLedger = clone(context.achievementLedger or {}),
    }
end

function SaveManager:_validateValues(values)
    assert(type(values) == "table" and type(values.campaign) == "table" and type(values.localValues) == "table",
        "Invalid saved state values")
    for stateId in pairs(values.campaign) do
        local definition = self.contracts:getDefinition(stateId)
        assert(definition.scope == "campaign", "Saved campaign contains local state: " .. stateId)
    end
    for stateId in pairs(values.localValues) do
        local definition = self.contracts:getDefinition(stateId)
        assert(definition.scope == "local", "Saved local values contain campaign state: " .. stateId)
    end
end

function SaveManager:_validateEventLog(eventLog)
    assert(type(eventLog) == "table" and type(eventLog.entries) == "table" and type(eventLog.seen) == "table",
        "Invalid saved event log")
    for _, entry in ipairs(eventLog.entries) do
        assert(type(entry.eventName) == "string" and self.contracts:isKnownEvent(entry.eventName),
            "Unknown saved event")
        assert(type(entry.checkpoint) == "string" and entry.checkpoint ~= "", "Saved event requires checkpoint")
    end
end

function SaveManager:_validateRuntime(snapshot, values)
    assert(type(snapshot) == "table", "Invalid saved runtime")
    assert(type(snapshot.dialogue) == "table" and type(snapshot.investigation) == "table"
        and type(snapshot.recollection) == "table" and type(snapshot.compilation) == "table", "Incomplete saved runtime")
    local localValues = values.localValues
    if snapshot.investigation.clues then
        assert(cjson.encode(snapshot.investigation.clues) == cjson.encode(localValues["local.ch01.clues"] or {}),
            "Investigation runtime conflicts with local clues")
    end
    if snapshot.recollection.completed then
        assert(cjson.encode(snapshot.recollection.completed) == cjson.encode(localValues["local.ch01.viewpoints_completed"] or {}),
            "Recollection runtime conflicts with completed viewpoints")
    end
end

function SaveManager:validate(saveGame)
    local ok, err = pcall(function()
        assert(type(saveGame) == "table" and type(saveGame.meta) == "table", "Invalid save game")
        assert(saveGame.meta.schemaVersion == self.schemaVersion, "Unsupported save schema")
        assert(saveGame.meta.canonRevision == "R1", "Incompatible canon revision")
        self:_validateValues(saveGame.values)
        self:_validateEventLog(saveGame.eventLog)
        self:_validateRuntime(saveGame.runtime, saveGame.values)
        assert(type(saveGame.achievementLedger) == "table", "Invalid achievement ledger")
    end)
    return ok, err and tostring(err) or nil
end

function SaveManager:save(slotId, context)
    local saveGame = self:createSnapshot(context)
    local valid, err = self:validate(saveGame)
    if not valid then return false, err end
    local encoded = cjson.encode(saveGame)
    local ok, writeErr = self.storage:write(self:_path(slotId), encoded)
    if not ok then return false, tostring(writeErr or "Save write failed") end
    return true
end

function SaveManager:restoreSnapshot(saveGame, context)
    local valid, err = self:validate(saveGame)
    if not valid then return false, err end
    local before = self:createSnapshot(context)
    local ok, restoreErr = pcall(function()
        context.store:restore(clone(saveGame.values))
        context.bus:restore(clone(saveGame.eventLog))
        context.runners.dialogue:restore(clone(saveGame.runtime.dialogue))
        context.runners.investigation:restore(clone(saveGame.runtime.investigation))
        context.runners.recollection:restore(clone(saveGame.runtime.recollection))
        context.runners.compilation:restore(clone(saveGame.runtime.compilation))
    end)
    if not ok then
        context.store:restore(before.values)
        context.bus:restore(before.eventLog)
        context.runners.dialogue:restore(before.runtime.dialogue)
        context.runners.investigation:restore(before.runtime.investigation)
        context.runners.recollection:restore(before.runtime.recollection)
        context.runners.compilation:restore(before.runtime.compilation)
        return false, tostring(restoreErr)
    end
    return true
end

function SaveManager:load(slotId, context)
    local raw = self.storage:read(self:_path(slotId))
    if not raw then return false, "Save slot not found" end
    local ok, saveGame = pcall(cjson.decode, raw)
    if not ok then return false, "Save data is corrupted" end
    return self:restoreSnapshot(saveGame, context)
end

function SaveManager:listSlots()
    local slots = {}
    for _, path in ipairs(self.storage:list()) do
        local slot = string.match(path, "^saves/([%w%-_]+)%.json$")
        if slot then table.insert(slots, slot) end
    end
    table.sort(slots)
    return slots
end

return SaveManager
