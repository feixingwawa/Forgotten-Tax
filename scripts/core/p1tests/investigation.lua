local InvestigationRunner = {}
InvestigationRunner.__index = InvestigationRunner

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do
        copy[clone(key, seen)] = clone(item, seen)
    end
    return copy
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

function InvestigationRunner.new(store, bus, evaluator, sceneDef)
    assert(store and bus and evaluator, "InvestigationRunner requires store, bus and evaluator")
    assert(type(sceneDef) == "table" and type(sceneDef.hotspots) == "table",
        "InvestigationRunner requires scene hotspots")

    local hotspots = {}
    for _, hotspot in ipairs(sceneDef.hotspots) do
        assert(type(hotspot.id) == "string" and hotspot.id ~= "", "Hotspot requires id")
        assert(type(hotspot.evidenceId) == "string" and hotspot.evidenceId ~= "", "Hotspot requires evidenceId")
        assert(hotspot.reliability == "OBSERVED" or hotspot.reliability == "HEARD"
            or hotspot.reliability == "RECONSTRUCTED" or hotspot.reliability == "INFERRED",
            "Hotspot reliability is invalid: " .. hotspot.id)
        assert(not hotspots[hotspot.id], "Duplicate hotspot id: " .. hotspot.id)
        hotspots[hotspot.id] = hotspot
    end

    local runner = setmetatable({
        store = store,
        bus = bus,
        evaluator = evaluator,
        sceneDef = sceneDef,
        hotspots = hotspots,
        collectedEvidence = {},
        archivedEvidence = {},
    }, InvestigationRunner)
    runner:_ensureClues()
    return runner
end

function InvestigationRunner:_ensureClues()
    local ok = pcall(function() self.store:get("local.ch01.clues") end)
    if not ok then
        self.store:set("local.ch01.clues", {})
    end
end

function InvestigationRunner:_hotspot(hotspotId)
    local hotspot = self.hotspots[hotspotId]
    assert(hotspot, "Unknown investigation hotspot: " .. tostring(hotspotId))
    return hotspot
end

function InvestigationRunner:isVisible(hotspotId)
    local hotspot = self:_hotspot(hotspotId)
    if not hotspot.visibleConditions then return true end
    return self.evaluator:eval(hotspot.visibleConditions)
end

function InvestigationRunner:status(hotspotId)
    local hotspot = self:_hotspot(hotspotId)
    if self.archivedEvidence[hotspot.evidenceId] then return "archived" end
    if self.collectedEvidence[hotspot.evidenceId]
        or contains(self.store:get("local.ch01.clues"), hotspot.evidenceId) then
        return "investigated"
    end
    if self:isVisible(hotspotId) then return "observable" end
    return "undiscovered"
end

function InvestigationRunner:archive(evidenceId)
    assert(type(evidenceId) == "string" and evidenceId ~= "", "Evidence id is required")
    assert(contains(self.store:get("local.ch01.clues"), evidenceId),
        "Evidence has not been investigated: " .. evidenceId)
    self.archivedEvidence[evidenceId] = true
end

function InvestigationRunner:interact(hotspotId)
    local hotspot = self:_hotspot(hotspotId)
    if not self:isVisible(hotspotId) then return nil end

    self:_ensureClues()
    local clues = self.store:get("local.ch01.clues")
    if self.collectedEvidence[hotspot.evidenceId] or contains(clues, hotspot.evidenceId) then
        return nil
    end

    table.insert(clues, hotspot.evidenceId)
    self.store:set("local.ch01.clues", clues)
    local evidence = {
        id = hotspot.evidenceId,
        reliability = hotspot.reliability,
        supports = clone(hotspot.supports or {}),
        contradicts = clone(hotspot.contradicts or {}),
    }
    self.collectedEvidence[hotspot.evidenceId] = evidence
    return clone(evidence)
end

function InvestigationRunner:collected()
    local evidenceIds = {}
    for _, hotspot in ipairs(self.sceneDef.hotspots) do
        if self.collectedEvidence[hotspot.evidenceId]
            or contains(self.store:get("local.ch01.clues"), hotspot.evidenceId) then
            table.insert(evidenceIds, hotspot.evidenceId)
        end
    end
    return clone(evidenceIds)
end

function InvestigationRunner:snapshot()
    return {
        clues = clone(self.store:get("local.ch01.clues")),
        collectedEvidence = clone(self.collectedEvidence),
        archivedEvidence = clone(self.archivedEvidence),
    }
end

function InvestigationRunner:restore(snapshot)
    assert(type(snapshot) == "table" and type(snapshot.clues) == "table"
        and type(snapshot.collectedEvidence) == "table"
        and type(snapshot.archivedEvidence) == "table", "Invalid InvestigationRunner snapshot")
    self.store:set("local.ch01.clues", clone(snapshot.clues))
    self.collectedEvidence = clone(snapshot.collectedEvidence)
    self.archivedEvidence = clone(snapshot.archivedEvidence)
end

function InvestigationRunner.New(store, bus, evaluator, sceneDef)
    return InvestigationRunner.new(store, bus, evaluator, sceneDef)
end

return InvestigationRunner
