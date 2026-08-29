local CH03 = {}
CH03.__index = CH03

local PROTECTED_CORE_TAGS = {
    FACT_RETURNING_IDENTITIES_HAVE_NONINSTRUMENTAL_REQUESTS = true,
    FACT_CONSENT_AND_RETURN_ARE_PART_OF_COHABITATION = true,
    FACT_LINXUN_IS_MARKED_UNFINISHED_RETURN = true,
    FACT_CH04_SUBSTITUTION_ORDER_EXISTS = true,
}

local IDENTITY_VALUES = {
    SINGLE_IDENTITY = true,
    COHABITED_IDENTITY = true,
    DEFERRED_IDENTITY = true,
}

local POLICY_VALUES = {
    SEALED_ARCHIVE = true,
    LIMITED_COHABITATION = true,
    OPEN_CHANNEL = true,
}

local PETITIONER_STATE_VALUES = {
    XU_DENG = true,
    ZHOU_CEN = true,
    SUBJECT_SEVENTEEN = true,
}

local PETITIONER_ROUTES = {
    CENYAO_LINE = "XU_DENG",
    SHENG_LU_WORKERS = "ZHOU_CEN",
    LUOFEI_ARCHIVE = "SUBJECT_SEVENTEEN",
}

local PETITIONER_BY_CUSTODIAN = {
    LUOFEI = "LUOFEI_ARCHIVE",
    CENYAO = "CENYAO_LINE",
    SHENG_LU = "SHENG_LU_WORKERS",
}

local AUTHORITY_STATE_VALUES = {
    LIN_CHE = true,
    RETURNING_IDENTITIES = true,
    CITY_ASSEMBLY = true,
}

local AUTHORITY_ROUTES = {
    WEN_XU = "RETURNING_IDENTITIES",
    LIN_CHE = "LIN_CHE",
    COLLECTIVE = "CITY_ASSEMBLY",
}

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function isValid(map, value)
    return map[value] == true
end

local function snapshotObject(self)
    return {
        node = self.node,
        identity_recognition = self.identity_recognition,
        return_policy = self.return_policy,
        supported_petitioner = self.supported_petitioner,
        stop_authority = self.stop_authority,
        first_contact = self.first_contact,
        consent_mode = self.consent_mode,
        personal_request = clone(self.personal_request),
        ch04_prerequisite = clone(self.ch04_prerequisite),
        session_history = clone(self.session_history),
        session_count = self.session_count,
        permissions_granted = self.permissions_granted,
        withdrawals = self.withdrawals,
    }
end

local function restoreObject(self, snapshot)
    for key, value in pairs(snapshot) do self[key] = clone(value) end
end

function CH03:_writeState(key, value)
    assert(self.store and type(self.store.Set) == "function", "CH03 store.Set required")
    local result = self.store:Set(key, clone(value))
    if not result.ok then error("CH03 state write failed: " .. tostring(key)) end
end

function CH03:_publish(eventId, payload)
    assert(self.bus and type(self.bus.Publish) == "function", "CH03 bus.Publish required")
    local result = self.bus:Publish(eventId, clone(payload or {}))
    if not result.ok then error("CH03 event publish failed: " .. tostring(eventId)) end
end

function CH03:_atomic(nextNode, operation)
    assert(type(self.store.Snapshot) == "function" and type(self.store.Restore) == "function", "CH03 store snapshots required")
    assert(type(self.bus.Snapshot) == "function" and type(self.bus.Restore) == "function", "CH03 bus snapshots required")
    local storeSnapshot = self.store:Snapshot()
    local busSnapshot = self.bus:Snapshot()
    local objectSnapshot = snapshotObject(self)
    local ok, result = pcall(operation)
    if not ok then
        self.store:Restore(storeSnapshot)
        self.bus:Restore(busSnapshot)
        restoreObject(self, objectSnapshot)
        error(result, 0)
    end
    self.node = nextNode
    return result
end

function CH03:_appendCompletedChapter()
    -- progress.completed_chapters is a write-only CH03 outcome here; prior chapters remain
    -- the responsibility of the preceding outcome commit layer.
    self:_writeState("progress.completed_chapters", { "CH03" })
end

function CH03.New(store, bus, inputReader)
    assert(store and bus and inputReader, "CH03 requires store, bus and inputReader")
    assert(type(inputReader.ValidateContractInputs) == "function" and type(inputReader.GetInput) == "function",
        "CH03 requires CH03InputReader")
    inputReader:ValidateContractInputs()
    local input = inputReader:GetInput()
    assert(input.decree ~= nil and input.record_custodian ~= nil,
        "CH03 contract input missing: chapter.ch02.decree / record_custodian")
    return setmetatable({
        store = store,
        bus = bus,
        input = clone(input),
        node = "C00",
        protected_core = clone(PROTECTED_CORE_TAGS),
        identity_recognition = nil,
        return_policy = nil,
        supported_petitioner = nil,
        stop_authority = nil,
        session_history = {},
        session_count = 0,
        permissions_granted = 0,
        withdrawals = 0,
    }, CH03)
end

function CH03:State()
    return {
        node = self.node,
        identity_recognition = self.identity_recognition,
        return_policy = self.return_policy,
        supported_petitioner = self.supported_petitioner,
        stop_authority = self.stop_authority,
        session_history = clone(self.session_history),
    }
end

function CH03:Start()
    assert(self.node == "C00", "CH03 start node corrupted")
    return self:State()
end

function CH03:ContactFirstPerson(person)
    assert(self.node == "C00", "C00 required")
    assert(person == "CENYAO" or person == "SHENG_LU" or person == "LUOFEI", "invalid first contact")
    return self:_atomic("C01", function()
        self.first_contact = person
        self.permissions_granted = self.permissions_granted + 1
        self:_publish("Cohabitation.PermissionGranted", { person = person, round = 1 })
    end) or self:State()
