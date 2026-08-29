local Auction = {}
Auction.__index = Auction

local PERSONS = { "SHENG", "TANG", "CEN" }
local CLUES = { LEDGER = "local.ch02.clue_ledger", MAP = "local.ch02.clue_map", RIBBON = "local.ch02.clue_ribbon", MODEL = "local.ch02.clue_model" }
local MAIN_DIMS = { BOUNDARY = true, NEED = true, RESPONSIBILITY = true }

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function contains(list, value)
    for _, item in ipairs(list) do
        if item == value then return true end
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

local function writeState(store, key, value)
    if store and type(store.Set) == "function" then
        return store:Set(key, clone(value))
    end
    return { ok = true }
end

local function publishEvent(bus, eventId, payload)
    if bus and type(bus.Publish) == "function" then
        return bus:Publish(eventId, clone(payload or {}))
    end
    return { ok = true }
end

local function newPersonState()
    return {
        first_claim_heard = false,
        details = {},
        questions_left = 2,
        focus_counter = 0,
        testimony_cards = {},
    }
end

local function newCard(id, sourcePerson, text, mainDim, subDim)
    assert(type(id) == "string" and id ~= "", "invalid testimony card id")
    assert(contains({ "SHENG", "TANG", "CEN" }, sourcePerson), "invalid testimony source")
    assert(type(text) == "string" and text ~= "", "invalid testimony text")
    assert(MAIN_DIMS[mainDim], "invalid testimony main dimension")
    return {
        id = id,
        source_person = sourcePerson,
        text = text,
        main_dim = mainDim,
        sub_dim = subDim,
    }
end

local DETAIL_CARDS = {
    SHENG = newCard("SHENG_DETAIL_BOUNDARY", "SHENG", "我不想借她父亲。", "NEED", "BOUNDARY"),
    TANG = newCard("TANG_DETAIL_ALLOCATION", "TANG", "没有分配，三个人会同时睡着。", "RESPONSIBILITY", "NEED"),
    CEN = newCard("CEN_DETAIL_NAME", "CEN", "别再叫我父亲的名字。", "BOUNDARY", "IDENTITY"),
}

local FOLLOWUP_CARDS = {
    SHENG = newCard("SHENG_REBUTTAL_ABSENCE", "SHENG", "手还抓着，人已经不在了。", "NEED", "RESPONSIBILITY"),
    TANG = newCard("TANG_REBUTTAL_CONTROL", "TANG", "写成父亲的拥抱，财务不会批。", "RESPONSIBILITY", "CONTROL"),
    CEN = newCard("CEN_REBUTTAL_RETURN", "CEN", "我来把他从所有人脑子里拽出来。", "RESPONSIBILITY", "IDENTITY"),
}

local EVIDENCE_CARDS = {
    SHENG = newCard("SHENG_EVIDENCE_RESPONSIBILITY", "SHENG", "这不是谁愿意替谁承担的问题。", "RESPONSIBILITY", "BOUNDARY"),
    TANG = newCard("TANG_EVIDENCE_RESPONSIBILITY", "TANG", "账册必须留下能追责的记录。", "RESPONSIBILITY", "NEED"),
    CEN = newCard("CEN_EVIDENCE_RESPONSIBILITY", "CEN", "证据不能再把原主从名单里抹掉。", "RESPONSIBILITY", "BOUNDARY"),
}

local function hasCard(cards, cardId)
    for _, card in ipairs(cards) do
        if card.id == cardId then return true end
    end
    return false
end

local function addCard(personState, card)
    if hasCard(personState.testimony_cards, card.id) then return false end
    table.insert(personState.testimony_cards, clone(card))
    return true
end

function Auction.New(store, bus)
    local person = {
        SHENG = newPersonState(),
        TANG = newPersonState(),
        CEN = newPersonState(),
    }
    return setmetatable({
        store = store,
        bus = bus,
        person = person,
        scale = { boundary = 0, need = 0, responsibility = 0 },
        phase = "Auction_Arrival",
        in_range_person = nil,
        silence_timer = 0,
    }, Auction)
end

function Auction:_persist()
    writeState(self.store, "local.ch02.auction.person", self.person)
    writeState(self.store, "local.ch02.auction.scale", self.scale)
    writeState(self.store, "local.ch02.auction.phase", self.phase)
    writeState(self.store, "local.ch02.auction.in_range_person", self.in_range_person)
    writeState(self.store, "local.ch02.auction.silence_timer", self.silence_timer)
end

function Auction:_assertPerson(person)
    assert(contains(PERSONS, person), "invalid auction person")
end

function Auction:_assertFocused(person)
    self:_assertPerson(person)
    assert(self.in_range_person == person, "person must be in range")
    assert(self.person[person].first_claim_heard, "first claim required")
end

