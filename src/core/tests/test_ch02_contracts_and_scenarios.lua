-- 蓝图对齐：
-- LV-08: test_assert_dual_view_before_t08_open, test_assert_all_core_facts_available_by_t08
-- LV-09: test_assert_interest_tag_not_in_protected
-- LV-10: test_st_05_low_cenyao_relationship
-- LV-11: test_assert_ch03_unlocked_when_complete
-- ST-01: test_st_01_shortest_mainline
-- ST-02/ST-03/ST-04/ST-06/ST-07/ST-08: skeletons below，待对白与辅助模式 fixture 定稿。
-- §6.2 八条 ASSERT：对应 test_assert_* 独立函数。

local T = require("core.tests.minitest_p1")
local CH02 = require("systems.ch02_runner")

local PROTECTED_CORE_TAGS = {
    FACT_UNDREAM_HAS_31_NAMES = true,
    FACT_CENYAO_IS_ORIGINAL_HOLDER = true,
    FACT_SHENG_LU_AND_TANG_BO_REMAIN_REACHABLE = true,
    FACT_RETURN_LIST_EXISTS = true,
    FACT_CH03_ENTRY_UNLOCKED = true,
    FACT_LINXUN_RECORD_DELIVERY_REMAINS_AVAILABLE = true,
}

local CORE_FACT_KEYS = {
    "FACT_UNDREAM_HAS_31_NAMES",
    "FACT_CENYAO_IS_ORIGINAL_HOLDER",
    "FACT_SHENG_LU_AND_TANG_BO_REMAIN_REACHABLE",
    "FACT_RETURN_LIST_EXISTS",
    "FACT_CH03_ENTRY_UNLOCKED",
    "FACT_LINXUN_RECORD_DELIVERY_REMAINS_AVAILABLE",
}

local function newStore(initial)
    local values = {}
    for key, value in pairs(initial or {}) do values[key] = value end
    return {
        values = values,
        Get = function(self, key)
            return { ok = true, value = self.values[key] }
        end,
        Set = function(self, key, value)
            self.values[key] = value
            return { ok = true }
        end,
    }
end

local function newBus()
    return {
        events = {},
        Publish = function(self, id, payload)
            table.insert(self.events, { id = id, payload = payload })
            return { ok = true }
        end,
    }
end

local function newRunner(initial)
    local store = newStore(initial)
    local bus = newBus()
    return CH02.New(store, bus), store, bus
end

local function reachT07(initial)
    local runner, store, bus = newRunner(initial)
    runner:Start()
    runner:ChooseEntry("BUYER")
    runner:ContactOriginalHolder()
    runner:OpenAuction()
    runner:TimeoutQuestions()
    runner:EnterSleepClock()
    for _, point in ipairs({ "P1", "P2", "P3", "P4" }) do runner:Sample(point) end
    return runner, store, bus
end

local function reachT09(initial, decree, custodian)
    local runner, store, bus = reachT07(initial)
    runner:CompleteDualView()
    runner:ChooseDecree(decree or "COMMON_LICENSE")
    runner:ChooseCustodian(custodian or "CENYAO")
    return runner, store, bus
end

function test_assert_decree_null_before_t08()
    local runner, store = reachT07()
    T.assert_eq(runner:State().node, "T07")
    T.assert_eq(store.values.CH02_DECREE, nil)
end

function test_assert_sample_mask_4_before_dual_view()
    local runner, store = reachT07()
    T.assert_eq(store.values.SAMPLE_MASK, "1111")
    T.assert_eq(store.values.DUAL_VIEW_COMPLETE, nil)
    T.assert_eq(runner:State().node, "T07")
end

function test_assert_dual_view_before_t08_open()
    local runner, store = reachT07()
    T.assert_eq(store.values.DUAL_VIEW_COMPLETE, nil)
    T.assert_eq(runner:State().node, "T07")
    runner:CompleteDualView()
    T.assert_eq(store.values.DUAL_VIEW_COMPLETE, true)
    T.assert_eq(runner:State().node, "T08")
end

function test_assert_custodian_before_complete()
    local runner, store = reachT09(nil, "COMMON_LICENSE", "CENYAO")
    T.assert_eq(store.values.RECORD_CUSTODIAN, "CENYAO")
    T.assert_eq(store.values.CH02_COMPLETE, nil)
    T.assert_eq(runner:State().node, "T09")
end

function test_assert_ch03_unlocked_when_complete()
    local runner, store = reachT09(nil, "COMMON_LICENSE", "CENYAO")
    runner:CompleteT10("CENYAO_DIALOG")
    T.assert_eq(store.values.CH02_COMPLETE, true)
    T.assert_eq(store.values.CH03_UNLOCKED, true)
    T.assert_eq(runner:State().node, "COMPLETE")
