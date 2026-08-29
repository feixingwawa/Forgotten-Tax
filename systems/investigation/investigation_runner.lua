local InvestigationRunner = {}
InvestigationRunner.__index = InvestigationRunner

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

function InvestigationRunner.New(deps)
    assert(deps and deps.store and deps.evidence_store, "InvestigationRunner requires store and evidence_store")
    return setmetatable({ store = deps.store, evidence_store = deps.evidence_store, hotspots = clone(deps.hotspots or {}), collected = {} }, InvestigationRunner)
end

function InvestigationRunner:IsVisible(id)
    return self.hotspots[id] ~= nil
end

function InvestigationRunner:Interact(id)
    local hotspot = self.hotspots[id]
    if not hotspot then return { ok = false, err = { code = "UNKNOWN_HOTSPOT", id = id } } end
    if self.collected[id] then return { ok = false, err = { code = "ALREADY_COLLECTED", id = id } } end
    local result = self.evidence_store:AddEvidence(hotspot.evidence_id, hotspot.evidence)
    if result.ok then self.collected[id] = true end
    return result
end

function InvestigationRunner:Collected()
    return clone(self.collected)
end

function InvestigationRunner:SuggestContradiction(a, b)
    return { ok = true, prompt = "这两条证据提到的时间段有交集；是否手动标记矛盾", a = a, b = b }
end

function InvestigationRunner:MarkContradiction(a, b, annotation)
    return self.evidence_store:MarkContradiction(a, b, annotation)
end

return InvestigationRunner
