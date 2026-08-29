local CompilationRunner = {}
CompilationRunner.__index = CompilationRunner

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

local function debtWeight(detailId)
    return ({ DOOR_SOUND = 0.40, PLEA = 0.55, NAME = 0.65, PROMISE = 0.60, FIRE_SOURCE = 0.75, EMBRACE = 0.35 })[detailId]
end

function CompilationRunner.new(store, bus, evaluator, chapterContract, compilationDef)
    assert(store and bus and evaluator, "CompilationRunner requires store, bus and evaluator")
    assert(type(chapterContract) == "table" and chapterContract.chapterId == "CH01", "CompilationRunner requires CH01 contract")
    assert(type(compilationDef) == "table" and type(compilationDef.frameworks) == "table"
        and type(compilationDef.details) == "table", "CompilationRunner requires content")
    return setmetatable({
        store = store, bus = bus, evaluator = evaluator,
        contract = chapterContract, definition = compilationDef,
        framework = nil, detail = nil, locked = false,
    }, CompilationRunner)
end

function CompilationRunner:availableFrameworks()
    local result = {}
    for _, framework in ipairs(self.definition.frameworks) do table.insert(result, framework.id) end
    return clone(result)
end

function CompilationRunner:selectFramework(frameworkId)
    assert(not self.locked, "Compilation framework is locked")
    for _, framework in ipairs(self.definition.frameworks) do
        if framework.id == frameworkId then self.framework = frameworkId; return true end
    end
    error("Unknown compilation framework: " .. tostring(frameworkId))
end

function CompilationRunner:frameworkLocked() return self.locked end
function CompilationRunner:selectedFramework() return self.framework end
function CompilationRunner:selectedDetail() return self.detail end

function CompilationRunner:details()
    return clone(self.definition.details)
end

function CompilationRunner:hasEvidenceWarning()
    if not self.framework then return true end
    local selected
    for _, framework in ipairs(self.definition.frameworks) do if framework.id == self.framework then selected = framework end end
    local ok, clues = pcall(function() return self.store:get("local.ch01.clues") end)
    if not ok or type(clues) ~= "table" then
        clues = {}
        self.store:set("local.ch01.clues", clues)
    end
    return #clues < selected.minimumEvidence
end

function CompilationRunner:eraseDetail(detailId)
    assert(not self.locked, "Compilation detail is locked")
    assert(self.framework, "Select a framework before erasing detail")
    assert(debtWeight(detailId), "Unknown compilation detail: " .. tostring(detailId))
    self.detail = detailId
    self.locked = true
    return true
end

function CompilationRunner:remainingBudget()
    if self.framework == "TEMPORARY_SEAL" then return 24 end
    return 32
end

function CompilationRunner:canArchive()
    return self.framework ~= nil and self.detail ~= nil and self.locked
end

function CompilationRunner:canCompile() return true end

function CompilationRunner:_debt()
    local weight = debtWeight(self.detail)
    local clues = self.store:get("local.ch01.clues")
    local completeness = math.min(1, #clues / 3)
    local conflict = self.framework == "PUBLIC_WITNESS" and 1.15 or (self.framework == "RETURN_OWNER" and 1.0 or 1.0)
    local intensity = weight * (1 + completeness * 0.35) * conflict
    return {
        debt_id = "CH01_" .. self.detail,
        source_chapter = "CH01",
        source_anchor_id = self.detail,
        detail_id = self.detail,
        tag = self.definition.detailTags[self.detail] or "SILENCE",
        intensity = math.min(1, intensity),
        channels = { "dialogue", "subtitle" },
        permanent = true,
        accessibility_fallback_key = "CH01_DEBT_" .. self.detail,
    }
end

function CompilationRunner:archive()
    assert(self:canArchive(), "Compilation requires framework and erased detail")
    local writes = {
        ["chapter.ch01.compilation.framework"] = self.framework,
        ["chapter.ch01.compilation.erased_detail"] = self.detail,
        ["chapter.ch01.carried_evidence"] = self.definition.defaultCarriedEvidence,
        ["chapter.ch01.entry_mode"] = self.definition.defaultEntryMode,
        ["relationship.wen_xu.stance"] = self.definition.defaultStance,
        ["relationship.zhou_yuan.stance"] = self.definition.defaultStance,
        ["memory.debts"] = { self:_debt() },
    }
    return {
        chapter = "CH01",
        core_facts = clone(self.contract.guarantees),
        campaign_writes = writes,
    }
end

function CompilationRunner:snapshot()
    return { framework = self.framework, detail = self.detail, locked = self.locked }
end

function CompilationRunner:restore(snapshot)
    assert(type(snapshot) == "table", "Invalid CompilationRunner snapshot")
    self.framework, self.detail, self.locked = snapshot.framework, snapshot.detail, snapshot.locked == true
end

function CompilationRunner.New(store, bus, evaluator, chapterContract, compilationDef)
    return CompilationRunner.new(store, bus, evaluator, chapterContract, compilationDef)
end

return CompilationRunner
