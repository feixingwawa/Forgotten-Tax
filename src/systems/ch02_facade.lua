-- CH02 调用顺序规范：
-- Start → T01(ChooseEntry) → T02(ContactOriginalHolder) → T03(OpenAuction)
-- → Auction(T04) → T05 → Recollection(T06) → T07 → Decree(T08)
-- → T09(DeliverRecordTo) → T10(WrapUpT10)
--
-- 节点边界：
-- ChooseEntry 只能在 T00；ContactOriginalHolder 只能在 T02；OpenAuction 只能在 T03。
-- Auction 交互只能在 T04；EnterRecollection 只能在 T05。
-- TakeSample/ToggleViewpoint 只能在 T06；ConfirmOverlay 只能在 T07。
-- RequestDecreeInfo/SubmitDecree 只能在 T08；DeliverRecordTo/WrapUpT10 只能在 T09。

local CH02 = require("systems.ch02_runner")
local AuctionSystem = require("core.auction_system")
local RecollectionCH02 = require("core.recollection_ch02")
local DecreeCH02 = require("core.decree_ch02")

local Facade = {}
Facade.__index = Facade

local CLUE_STATE_KEYS = {
    LEDGER = "local.ch02.clue_ledger",
    MAP = "local.ch02.clue_map",
    RIBBON = "local.ch02.clue_ribbon",
    MODEL = "local.ch02.clue_model",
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

local function readState(store, key)
    if store and type(store.Get) == "function" then
        local result = store:Get(key)
        if result and result.ok then return result.value end
    end
    return store and store[key] or nil
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

function Facade.New(store, bus)
    local carriedEvidence = readState(store, "chapter.ch01.carried_evidence") or {}
    local clueBellAvailable = contains(carriedEvidence, "BELL")
    return setmetatable({
        store = store,
        bus = bus,
        runner = CH02.New(store, bus),
        auction = AuctionSystem.New(store, bus),
        recollection = RecollectionCH02.New(store, bus, clueBellAvailable),
        decree = DecreeCH02.New(store, bus),
    }, Facade)
end

function Facade:_assertNode(expected, message)
    assert(self.runner:State().node == expected, message or (expected .. " required"))
end

function Facade:State()
    return self.runner:State()
end

function Facade:Start()
    return self.runner:Start()
end

function Facade:ChooseEntry(mask)
    self:_assertNode("T00")
    return self.runner:ChooseEntry(mask)
end

function Facade:ContactOriginalHolder()
    self:_assertNode("T02")
    return self.runner:ContactOriginalHolder()
end

function Facade:OpenAuction()
    self:_assertNode("T03")
    return self.runner:OpenAuction()
end

function Facade:ApproachPerson(person)
    self:_assertNode("T04")
    local personState = self.auction:EnterRange(person)
    if self.auction:IsComplete() then
        self.runner:TimeoutQuestions()
    end
    return { person = personState, state = self:State() }
end

function Facade:ListenDetail(person)
    self:_assertNode("T04")
    return self.auction:ListenDetail(person)
end

function Facade:AskFollowUp(person, qid)
    self:_assertNode("T04")
    return self.auction:AskFollowUp(person, qid)
end

function Facade:PresentEvidence(person, key)
    self:_assertNode("T04")
    assert(CLUE_STATE_KEYS[key], "invalid evidence key")
    assert(readState(self.store, CLUE_STATE_KEYS[key]) == true, "clue required")
    return self.auction:PresentEvidence(person, key)
end

function Facade:EnterRecollection()
    self:_assertNode("T05")
    local runnerState = self.runner:EnterSleepClock()
    local recollectionState = self.recollection:Enter()
    return { runner = runnerState, recollection = recollectionState }
end

function Facade:TakeSample(p)
    self:_assertNode("T06")
    local recollectionPoint = self.recollection:SamplePoint(p)
    local runnerState = self.runner:Sample(p)
    return { point = recollectionPoint, state = runnerState }
end

function Facade:ToggleViewpoint(who)
    self:_assertNode("T06")
    return self.recollection:SwitchViewpoint(who)
end

function Facade:ConfirmOverlay()
    self:_assertNode("T07")
    assert(readState(self.store, "local.ch02.sample_mask") == "1111", "all four samples required")

    local previousViewpoint = self.recollection.viewpoint
    self.recollection:SwitchViewpoint("CENYAO")
    local cenyaoText = self.recollection:GetVisibleText("P3")
    self.recollection:SwitchViewpoint("CENDIAN")
    local cendianText = self.recollection:GetVisibleText("P3")
    self.recollection:SwitchViewpoint(previousViewpoint)

    local overlay = self.recollection:TryDualViewOverlay({
        cenyao = cenyaoText,
        cendian = cendianText,
    })
    assert(overlay == true, "dual view overlay failed")
    return self.runner:CompleteDualView()
end

function Facade:RequestDecreeInfo(opt)
    self:_assertNode("T08")
    if not self.decree.table_open then self.decree:OpenTable() end
    return self.decree:GetDecreeInfo(opt)
end

function Facade:SubmitDecree(opt, tag)
    self:_assertNode("T08")
    if not self.decree.table_open then self.decree:OpenTable() end
    local result = self.decree:Confirm(opt, tag)
    if not result.ok then return result end
    self.runner.interest_tag = tag
    result.runner_state = self.runner:ChooseDecree(opt)
    return result
end

function Facade:DeliverRecordTo(who)
    self:_assertNode("T09")
    return self.runner:ChooseCustodian(who)
end

function Facade:WrapUpT10(source)
    self:_assertNode("T09")
    return self.runner:CompleteT10(source)
end

return Facade
