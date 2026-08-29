local CH02 = {}
CH02.__index = CH02

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function sampleMask(samples)
    local mask = ""
    for _, point in ipairs({ "P1", "P2", "P3", "P4" }) do
        mask = mask .. (samples[point] and "1" or "0")
    end
    return mask
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

local function readState(store, key)
    if store and type(store.Get) == "function" then
        local result = store:Get(key)
        if result and result.ok then return result.value end
    end
    return store and store[key] or nil
end

local function writeState(self, key, value)
    if self.store and type(self.store.Set) == "function" then
        self.store:Set(key, value)
    end
end

local function publishEvent(self, eventId, payload)
    if self.bus and type(self.bus.Publish) == "function" then
        self.bus:Publish(eventId, payload)
    end
end

local function readCH01ErasedDetail(erasedDetail, debts)
    for index = #(debts or {}), 1, -1 do
        local debt = debts[index]
        if (debt.source == "CH01" or debt.chapter == "ch01" or debt.source_chapter == "CH01")
            and (erasedDetail == nil or debt.erased_detail == erasedDetail or debt.detail_id == erasedDetail) then
            return debt.tag or debt.erased_detail
        end
    end
    return nil
end

local function appendCompletedChapter(self, chapterId)
    local completed = clone(readState(self.store, "progress.completed_chapters") or {})
    if not contains(completed, chapterId) then table.insert(completed, chapterId) end
    writeState(self, "progress.completed_chapters", completed)
end

local function hasOptionalReplay(self)
    return (readState(self.store, "local.ch02.optional_undream_replay_count") or 0) > 0
end

local function publishOutcomeEvent(self, eventId, payload)
    publishEvent(self, eventId, payload)
end

local DELIVERY_SUMMARIES = {
    PRIVATE_RETURN = {
        LUOFEI = "私人归还 × 档案破解：原物归还，林珣残片进入受限档案复核。",
        CENYAO = "私人归还 × 灯船探索：岑遥保留原物，航图指向旧七号灯船。",
        SHENG_LU = "私人归还 × 联合行动：原物归还，盛鹭组织工人保留名单见证。",
    },
    COMMON_LICENSE = {
        LUOFEI = "共益许可 × 档案破解：使用记录与撤回窗口进入档案链。",
        CENYAO = "共益许可 × 灯船探索：岑遥保留停止权，灯船线承接归航名单。",
        SHENG_LU = "共益许可 × 联合行动：共益申请簿与工人轮值形成联合行动线。",
    },
    PUBLIC_EVIDENCE = {
        LUOFEI = "公开证据 × 档案破解：三十一人工牌公开，洛斐承接档案核验。",
        CENYAO = "公开证据 × 灯船探索：公开名单与岑遥航图共同指向旧七号灯船。",
        SHENG_LU = "公开证据 × 联合行动：盛鹭向港区播放残片，公共调查线开启。",
    },
}

local CUSTODIAN_ENTRY = {
    LUOFEI = { first_contact = "ARCHIVE", entry_modifier = "档案破解优先" },
    CENYAO = { first_contact = "LIGHTSHIP", entry_modifier = "灯船探索优先" },
    SHENG_LU = { first_contact = "WORKER_WITNESS", entry_modifier = "工人联合行动优先" },
}

local DECREE_RELATIONSHIP_DELTAS = {
    PRIVATE_RETURN = { cenyao = 1, sheng = -1 },
    COMMON_LICENSE = { cenyao = 0, sheng = 1 },
    PUBLIC_EVIDENCE = { cenyao = -1, sheng = 0 },
}

local STANCE_BY_DELTA = { [-1] = "HOSTILE", [0] = "GUARDED", [1] = "TRUSTING" }

