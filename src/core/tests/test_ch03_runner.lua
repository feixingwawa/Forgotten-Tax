local T = require("core.tests.minitest_p1")
local Reader = require("systems.ch03_input_reader")
local CH03 = require("systems.ch03_runner")

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function newStore(decree, custodian)
    local values = {
        ["chapter.ch02.decree"] = decree,
        ["chapter.ch02.record_custodian"] = custodian,
        ["chapter.ch01.carried_evidence"] = {},
        ["relationship.wen_xu.stance"] = "GUARDED",
        ["relationship.luo_fei.stance"] = "GUARDED",
        ["memory.debts"] = {},
        ["progress.completed_chapters"] = { "CH00", "CH01", "CH02" },
    }
    return {
        values = values,
        Get = function(self, key) return { ok = true, value = clone(self.values[key]) } end,
        Set = function(self, key, value) self.values[key] = clone(value); return { ok = true } end,
        Snapshot = function(self) return clone(self.values) end,
        Restore = function(self, snapshot) self.values = clone(snapshot); return { ok = true } end,
    }
end

local function newBus()
    local bus = { events = {}, published = {} }
    function bus:Publish(id, payload)
        table.insert(self.events, { id = id, payload = clone(payload or {}) })
        self.published[id] = true
        return { ok = true }
    end
    function bus:Snapshot() return { events = clone(self.events), published = clone(self.published) } end
    function bus:Restore(snapshot) self.events = clone(snapshot.events); self.published = clone(snapshot.published); return { ok = true } end
    return bus
end

local function runPath(decree, custodian, identity, policy, authority)
    local store = newStore(decree, custodian)
    local bus = newBus()
    local reader = Reader.New(store)
    local runner = CH03.New(store, bus, reader)
    T.assert_eq(runner:State().node, "C00")
    runner:Start()
    runner:ContactFirstPerson(custodian == "CENYAO" and "CENYAO" or custodian == "SHENG_LU" and "SHENG_LU" or "LUOFEI")
    runner:ReviewOldTaxRecords()
    T.assert_eq(runner:State().node, "C02")
    runner:RecognizeIdentity(identity)
    T.assert_eq(store.values["chapter.ch03.identity_recognition"], identity)
    runner:NegotiateReturnPolicy(policy, "EXPLICIT")
    runner:AssignStopAuthority(authority)
    runner:CloseCohabitationSession()
    runner:WrapUp()
    T.assert_true(store.values["chapter.ch03.identity_recognition"] ~= nil)
    T.assert_true(store.values["chapter.ch03.return_policy"] ~= nil)
    T.assert_true(store.values["chapter.ch03.supported_petitioner"] ~= nil)
    T.assert_true(store.values["chapter.ch03.stop_authority"] ~= nil)
    T.assert_true(store.values["cohabitation.session_history"] ~= nil)
    T.assert_true(store.values["progress.completed_chapters"] ~= nil)
    local snapshot = runner:State()
    snapshot.supported_petitioner = "MUTATED"
    T.assert_true(store.values["chapter.ch03.supported_petitioner"] ~= "MUTATED")
    return bus
end

T.describe("CH03 runner custodian routes", function()
    T.it("PUBLIC_EVIDENCE + LUOFEI", function()
        local bus = runPath("PUBLIC_EVIDENCE", "LUOFEI", "SINGLE_IDENTITY", "SEALED_ARCHIVE", "WEN_XU")
        T.assert_true(bus.published["Chapter03.CohabitationCoreFactConfirmed"])
        T.assert_true(bus.published["Chapter03.IdentityRecognized"])
    end)
    T.it("COMMON_LICENSE + CENYAO", function()
        runPath("COMMON_LICENSE", "CENYAO", "COHABITED_IDENTITY", "LIMITED_COHABITATION", "LIN_CHE")
    end)
    T.it("PRIVATE_RETURN + SHENG_LU", function()
        runPath("PRIVATE_RETURN", "SHENG_LU", "DEFERRED_IDENTITY", "OPEN_CHANNEL", "COLLECTIVE")
    end)
end)

return true
