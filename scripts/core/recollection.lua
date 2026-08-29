local RecollectionRunner = {}
RecollectionRunner.__index = RecollectionRunner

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

function RecollectionRunner.new(store, bus, evaluator, recollectionDef)
    assert(store and bus and evaluator, "RecollectionRunner requires store, bus and evaluator")
    assert(type(recollectionDef) == "table" and type(recollectionDef.viewpoints) == "table",
        "RecollectionRunner requires viewpoints")
    local viewpoints = {}
    local keyViewpoints = {}
    for _, viewpoint in ipairs(recollectionDef.viewpoints) do
        assert(type(viewpoint.id) == "string" and viewpoint.id ~= "", "Viewpoint requires id")
        assert(type(viewpoint.observationId) == "string" and viewpoint.observationId ~= "",
            "Viewpoint requires observationId")
        assert(type(viewpoint.text) == "string" and viewpoint.text ~= "", "Viewpoint requires text")
        assert(type(viewpoint.sensoryResidue) == "table" and #viewpoint.sensoryResidue > 0,
            "Viewpoint requires sensory residue")
        assert(not viewpoints[viewpoint.id], "Duplicate viewpoint id: " .. viewpoint.id)
        viewpoints[viewpoint.id] = viewpoint
        if viewpoint.key == true then table.insert(keyViewpoints, viewpoint.id) end
    end
    assert(#keyViewpoints > 0, "Recollection requires key viewpoints")
    return setmetatable({
        store = store,
        bus = bus,
        evaluator = evaluator,
        definition = recollectionDef,
        viewpoints = viewpoints,
        keyViewpoints = keyViewpoints,
        active = false,
        currentId = nil,
        switchCount = 0,
    }, RecollectionRunner)
end

function RecollectionRunner:_ensureCompleted()
    local ok, completed = pcall(function() return self.store:get("local.ch01.viewpoints_completed") end)
    if not ok or type(completed) ~= "table" then self.store:set("local.ch01.viewpoints_completed", {}) end
end

function RecollectionRunner:_viewpoint(viewpointId)
    local viewpoint = self.viewpoints[viewpointId]
    assert(viewpoint, "Unknown recollection viewpoint: " .. tostring(viewpointId))
    return viewpoint
end

function RecollectionRunner:enter()
    self:_ensureCompleted()
    self.active = true
    self.currentId = self.currentId or self.definition.defaultViewpoint or self.keyViewpoints[1]
    return true
end

function RecollectionRunner:exit()
    self.active = false
    return true
end

function RecollectionRunner:isActive()
    return self.active
end

function RecollectionRunner:currentViewpoint()
    return self.currentId
end

function RecollectionRunner:switchViewpoint(viewpointId)
    assert(self.active, "Recollection is not active")
    self:_viewpoint(viewpointId)
    if self.currentId ~= viewpointId then self.switchCount = self.switchCount + 1 end
    self.currentId = viewpointId
    return clone(self.viewpoints[viewpointId])
end

function RecollectionRunner:observe()
    assert(self.active and self.currentId, "Recollection has no active viewpoint")
    return clone(self:_viewpoint(self.currentId))
end

function RecollectionRunner:completeViewpoint(viewpointId)
    assert(self.active, "Recollection is not active")
    self:_viewpoint(viewpointId)
    self:_ensureCompleted()
    local completed = self.store:get("local.ch01.viewpoints_completed")
    if not contains(completed, viewpointId) then
        table.insert(completed, viewpointId)
        self.store:set("local.ch01.viewpoints_completed", completed)
    end
    return true
end

function RecollectionRunner:allKeyViewpointsDone()
    self:_ensureCompleted()
    local completed = self.store:get("local.ch01.viewpoints_completed")
    for _, viewpointId in ipairs(self.keyViewpoints) do
        if not contains(completed, viewpointId) then return false end
    end
    return true
end

function RecollectionRunner:canExit()
    return true
end

function RecollectionRunner:canCompile()
    return true
end

function RecollectionRunner:switchCountValue()
    return self.switchCount
end

function RecollectionRunner:snapshot()
    local ok, completed = pcall(function() return self.store:get("local.ch01.viewpoints_completed") end)
    return {
        completed = clone(ok and completed or {}),
        active = self.active,
        currentId = self.currentId,
        switchCount = self.switchCount,
    }
end

function RecollectionRunner:restore(snapshot)
    assert(type(snapshot) == "table", "Invalid RecollectionRunner snapshot")
    self.store:set("local.ch01.viewpoints_completed", clone(snapshot.completed or {}))
    self.active = snapshot.active == true
    self.currentId = snapshot.currentId
    self.switchCount = snapshot.switchCount or 0
end

function RecollectionRunner.New(store, bus, evaluator, recollectionDef)
    return RecollectionRunner.new(store, bus, evaluator, recollectionDef)
end

return RecollectionRunner