function CH02.New(store, bus)
    local carriedEvidence = readState(store, "chapter.ch01.carried_evidence") or {}
    local erasedDetail = readState(store, "chapter.ch01.compilation.erased_detail")
    local debts = readState(store, "memory.debts") or {}
    return setmetatable({
        store = store,
        bus = bus,
        node = "T00",
        entry_mask = nil,
        questions = {},
        samples = {},
        decree = nil,
        custodian = nil,
        delivery_summary = nil,
        ch03_entry_hint = nil,
        ch01_framework = readState(store, "chapter.ch01.compilation.framework"),
        ch01_entry_mode = readState(store, "chapter.ch01.entry_mode"),
        clue_paper_available = contains(carriedEvidence, "LINXUN_PAPER"),
        clue_bell_available = contains(carriedEvidence, "BELL"),
        interest_tag = readCH01ErasedDetail(erasedDetail, debts),
    }, CH02)
end

function CH02:Start()
    self.node = "T00"
    return self:State()
end

function CH02:State()
    return { node = self.node, entry_mask = self.entry_mask, questions = clone(self.questions), samples = clone(self.samples), decree = self.decree, custodian = self.custodian, delivery_summary = self.delivery_summary, ch03_unlocked = self.node == "COMPLETE" }
end

function CH02:ChooseEntry(mask)
    assert(mask == "OFFICIAL" or mask == "BUYER" or mask == "HE_BRANCH", "invalid entry mask")
    self.entry_mask = mask; self.node = "T02"
    writeState(self, "local.ch02.entry_mask", mask)
    publishEvent(self, "local.ch02.event.entry_selected", { entry_mask = mask, node = self.node })
    return self:State()
end

function CH02:ContactOriginalHolder()
    assert(self.node == "T02", "T02 required")
    self.node = "T03"
    writeState(self, "local.ch02.cen_contacted", true)
    publishEvent(self, "local.ch02.event.original_holder_contacted", { holder = "CENYAO", node = self.node })
    return self:State()
end

function CH02:OpenAuction()
    assert(self.node == "T03", "T03 required")
    self.node = "T04"
    writeState(self, "local.ch02.auction_open", true)
    publishEvent(self, "local.ch02.event.auction_opened", { node = self.node })
    return self:State()
end

function CH02:AnswerQuestion(person)
    assert(person == "SHENG" or person == "TANG" or person == "CEN", "invalid question")
    self.questions[person] = true
    writeState(self, "local.ch02.q_" .. string.lower(person), true)
    writeState(self, "local.ch02.q_mask", (self.questions.SHENG and "1" or "0") .. (self.questions.TANG and "1" or "0") .. (self.questions.CEN and "1" or "0"))
    if self.questions.SHENG and self.questions.TANG and self.questions.CEN then self.node = "T05" end
    publishEvent(self, "local.ch02.event.question_answered", { person = person, questions = clone(self.questions), node = self.node })
    return self:State()
end

function CH02:TimeoutQuestions()
    self.questions = { SHENG = true, TANG = true, CEN = true }
    self.node = "T05"
    writeState(self, "local.ch02.q_sheng", true)
    writeState(self, "local.ch02.q_tang", true)
    writeState(self, "local.ch02.q_cen", true)
    writeState(self, "local.ch02.q_mask", "111")
    writeState(self, "local.ch02.question_timeout", true)
    publishEvent(self, "local.ch02.event.questions_timed_out", { questions = clone(self.questions), node = self.node })
    return self:State()
end

function CH02:EnterSleepClock()
    assert(self.node == "T05", "T05 required")
    self.node = "T06"
    writeState(self, "local.ch02.sleep_clock_open", true)
    writeState(self, "local.ch02.sleep_debt", 0)
    publishEvent(self, "local.ch02.event.sleep_clock_opened", { node = self.node })
    return self:State()
end

