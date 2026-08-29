local DecreeCH02 = {}
DecreeCH02.__index = DecreeCH02

local PROTECTED_CORE_TAGS = {
    -- YAML CH02 guarantees：名单、原主身份、林珣与归航名单关联、CH03 归航名单路线。
    FACT_UNDREAM_HAS_31_NAMES = true,
    FACT_CENYAO_IS_ORIGINAL_HOLDER = true,
    FACT_LINXUN_LINKED_TO_RETURN_LIST = true,
    FACT_CH03_RETURN_LIST_ROUTE_EXISTS = true,
    -- 关系可访问性与 CH03 入口也不得作为删节目标。
    FACT_SHENG_LU_AND_TANG_BO_REMAIN_REACHABLE = true,
    FACT_CH03_ENTRY_UNLOCKED = true,
}

local DECREE_OPTION = {
    PRIVATE_RETURN = "PRIVATE_RETURN",
    COMMON_LICENSE = "COMMON_LICENSE",
    PUBLIC_EVIDENCE = "PUBLIC_EVIDENCE",
}

local INTEREST_TAG = {
    SILENCE = { id = "SILENCE", label = "哑节拍", description = "关键节拍被压低，只留下不完整的停顿。" },
    CHILD_VOICE = { id = "CHILD_VOICE", label = "无脸父亲", description = "父亲的脸被记忆磨平，只剩下儿童仍能辨认的声音。" },
    NAMELESS = { id = "NAMELESS", label = "空白航图", description = "归航路径仍在，但原本应标出的位置被留成空白。" },
    BROKEN_PROMISE = { id = "BROKEN_PROMISE", label = "碎工牌", description = "工牌碎成无法完整归档的片段，责任仍需被重新拼回。" },
    WHITE_FIRE = { id = "WHITE_FIRE", label = "雾灯塔", description = "雾中的灯塔过曝，照亮方向却遮住了持灯者。" },
    EMPTY_GESTURE = { id = "EMPTY_GESTURE", label = "无音扩音器", description = "扩音器保留了传递动作，却没有留下可听见的声音。" },
}

local DECREE_INFO = {
    PRIVATE_RETURN = {
        title = "私人归还",
        summary = "关闭试听舱，将原物与原主边界优先归还给岑遥。",
        consequence_soundscape = "试听舱闭合，远处只留下轮休缺口与单盏灯船声。",
        rel_cenyao_delta = 1,
        rel_sheng_delta = -1,
        immediate_changes = { "试听舱关闭", "岑遥取得原物", "工人进入轮休缺口群像" },
    },
    COMMON_LICENSE = {
        title = "共益许可",
        summary = "保留有限使用，但把使用、记录与撤回窗口写入共益申请簿。",
        consequence_soundscape = "申请簿翻页与人群轮值声叠入睡眠钟，岑遥保留停止权。",
        rel_cenyao_delta = 0,
        rel_sheng_delta = 1,
        immediate_changes = { "试听舱改为共益申请簿", "岑遥拥有停止权", "工人轮值声扩散到甲板" },
    },
    PUBLIC_EVIDENCE = {
        title = "公开证据",
        summary = "停止睡眠效应，将三十一人的工牌与名单作为公共证据公开。",
        consequence_soundscape = "睡眠效应停止，三十一枚工牌投影声与港区广播相互覆盖。",
        rel_cenyao_delta = -1,
        rel_sheng_delta = 0,
        immediate_changes = { "睡眠效应停止", "三十一人工牌投影公开", "港区进入公共调查声场" },
    },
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

local function isProtectedTag(tag)
    return PROTECTED_CORE_TAGS[tag] == true
end

function DecreeCH02.New(store, bus)
    return setmetatable({
        store = store,
        bus = bus,
        table_open = false,
        confirmed = false,
        decree = nil,
        interest_tag = nil,
        immediate_changes = nil,
    }, DecreeCH02)
end

function DecreeCH02:OpenTable()
    assert(readState(self.store, "local.ch02.dual_view_complete") == true, "dual view required")
    self.table_open = true
    publishEvent(self.bus, "local.ch02.event.decree_table_opened", { dual_view_complete = true })
    return { ok = true }
end

function DecreeCH02:GetDecreeInfo(opt)
    assert(DECREE_INFO[opt], "invalid decree option")
    return clone(DECREE_INFO[opt])
end

function DecreeCH02:GetInterestTags()
    local tags = {}
    for _, tag in pairs(INTEREST_TAG) do
        if not isProtectedTag(tag.id) then table.insert(tags, clone(tag)) end
    end
    table.sort(tags, function(left, right) return left.id < right.id end)
    return tags
end

function DecreeCH02:Confirm(decree_opt, interest_tag)
    assert(self.table_open, "decree table must be open")
    assert(DECREE_INFO[decree_opt], "invalid decree option")
    if isProtectedTag(interest_tag) then
        return { ok = false, reason = "tag hits protected core" }
    end
    if not INTEREST_TAG[interest_tag] then
        return { ok = false, reason = "invalid interest tag" }
    end

    local info = DECREE_INFO[decree_opt]
    local result = writeState(self.store, "chapter.ch02.decree", decree_opt)
    if result and result.ok == false then return result end
    result = writeState(self.store, "chapter.ch02.interest_tag", interest_tag)
    if result and result.ok == false then return result end

    self.decree = decree_opt
    self.interest_tag = interest_tag
    self.confirmed = true
    self.immediate_changes = clone(info.immediate_changes)
    -- CH02 runner 是 Chapter02.DecreeConfirmed / InterestApplied 的唯一 outcome 发布者；
    -- 此模块只返回裁定数据，避免 persistent EventBus 重复发布。
    return {
        ok = true,
        decree = decree_opt,
        interest_tag = interest_tag,
        rel_cenyao_delta = info.rel_cenyao_delta,
        rel_sheng_delta = info.rel_sheng_delta,
    }
end

function DecreeCH02:GetImmediateChanges()
    assert(self.confirmed, "decree must be confirmed")
    return clone(self.immediate_changes)
end

-- State keys used for later CH00_CH04_State_Contracts.yaml review:
-- local.ch02.dual_view_complete (read-only prerequisite)
-- chapter.ch02.decree
-- chapter.ch02.interest_tag
-- relationship.cen_yao.stance / relationship.sheng_lu.stance are written by CH02 runner at T10.

-- Event names used for later Event_Catalog.yaml review:
-- local.ch02.event.decree_table_opened

return DecreeCH02
