local EvidenceStore = {}
EvidenceStore.__index = EvidenceStore

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

function EvidenceStore.New(contract, store, bus)
    assert(contract and contract.states and contract.events, "EvidenceStore requires contract")
    return setmetatable({ contract = contract, store = store, bus = bus, evidence = {}, contradictions = {} }, EvidenceStore)
end

function EvidenceStore:AddEvidence(id, data)
    if self.evidence[id] then return { ok = false, err = { code = "DUPLICATE_EVIDENCE", id = id } } end
    for _, tag in ipairs(data.tags or {}) do
        if not self.contract.states[tag] then return { ok = false, err = { code = "UNREGISTERED_STATE_TAG", id = tag } } end
    end
    self.evidence[id] = { id = id, source = data.source, text = data.text, tags = clone(data.tags or {}), chapter_source = data.chapter_source, status = "unexamined" }
    local published = self.bus:Publish("Evidence.CarriedOut", { evidence_id = id })
    if not published.ok and published.err.code ~= "DUPLICATE_PERSISTENT" then self.evidence[id] = nil; return published end
    return { ok = true, evidence = clone(self.evidence[id]) }
end

function EvidenceStore:MarkContradiction(a, b, annotation)
    if not self.evidence[a] or not self.evidence[b] then return { ok = false, err = { code = "UNKNOWN_EVIDENCE" } } end
    if a == b then return { ok = false, err = { code = "SAME_EVIDENCE" } } end
    local entry = { a = a, b = b, annotation = annotation or "", player_marked = true }
    self.contradictions[#self.contradictions + 1] = entry
    self.evidence[a].status = "contradiction_marked"
    self.evidence[b].status = "contradiction_marked"
    local tags = self.store:Get("constitution.evidence_tags").value or {}
    local list = {}
    for _, tag in ipairs(tags) do list[#list + 1] = tag end
    list[#list + 1] = "contradiction:" .. a .. ":" .. b
    self.store:Set("constitution.evidence_tags", list)
    local published = self.bus:Publish("Evidence.CarriedOut", { evidence_id = a, contradiction = b, annotation = annotation or "" })
    if not published.ok and published.err.code ~= "DUPLICATE_PERSISTENT" then self.contradictions[#self.contradictions] = nil; return published end
    return { ok = true }
end

function EvidenceStore:GetBoard()
    return { evidence = clone(self.evidence), contradictions = clone(self.contradictions) }
end

return EvidenceStore