function CH02:Sample(point)
    assert(point == "P1" or point == "P2" or point == "P3" or point == "P4", "invalid sample point")
    self.samples[point] = true
    if self.samples.P1 and self.samples.P2 and self.samples.P3 and self.samples.P4 then
        self.node = "T07"
        writeState(self, "local.ch02.clue_beat", true)
    end
    writeState(self, "local.ch02.sample_mask", sampleMask(self.samples))
    publishEvent(self, "local.ch02.event.recollection_sampled", { point = point, samples = clone(self.samples), node = self.node })
    return self:State()
end

function CH02:CompleteDualView()
    assert(self.node == "T07", "T07 required")
    self.node = "T08"
    writeState(self, "local.ch02.dual_view_complete", true)
    publishEvent(self, "local.ch02.event.dual_view_completed", { node = self.node })
    return self:State()
end

function CH02:ChooseDecree(decree)
    assert(self.node == "T08", "T08 required")
    assert(decree == "PRIVATE_RETURN" or decree == "COMMON_LICENSE" or decree == "PUBLIC_EVIDENCE", "invalid decree")
    self.decree = decree; self.node = "T09"
    self.interest_tag = self.interest_tag or "NAMELESS"
    writeState(self, "chapter.ch02.decree", decree)
    writeState(self, "chapter.ch02.interest_tag", self.interest_tag)
    local debts = clone(readState(self.store, "memory.debts") or {})
    table.insert(debts, { source = "CH02", erased_detail = self.interest_tag, chapter = "ch02" })
    writeState(self, "memory.debts", debts)
    publishOutcomeEvent(self, "Chapter02.DecreeConfirmed", { decree = decree })
    publishOutcomeEvent(self, "Chapter02.InterestApplied", { interest_tag = self.interest_tag, source_chapter = "CH02" })
    if decree == "COMMON_LICENSE" then
        publishOutcomeEvent(self, "Chapter02.WithdrawalClauseAdded", {
            decree = decree,
            withdrawal_authority = "CENYAO",
            withdrawal_clause = "STOP_RIGHT",
        })
    elseif decree == "PUBLIC_EVIDENCE" then
        publishOutcomeEvent(self, "Chapter02.PublicScopeConfirmed", {
            decree = decree,
            public_scope = "HARBOR_NIGHT_SHIFT_RECORD",
            permitted_use = "PUBLIC_EVIDENCE",
            audience = "HARBOR_PUBLIC",
        })
    end
    return self:State()
end

function CH02:ChooseCustodian(custodian)
    assert(self.node == "T09", "T09 required")
    assert(custodian == "LUOFEI" or custodian == "CENYAO" or custodian == "SHENG_LU", "invalid custodian")
    assert(self.decree ~= nil, "decree required")
    self.custodian = custodian
    self.delivery_summary = DELIVERY_SUMMARIES[self.decree][custodian]
    writeState(self, "chapter.ch02.record_custodian", custodian)
    publishOutcomeEvent(self, "Chapter02.RecordDelivered", {
        decree = self.decree,
        custodian = custodian,
        summary = self.delivery_summary,
    })
    return self:State()
end

function CH02:UseAuditionCabin()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    local debt = readState(self.store, "local.ch02.sleep_debt") or 0
    assert(debt < 3, "sleep debt limit reached")
    debt = debt + 1
    local replayCount = (readState(self.store, "local.ch02.optional_undream_replay_count") or 0) + 1
    writeState(self, "local.ch02.sleep_debt", debt)
    writeState(self, "local.ch02.optional_undream_replay_count", replayCount)
    publishEvent(self, "local.ch02.event.optional_undream_replay_used", { sleep_debt = debt, replay_count = replayCount, node = self.node })
    return self:State()
end

function CH02:InvestigateLedger()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    writeState(self, "local.ch02.clue_ledger", true)
    publishEvent(self, "local.ch02.event.ledger_investigated", { clue_ledger = true, node = self.node })
    return self:State()
end

function CH02:InvestigateMap()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    writeState(self, "local.ch02.clue_map", true)
    local extra_text = self.clue_paper_available
    if extra_text then writeState(self, "local.ch02.clue_map_paper_text", true) end
    publishEvent(self, "local.ch02.event.map_investigated", { clue_map = true, extra_text = extra_text, node = self.node })
    return self:State()
