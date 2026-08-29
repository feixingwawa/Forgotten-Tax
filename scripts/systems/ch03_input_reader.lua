local CH03InputReader = {}
CH03InputReader.__index = CH03InputReader

local CUSTODIAN_ENTRY = {
    LUOFEI = { first_contact = "ARCHIVE", entry_modifier = "档案破解优先" },
    CENYAO = { first_contact = "LIGHTSHIP", entry_modifier = "灯船探索优先" },
    SHENG_LU = { first_contact = "WORKER_WITNESS", entry_modifier = "工人联合行动优先" },
}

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

local function readState(store, key)
    if store and type(store.Get) == "function" then
        local result = store:Get(key)
        if result and result.ok then return result.value end
    end
    return store and store[key] or nil
end

function CH03InputReader.New(store)
    assert(store, "CH03InputReader requires store")
    local debts = readState(store, "memory.debts") or {}
    local input = {
        decree = readState(store, "chapter.ch02.decree"),
        record_custodian = readState(store, "chapter.ch02.record_custodian"),
        carried_evidence = readState(store, "chapter.ch01.carried_evidence") or {},
        wen_xu_stance = readState(store, "relationship.wen_xu.stance") or "GUARDED",
        luo_fei_stance = readState(store, "relationship.luo_fei.stance") or "GUARDED",
        memory_debts = clone(debts),
        ch02_debts = {},
    }
    for _, debt in ipairs(debts) do
        if debt.source == "CH02" then table.insert(input.ch02_debts, clone(debt)) end
    end
    return setmetatable({ store = store, input = input }, CH03InputReader)
end

function CH03InputReader:ValidateContractInputs()
    if self.input.decree == nil or self.input.record_custodian == nil then
        error("CH03 contract input missing: chapter.ch02.decree / record_custodian")
    end
    return true
end

function CH03InputReader:GetInput()
    return clone(self.input)
end

function CH03InputReader:DeriveCH03EntryMode()
    self:ValidateContractInputs()
    local entry = CUSTODIAN_ENTRY[self.input.record_custodian]
    assert(entry, "invalid CH03 record custodian")
    return clone(entry)
end

-- State keys read by this module, aligned with CH03 inputs:
-- chapter.ch02.decree
-- chapter.ch02.record_custodian
-- chapter.ch01.carried_evidence
-- relationship.wen_xu.stance
-- relationship.luo_fei.stance
-- memory.debts (filtered to source == "CH02" for CH03 presentation)
--
-- 本模块无 writes / 无 Publish，仅作为 CH02→CH03 契约输入只读层。

return CH03InputReader
