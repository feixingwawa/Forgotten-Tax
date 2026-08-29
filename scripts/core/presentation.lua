local PresentationResolver = {}
PresentationResolver.__index = PresentationResolver

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function fallbackFor(detailId)
    return ({
        DOOR_SOUND = "门响处出现记忆缺口",
        PLEA = "求救声被水痕覆盖",
        NAME = "姓名处只剩记忆缺口",
        PROMISE = "承诺被留在未完成的句子里",
        FIRE_SOURCE = "火源争执出现记忆缺口",
        EMBRACE = "拥抱动作被水痕打断",
    })[detailId] or "记忆缺口仍在继续"
end

function PresentationResolver.new(store)
    assert(store and store.get, "PresentationResolver requires StateStore")
    return setmetatable({ store = store }, PresentationResolver)
end

function PresentationResolver:_debt()
    local ok, debts = pcall(function() return self.store:get("memory.debts") end)
    if not ok then return nil end
    return debts[1]
end

function PresentationResolver:resolve()
    local erasedDetail
    local ok = pcall(function() erasedDetail = self.store:get("chapter.ch01.compilation.erased_detail") end)
    local debt = self:_debt()
    local detailId = erasedDetail or (debt and debt.detail_id)
    local fallback = fallbackFor(detailId)
    return {
        erasedDetail = erasedDetail,
        debtIntensity = debt and debt.intensity or 0,
        subtitleRules = detailId and {
            { detailId = detailId, mode = "gap_marker", fallback = fallback },
        } or {},
        interjections = detailId and {
            { detailId = detailId, text = fallback, channel = "DIALOGUE" },
        } or {},
        loadScreenText = detailId and {
            { detailId = detailId, text = fallback, accessibility = debt and debt.accessibility_fallback_key or "MEMORY_GAP" },
        } or {},
    }
end

function PresentationResolver:applyToSubtitle(text)
    assert(type(text) == "string", "Subtitle text must be a string")
    local result = self:resolve()
    if #result.subtitleRules == 0 then return text end
    return text .. "〔" .. result.subtitleRules[1].fallback .. "〕"
end

function PresentationResolver.New(store)
    return PresentationResolver.new(store)
end

return PresentationResolver