end

function CH02:InvestigateRibbon()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    writeState(self, "local.ch02.clue_ribbon", true)
    publishEvent(self, "local.ch02.event.ribbon_investigated", { clue_ribbon = true, node = self.node })
    return self:State()
end

function CH02:InvestigateModel()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    writeState(self, "local.ch02.clue_model", true)
    publishEvent(self, "local.ch02.event.model_investigated", { clue_model = true, node = self.node })
    return self:State()
end

function CH02:ObserveSailScreen()
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    if self.clue_paper_available then
        writeState(self, "local.ch02.ch01_paper_react", true)
        publishEvent(self, "local.ch02.event.sail_screen_reacted", { paper_reaction = true, node = self.node })
    end
    return self:State()
end

function CH02:OverhearPassenger(n)
    assert(self.node == "T02" or self.node == "T03", "front hall required")
    assert(type(n) == "number" and n >= 1 and n % 1 == 0, "invalid passenger point")
    local count = readState(self.store, "local.ch02.social_context_count") or 0
    count = count + 1
    writeState(self, "local.ch02.social_context_count", count)
    publishEvent(self, "local.ch02.event.passenger_context_overheard", { point = n, social_context_count = count, node = self.node })
    return self:State()
end

function CH02:CompleteT10(interaction_source)
    assert(self.node == "T09", "T09 required")
    assert(interaction_source == "CENYAO_DIALOG" or interaction_source == "MAP_OBJECT" or interaction_source == "LUOFEI_VOICE", "invalid interaction source")
    assert(self.custodian ~= nil, "custodian required")

    local deltas = DECREE_RELATIONSHIP_DELTAS[self.decree]
    local cenyaoStance = STANCE_BY_DELTA[deltas.cenyao]
    local shengStance = STANCE_BY_DELTA[deltas.sheng]
    local source = cenyaoStance == "HOSTILE" and "MAP_OBJECT+LUOFEI_VOICE" or "CENYAO_DIALOG"
    local luofeiStance = self.custodian == "LUOFEI" and "TRUSTING" or (readState(self.store, "relationship.luo_fei.stance") or "GUARDED")

    local entry = CUSTODIAN_ENTRY[self.custodian]
    self.ch03_entry_hint = {
        destination = "旧七号灯船海域",
        first_contact = entry.first_contact,
        entry_modifier = entry.entry_modifier,
    }
    self.node = "COMPLETE"
    writeState(self, "relationship.luo_fei.stance", luofeiStance)
    writeState(self, "relationship.cen_yao.stance", cenyaoStance)
    writeState(self, "relationship.sheng_lu.stance", shengStance)
    writeState(self, "local.ch02.ch03_first_contact", entry.first_contact)
    appendCompletedChapter(self, "CH02")
    publishOutcomeEvent(self, "Chapter02.ReturnListConfirmed", {
        name_count = 31,
        return_list_route = "旧七号灯船海域",
        first_contact = entry.first_contact,
        custodian = self.custodian,
    })
    if not hasOptionalReplay(self) then
        publishOutcomeEvent(self, "Chapter02.CompletedWithoutOptionalUndreamReplay", { custodian = self.custodian })
    end
    publishOutcomeEvent(self, "Chapter02.Completed", {
        record_custodian = self.custodian,
        first_contact = entry.first_contact,
        interaction_source = source,
        route_available = true,
    })
    return self:State()
end

function CH02:GetCH03EntryHint()
    assert(self.ch03_entry_hint ~= nil, "T10 completion required")
    return clone(self.ch03_entry_hint)
end

function CH02:FallbackT10()
    assert(self.node == "T09" and self.custodian ~= nil, "custodian required")
    return self:CompleteT10("MAP_OBJECT")
end

return CH02