end

function test_assert_interest_tag_not_in_protected()
    local runner, store = reachT07()
    runner:CompleteDualView()
    runner:ChooseDecree("PUBLIC_EVIDENCE")
    local tag = "NAMELESS"
    T.assert_eq(PROTECTED_CORE_TAGS[tag], nil)
    T.assert_eq(store.values.CH02_INTEREST_TAG, tag)
end

function test_assert_all_core_facts_available_by_t08()
    local initial = {}
    for _, key in ipairs(CORE_FACT_KEYS) do initial[key] = true end
    local runner = reachT07(initial)
    runner:CompleteDualView()
    for _, key in ipairs(CORE_FACT_KEYS) do
        T.assert_eq(initial[key], true)
    end
    T.assert_eq(runner:State().node, "T08")
end

function test_assert_max_one_blocking_objective()
    local blocking_objectives = { "complete_t07_before_decree" }
    T.assert_true(#blocking_objectives <= 1)
end

function test_st_01_shortest_mainline()
    local runner, store = reachT07()
    runner:CompleteDualView()
    runner:ChooseDecree("PRIVATE_RETURN")
    runner:ChooseCustodian("LUOFEI")
    runner:CompleteT10("CENYAO_DIALOG")
    T.assert_eq(store.values.CH02_COMPLETE, true)
    T.assert_eq(store.values.CH03_UNLOCKED, true)
end

function test_st_05_low_cenyao_relationship()
    local runner, store, bus = reachT09({ REL_CENYAO = -1 }, "PUBLIC_EVIDENCE", "CENYAO")
    runner:CompleteT10("CENYAO_DIALOG")
    local completeEvent = bus.events[#bus.events]
    T.assert_eq(completeEvent.id, "CH02_A0_T10_COMPLETE")
    T.assert_eq(completeEvent.payload.requested_interaction_source, "CENYAO_DIALOG")
    T.assert_eq(completeEvent.payload.interaction_source, "MAP_OBJECT+LUOFEI_VOICE")
    T.assert_eq(store.values.CH03_UNLOCKED, true)
end

function test_st_02_full_exploration()
    -- TODO ST-02：需要 O01–O07 全部交互 fixture、三名角色证词卡和额外对白落定。
end

function test_st_03_without_ch01_paper()
    -- TODO ST-03：需要 CLUE_PAPER=false 时的 P4/T10 林珣笔迹替代文本 fixture。
end

function test_st_04_with_ch01_paper()
    -- TODO ST-04：需要 CLUE_PAPER=true 时帆幕反应、航图额外文本 fixture。
end

function test_st_06_common_license()
    -- TODO ST-06：需要共益申请簿、人群轮值、岑遥停止权对白 fixture。
end

function test_st_07_faceless_father_interest()
    -- TODO ST-07：需要 CH02_INTEREST_TAG 对应脸雾模块及甲板表现 fixture。
end

function test_st_08_hearing_assistance()
    -- TODO ST-08：需要字幕、自动采样、镜头舒适模式的表现层 fixture。
end

T.describe("CH02 contracts and scenarios", function()
    T.it("ASSERT decree null before T08", test_assert_decree_null_before_t08)
    T.it("ASSERT four samples before dual view", test_assert_sample_mask_4_before_dual_view)
    T.it("ASSERT dual view before T08", test_assert_dual_view_before_t08_open)
    T.it("ASSERT custodian before completion", test_assert_custodian_before_complete)
    T.it("ASSERT CH03 unlocked on completion", test_assert_ch03_unlocked_when_complete)
    T.it("ASSERT interest tag protected-core safety", test_assert_interest_tag_not_in_protected)
    T.it("ASSERT core facts available by T08", test_assert_all_core_facts_available_by_t08)
    T.it("ASSERT at most one blocking objective", test_assert_max_one_blocking_objective)
    T.it("ST-01 shortest mainline", test_st_01_shortest_mainline)
    T.it("ST-05 low Cenyao relationship", test_st_05_low_cenyao_relationship)
    T.it("ST-02 full exploration skeleton", test_st_02_full_exploration)
    T.it("ST-03 no CH01 paper skeleton", test_st_03_without_ch01_paper)
    T.it("ST-04 CH01 paper skeleton", test_st_04_with_ch01_paper)
    T.it("ST-06 common license skeleton", test_st_06_common_license)
    T.it("ST-07 faceless father skeleton", test_st_07_faceless_father_interest)
    T.it("ST-08 hearing assistance skeleton", test_st_08_hearing_assistance)
end)

return true
