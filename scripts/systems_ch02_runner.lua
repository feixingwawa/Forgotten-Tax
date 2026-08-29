local CH02 = {}
CH02.__index = CH02

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

function CH02.New(store, bus)
    return setmetatable({ store = store, bus = bus, node = "T00", entry_mask = nil, questions = {}, samples = {}, decree = nil, custodian = nil }, CH02)
end

function CH02:Start()
    self.node = "T00"
    return self:State()
end

function CH02:State()
    return { node = self.node, entry_mask = self.entry_mask, questions = clone(self.questions), samples = clone(self.samples), decree = self.decree, custodian = self.custodian, ch03_unlocked = self.node == "COMPLETE" }
end

function CH02:ChooseEntry(mask)
    assert(mask == "OFFICIAL" or mask == "BUYER" or mask == "HE_BRANCH", "invalid entry mask")
    self.entry_mask = mask; self.node = "T02"
    return self:State()
end

function CH02:ContactOriginalHolder()
    assert(self.node == "T02", "T02 required")
    self.node = "T03"; return self:State()
end

function CH02:OpenAuction()
    assert(self.node == "T03", "T03 required")
    self.node = "T04"; return self:State()
end

function CH02:AnswerQuestion(person)
    assert(person == "SHENG" or person == "TANG" or person == "CEN", "invalid question")
    self.questions[person] = true
    if self.questions.SHENG and self.questions.TANG and self.questions.CEN then self.node = "T05" end
    return self:State()
end

function CH02:TimeoutQuestions()
    self.questions = { SHENG = true, TANG = true, CEN = true }
    self.node = "T05"
    return self:State()
end

function CH02:EnterSleepClock()
    assert(self.node == "T05", "T05 required")
    self.node = "T06"; return self:State()
end

function CH02:Sample(point)
    assert(point == "P1" or point == "P2" or point == "P3" or point == "P4", "invalid sample point")
    self.samples[point] = true
    if self.samples.P1 and self.samples.P2 and self.samples.P3 and self.samples.P4 then self.node = "T07" end
    return self:State()
end

function CH02:CompleteDualView()
    assert(self.node == "T07", "T07 required")
    self.node = "T08"; return self:State()
end

function CH02:ChooseDecree(decree)
    assert(self.node == "T08", "T08 required")
    assert(decree == "PRIVATE_RETURN" or decree == "COMMON_LICENSE" or decree == "PUBLIC_EVIDENCE", "invalid decree")
    self.decree = decree; self.node = "T09"; return self:State()
end

function CH02:ChooseCustodian(custodian)
    assert(self.node == "T09", "T09 required")
    assert(custodian == "LUOFEI" or custodian == "CENYAO" or custodian == "SHENG_LU", "invalid custodian")
    self.custodian = custodian; self.node = "COMPLETE"
    return self:State()
end

function CH02:FallbackT10()
    assert(self.node == "T09" and self.custodian ~= nil, "custodian required")
    self.node = "COMPLETE"
    return self:State()
end

return CH02