end

function CH03:ReviewOldTaxRecords()
    assert(self.node == "C01", "C01 required")
    return self:_atomic("C02", function()
        self:_publish("Chapter03.CohabitationCoreFactConfirmed", {
            fact = "FACT_CONSENT_AND_RETURN_ARE_PART_OF_COHABITATION",
            statement = "共居不是夺舍",
        })
    end) or self:State()
end

function CH03:RecognizeIdentity(recognition)
    assert(self.node == "C02", "C02 required")
    assert(isValid(IDENTITY_VALUES, recognition), "invalid identity recognition")
    return self:_atomic("C03", function()
        self.identity_recognition = recognition
        self.personal_request = {
            identity = recognition,
            request = "REQUESTS_RECOGNITION_WITHOUT_INSTRUMENTAL_USE",
            protected_fact = "FACT_RETURNING_IDENTITIES_HAVE_NONINSTRUMENTAL_REQUESTS",
        }
        self:_writeState("chapter.ch03.identity_recognition", recognition)
        self:_publish("Chapter03.IdentityRecognized", {
            recognition = recognition,
            personal_request = clone(self.personal_request),
        })
    end) or self:State()
end

function CH03:NegotiateReturnPolicy(policy, consentMode)
    assert(self.node == "C03", "C03 required")
    assert(isValid(POLICY_VALUES, policy), "invalid return policy")
    assert(consentMode == nil or consentMode == "EXPLICIT" or consentMode == "DEFAULT", "invalid consent mode")
    return self:_atomic("C04", function()
        self.return_policy = policy
        self.consent_mode = consentMode or "DEFAULT"
        self.ch04_prerequisite = {
            substitution_order = "AVAILABLE",
            source_policy = policy,
            protected_fact = "FACT_CH04_SUBSTITUTION_ORDER_EXISTS",
        }
        self:_writeState("chapter.ch03.return_policy", policy)
        self:_publish("Chapter03.ReturnPolicyConfirmed", {
            policy = policy,
            consent_mode = self.consent_mode,
            ch04_prerequisite = clone(self.ch04_prerequisite),
        })
        self:_supportPetitioner(PETITIONER_BY_CUSTODIAN[self.input.record_custodian])
    end) or self:State()
end

function CH03:_supportPetitioner(petitioner)
    local stateValue = PETITIONER_ROUTES[petitioner] or petitioner
    assert(isValid(PETITIONER_STATE_VALUES, stateValue), "invalid petitioner")
    self.supported_petitioner = stateValue
    self:_writeState("chapter.ch03.supported_petitioner", stateValue)
    self:_publish("Chapter03.PetitionerSupported", {
        petitioner = petitioner,
        petitioner_state = stateValue,
        decree_context = self.input.decree,
    })
    self.node = "C05"
end

function CH03:SupportPetitioner(petitioner)
    assert(self.node == "C04", "C04 required")
    return self:_atomic("C05", function() self:_supportPetitioner(petitioner) end) or self:State()
end

function CH03:AssignStopAuthority(authority)
    assert(self.node == "C04", "C04 required")
    local stateValue = AUTHORITY_ROUTES[authority] or authority
    assert(isValid(AUTHORITY_STATE_VALUES, stateValue), "invalid stop authority")
    return self:_atomic("C06", function()
        self:_supportPetitioner(PETITIONER_BY_CUSTODIAN[self.input.record_custodian])
        self.stop_authority = stateValue
        self:_writeState("chapter.ch03.stop_authority", stateValue)
        self:_publish("Chapter03.StopAuthorityConfirmed", {
            authority = authority,
            authority_state = stateValue,
            fallback_available = true,
        })
    end) or self:State()
end

function CH03:CloseCohabitationSession()
    assert(self.node == "C06", "C06 required")
    return self:_atomic("COMPLETE", function()
        self.session_count = self.session_count + 1
        local session = {
            session_id = "CH03_SESSION_" .. tostring(self.session_count),
            chapter_id = "CH03",
            host_identity_id = "LIN_CHE",
            coresident_identity_id = self.supported_petitioner,
            permissions = { "VOICE", "MEMORY" },
            consent_level = 1,
            return_status = "RETURNED_ON_TERM",
            forced_use_count = 0,
            consequence_tags = { "FACT_CONSENT_AND_RETURN_ARE_PART_OF_COHABITATION" },
            unfinished = true,
            subject = "LINXUN",
        }
        table.insert(self.session_history, session)
        self:_publish("Cohabitation.PermissionWithdrawn", { round = self.session_count, reason = "SESSION_CLOSED" })
        self:_publish("Cohabitation.ReturnedOnTerm", { round = self.session_count })
        self:_writeState("cohabitation.session_history", self.session_history)
        self:_appendCompletedChapter()
        self:_publish("Cohabitation.SessionClosed", {
            session_count = self.session_count,
            permissions_granted = self.permissions_granted,
            withdrawals = self.withdrawals,
            unfinished_return = true,
        })
    end) or self:State()
end

function CH03:WrapUp()
    assert(self.node == "COMPLETE", "CH03 session must be closed")
    return self:State()
end

-- Protected guarantees retained on every successful path:
-- FACT_RETURNING_IDENTITIES_HAVE_NONINSTRUMENTAL_REQUESTS
-- FACT_CONSENT_AND_RETURN_ARE_PART_OF_COHABITATION
-- FACT_LINXUN_IS_MARKED_UNFINISHED_RETURN
-- FACT_CH04_SUBSTITUTION_ORDER_EXISTS
--
-- Must-not-read guard: no chapter-local CH02 or cohabitation tension state is accessed.

return CH03