function Auction:_addTestimonyCard(person, card, sourceAction)
    local personState = self.person[person]
    if not addCard(personState, card) then return false end

    table.insert(personState.details, card.id)
    self.scale[string.lower(card.main_dim)] = self.scale[string.lower(card.main_dim)] + 1
    self:_persist()
    publishEvent(self.bus, "local.ch02.event.auction.testimony_card_added", {
        card_id = card.id,
        speaker = person,
        primary_dimension = card.main_dim,
        secondary_dimension = card.sub_dim,
        source_action = sourceAction,
    })
    publishEvent(self.bus, "local.ch02.event.auction.belonging_scale_updated", {
        card_id = card.id,
        boundary = self.scale.boundary,
        need = self.scale.need,
        responsibility = self.scale.responsibility,
    })
    return true
end

function Auction:EnterRange(person)
    self:_assertPerson(person)
    local personState = self.person[person]
    local firstClaim = not personState.first_claim_heard
    personState.focus_counter = personState.focus_counter + 1
    self.in_range_person = person
    self.phase = "Focus_Character"
    self.silence_timer = 0
    self:_persist()
    publishEvent(self.bus, "local.ch02.event.auction.range_entered", {
        speaker = person,
        focus_counter = personState.focus_counter,
        node = self.phase,
    })
    if firstClaim then
        personState.first_claim_heard = true
        self:_persist()
        publishEvent(self.bus, "local.ch02.event.auction.first_claim_heard", {
            speaker = person,
            claim_id = "" .. person .. "_FIRST_CLAIM",
            node = self.phase,
            source = "direct",
        })
    end
    return clone(personState)
end

function Auction:ListenDetail(person)
    self:_assertFocused(person)
    local card = DETAIL_CARDS[person]
    if not hasCard(self.person[person].testimony_cards, card.id) then
        self:_addTestimonyCard(person, card, "ListenDetail")
    end
    publishEvent(self.bus, "local.ch02.event.auction.detail_listened", {
        speaker = person,
        card_id = card.id,
        free = true,
    })
    return clone(self.person[person])
end

function Auction:AskFollowUp(person, qid)
    self:_assertFocused(person)
    assert(type(qid) == "string" and qid ~= "", "invalid follow-up question")
    local personState = self.person[person]
    assert(personState.questions_left > 0, "no questions left")
    personState.questions_left = personState.questions_left - 1
    personState.focus_counter = personState.focus_counter + 1
    self:_persist()
    publishEvent(self.bus, "local.ch02.event.auction.followup_asked", {
        speaker = person,
        question_id = qid,
        questions_left = personState.questions_left,
    })

    local card = FOLLOWUP_CARDS[person]
    if card and not hasCard(personState.testimony_cards, card.id) then
        self:_addTestimonyCard(person, card, "AskFollowUp")
        publishEvent(self.bus, "local.ch02.event.auction.rebuttal_testimony_unlocked", {
            speaker = person,
            question_id = qid,
            card_id = card.id,
        })
    end
    return clone(personState)
end

function Auction:PresentEvidence(person, clueKey)
    self:_assertFocused(person)
    assert(CLUES[clueKey], "invalid evidence clue")
    local clueState = CLUES[clueKey]
    assert(readState(self.store, clueState) == true, "evidence clue required")
    local card = EVIDENCE_CARDS[person]
    self:_addTestimonyCard(person, card, "PresentEvidence:" .. clueKey)
    publishEvent(self.bus, "local.ch02.event.auction.evidence_presented", {
        speaker = person,
        clue_key = clueKey,
        state_key = clueState,
        card_id = card.id,
    })
    return clone(self.person[person])
end

function Auction:SilentStareTick(person)
    self:_assertFocused(person)
    self.silence_timer = self.silence_timer + 5
    local triggered = self.silence_timer >= 5
    if triggered then self.silence_timer = 0 end
    self:_persist()
    if triggered then
        publishEvent(self.bus, "local.ch02.event.auction.silence_reaction_triggered", {
            speaker = person,
            silence_seconds = 5,
            audience_reaction = "AUDIENCE_SHIFTS_ATTENTION",
        })
    end
    return self.silence_timer
end

function Auction:GetScale()
    return clone(self.scale)
end

function Auction:IsComplete()
    return self.person.SHENG.first_claim_heard
        and self.person.TANG.first_claim_heard
        and self.person.CEN.first_claim_heard
end

-- State keys used for later CH00_CH04_State_Contracts.yaml review:
-- local.ch02.auction.person
-- local.ch02.auction.scale
-- local.ch02.auction.phase
-- local.ch02.auction.in_range_person
-- local.ch02.auction.silence_timer
-- CLUE_LEDGER -> local.ch02.clue_ledger
-- CLUE_MAP -> local.ch02.clue_map
-- CLUE_RIBBON -> local.ch02.clue_ribbon
-- CLUE_MODEL -> local.ch02.clue_model

-- Event names used for later Event_Catalog.yaml review:
-- local.ch02.event.auction.range_entered
-- local.ch02.event.auction.first_claim_heard
-- local.ch02.event.auction.detail_listened
-- local.ch02.event.auction.testimony_card_added
-- local.ch02.event.auction.belonging_scale_updated
-- local.ch02.event.auction.followup_asked
-- local.ch02.event.auction.rebuttal_testimony_unlocked
-- local.ch02.event.auction.evidence_presented
-- local.ch02.event.auction.silence_reaction_triggered

return Auction
