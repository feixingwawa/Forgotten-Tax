local RecollectionCH02 = {}
RecollectionCH02.__index = RecollectionCH02

local POINT_IDS = { "P1", "P2", "P3", "P4" }
local VIEWPOINTS = { CENYAO = true, CENDIAN = true }

local SAMPLE_POINTS = {
    P1 = {
        id = "P1",
        location_name = "旗杆节拍",
        beat_fragment = "旗杆敲击与十七拍错开一格。",
        name_fragment = "名单 1–8：第一班，魏长坤。",
        life_fragment = "魏长坤连续三十六小时没有下吊舱。",
        cenyao_view_text = "父亲教我唱拍。数到十七，船就会忘记自己在摇。",
        cendian_view_text = "第一班，魏长坤。不是掉海里，是三十六小时没下吊舱。",
    },
    P2 = {
        id = "P2",
        location_name = "地图筒边缘",
        beat_fragment = "地图筒边缘的雨线沿着笔迹缺口反复回落。",
        name_fragment = "名单 9–16：没有照片的工牌翻过一整面。",
        life_fragment = "他们不能只被称作意外；意外没有家。",
        cenyao_view_text = "我只看见地图筒边缘，没看见父亲把什么藏进拍子。",
        cendian_view_text = "我写的名字要交出去，不能只留在一段能让人睡着的声音里。",
    },
    P3 = {
        id = "P3",
        location_name = "铜铃共振",
        beat_fragment = "铜铃的余响与旗杆节拍在第十七拍相遇。",
        name_fragment = "名单 17–24：第十七个名字不在名单之外。",
        life_fragment = "岑佃也在这份名单里，不能把记录者排除出去。",
        cenyao_view_text = "十七下以后，什么都不用怕。",
        cendian_view_text = "十七下以后，你要记得怕，怕到还愿意醒来。",
    },
    P4 = {
        id = "P4",
        location_name = "压载水柜",
        beat_fragment = "压载水柜的回声压住最后一拍，又把它送回水面。",
        name_fragment = "名单 25–31：三十一人的完整名单片段。",
        life_fragment = "名单不能只被记作死亡，要记他们每个人怎么活过。",
        cenyao_view_text = "父亲留下的不只是让我睡着的十七分钟。",
        cendian_view_text = "把三十一张名字交给下一个愿意听见的人。",
    },
}

local WORKER_NAMES = {
    "魏长坤",
    "WORKER_02", "WORKER_03", "WORKER_04", "WORKER_05", "WORKER_06", "WORKER_07", "WORKER_08",
    "WORKER_09", "WORKER_10", "WORKER_11", "WORKER_12", "WORKER_13", "WORKER_14", "WORKER_15", "WORKER_16",
    "WORKER_17", "WORKER_18", "WORKER_19", "WORKER_20", "WORKER_21", "WORKER_22", "WORKER_23", "WORKER_24",
    "WORKER_25", "WORKER_26", "WORKER_27", "WORKER_28", "WORKER_29", "WORKER_30", "WORKER_31",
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

local function maskFor(samples)
    local mask = ""
    for _, point in ipairs(POINT_IDS) do
        mask = mask .. (samples[point] and "1" or "0")
    end
    return mask
end

function RecollectionCH02.New(store, bus, ch01_clue_bell)
    return setmetatable({
        store = store,
        bus = bus,
        ch01_clue_bell = ch01_clue_bell == true,
        samples = {},
        clarity_level = 0,
        viewpoint = "CENYAO",
        sleep_debt = 0,
        entered = false,
        dual_view_complete = false,
    }, RecollectionCH02)
end

function RecollectionCH02:Enter()
    self.entered = true
    self.sleep_debt = readState(self.store, "local.ch02.sleep_debt") or 0
    writeState(self.store, "local.ch02.sleep_clock_open", true)
    publishEvent(self.bus, "local.ch02.event.recollection_entered", {
        sleep_debt = self.sleep_debt,
        focus_level = math.min(3, math.max(0, self.sleep_debt)),
    })
    return {
        sleep_debt = self.sleep_debt,
        focus_level = math.min(3, math.max(0, self.sleep_debt)),
    }
end

function RecollectionCH02:SamplePoint(p)
    assert(self.entered, "recollection must be entered")
    assert(SAMPLE_POINTS[p], "invalid recollection point")
    if self.samples[p] then return clone(SAMPLE_POINTS[p]) end

    self.samples[p] = true
    self.clarity_level = self.clarity_level + 1
    writeState(self.store, "local.ch02.sample_mask", maskFor(self.samples))
    writeState(self.store, "local.ch02.clue_beat", true)
    publishEvent(self.bus, "local.ch02.event.recollection_sampled", {
        point = p,
        sample_mask = maskFor(self.samples),
        clarity_level = self.clarity_level,
    })
    return clone(SAMPLE_POINTS[p])
end

function RecollectionCH02:GetClarityLevel()
    return self.clarity_level
end

function RecollectionCH02:SwitchViewpoint(who)
    assert(VIEWPOINTS[who], "invalid recollection viewpoint")
    self.viewpoint = who
    return self.viewpoint
end

function RecollectionCH02:GetVisibleText(p)
    assert(SAMPLE_POINTS[p], "invalid recollection point")
    local point = SAMPLE_POINTS[p]
    local text = self.viewpoint == "CENYAO" and point.cenyao_view_text or point.cendian_view_text
    if p == "P3" and self.ch01_clue_bell then
        return {
            viewpoint = self.viewpoint,
            text = text,
            optional_linxun_text = "林珣把铜铃余响压进第十七拍：不是恩赐，是有人替他们守过夜。",
        }
    end
    return { viewpoint = self.viewpoint, text = text }
end

function RecollectionCH02:TryDualViewOverlay(p3_combo)
    assert(maskFor(self.samples) == "1111", "all recollection points required")
    assert(p3_combo ~= nil, "dual view combination required")
    self.dual_view_complete = true
    writeState(self.store, "local.ch02.dual_view_complete", true)
    publishEvent(self.bus, "local.ch02.event.dual_view_completed", {
        combo = clone(p3_combo),
        sample_mask = "1111",
        optional_linxun_text = self.ch01_clue_bell,
    })
    return true
end

function RecollectionCH02:Get31NameList()
    assert(self.samples.P4, "P4 required")
    return clone(WORKER_NAMES)
end

-- State keys used for later CH00_CH04_State_Contracts.yaml review:
-- local.ch02.sleep_clock_open
-- local.ch02.sleep_debt (read-only)
-- local.ch02.sample_mask
-- local.ch02.clue_beat
-- local.ch02.dual_view_complete
-- CLUE_BELL (constructor input; read-only)

-- Event names used for later Event_Catalog.yaml review:
-- local.ch02.event.recollection_entered
-- local.ch02.event.recollection_sampled
-- local.ch02.event.dual_view_completed

return RecollectionCH02
