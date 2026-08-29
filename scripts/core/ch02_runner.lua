local CH02CaseRunner = {}
CH02CaseRunner.__index = CH02CaseRunner

local T00 = "T00"
local T01 = "T01"
local T01_FEEDBACK = "T01_FEEDBACK"
local T02 = "T02"
local T02_CEN = "T02_CEN"
local T02_READY = "T02_READY"
local T03 = "T03"
local T04 = "T04"
local T05 = "T05"
local D0 = "D0"
local C6 = "C6"
local T07 = "T07"
local T08 = "T08"
local T09 = "T09"
local T10 = "T10"

local FRAMEWORK_LEGACY = {
    PRIVATE = "RETURN_OWNER",
    PUBLIC = "PUBLIC_WITNESS",
    TEMPORARY = "TEMPORARY_SEAL",
}

local FRAMEWORKS = {
    RETURN_OWNER = true,
    PUBLIC_WITNESS = true,
    TEMPORARY_SEAL = true,
}

local ENTRY_MODES = {
    OFFICIAL = true,
    BUYER = true,
    HE_BRANCH = true,
}

local ENTRY_MASKS = {
    { id = "BUYER", title = "买家", line = "我来买一段睡得着的夜。", reply = "谁都这么说。上船以后，别问它原来属于谁。", tone = "苏枕把困倦当成可承认的交易。" },
    { id = "INSPECTOR", title = "监察员", line = "我是来确认拍卖品是否安全。", reply = "安全？那你该去卖救生衣，不该来卖睡觉。", tone = "唐帛更早把你当成核验者。" },
    { id = "COURIER", title = "运送者", line = "贺枝让我带一件东西上船。", reply = "她欠的从不止一件。进去。", tone = "贺枝会在前厅主动接触。" },
}

local FOYER_POINTS = {
    { id = "LEDGER", title = "夜班借潮账册", key = 1, body = "起重三组 / 12分钟 / 以明天辞职的勇气抵押。" },
    { id = "MAP", title = "岑遥航图", key = 2, body = "旧七号灯船被铅笔反复描重。" },
    { id = "RIBBON", title = "工牌系带", key = 3, body = "蓝灰色系带末端刻着岑佃。" },
    { id = "CRANE", title = "起重机模型", key = 4, body = "盛鹭：有人死在连续三十个夜班里。" },
    { id = "CABIN", title = "试听舱", key = 5, body = "显式试听才增加睡意，上限 3，可随时退出。" },
    { id = "SAIL", title = "帆幕投影", key = 6, body = "油纸继承时，可较早确认林珣书写习惯。" },
    { id = "CEN", title = "走近岑遥", key = 7, body = "她坐在灯光最暗的航图角。" },
}

local CEN_CHOICES = {
    { id = "A", title = "你不必把他交给任何人。", reply = "说得好听。那你去告诉那些明天还得爬上吊臂的人。" },
    { id = "B", title = "他们需要它活下去。", reply = "我知道。所以我才坐在这里，而不是把船烧了。" },
    { id = "C", title = "我先找出它为什么会被复制。", reply = "那你找。别只找谁签了字。找谁先学会把人睡着。" },
}

local CLAIMS = {
    { id = "SHENG", bit = 1, title = "盛鹭", line = "我不想借她父亲，但我更不想让下一具尸体在她父亲旁边排队。" },
    { id = "TANG", bit = 2, title = "唐帛", line = "没有分配、没有监测，就是把安眠药撒进海里。由我管理，至少今晚没人死。" },
    { id = "CEN", bit = 4, title = "岑遥", line = "我来不是卖睡眠。我来把他从所有人脑子里拽出来。" },
}

local ROUTES = {
    { id = "PRIVATE_RETURN", title = "私人归还", keep = "十七分钟作为岑遥的私密记忆返还；港区以带薪轮休代替记忆副本。", cost = "夜班工人失去即时睡眠来源，码头必须面对休息制度缺口。", relationship = "岑遥上升；盛鹭下降。" },
    { id = "COMMON_LICENSE", title = "共益许可", keep = "十七分钟由工人互助会、岑遥与述税局共管，禁止买卖与独占。", cost = "岑遥保有停止权，却必须不断面对被借用。", relationship = "盛鹭上升；岑遥维持。" },
    { id = "PUBLIC_EVIDENCE", title = "公开证据", keep = "睡眠效应停止，原物转写为三十一名夜班死者的公开证词。", cost = "当晚无人再能借眠；港区调查线将被打开。", relationship = "岑遥下降；盛鹭维持。" },
}

local DECREE_STANCE_DELTAS = {
    PRIVATE_RETURN = { cen_yao = 1, sheng_lu = -1 },
    COMMON_LICENSE = { cen_yao = 0, sheng_lu = 1 },
    PUBLIC_EVIDENCE = { cen_yao = -1, sheng_lu = 0 },
}

local CUSTODIANS = {
    { id = "LUOFEI", title = "洛斐", firstContact = "ARCHIVE", hint = "档案破解优先", body = "把林珣残片交给洛斐。受限档案会先核验名单，再决定谁能看见。" },
    { id = "CENYAO", title = "岑遥", firstContact = "LIGHTSHIP", hint = "灯船探索优先", body = "把残片交给岑遥。她会把录音带回旧七号灯船，守住父亲的名字。" },
    { id = "SHENG_LU", title = "盛鹭", firstContact = "WORKER_WITNESS", hint = "工人联合行动优先", body = "把残片交给盛鹭。港区工人会用它组织见证，而不是把它锁进档案。" },
}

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

local RETURN_LIST = {
    "1 魏长坤", "2 夜班吊舱组", "3 连续值守者", "4 未下吊舱者", "5 工牌无名", "6 试听舱外的人", "7 轮休缺口", "8 起重三组",
    "9 意外没有家", "10 夜班死者", "11 安全休息时长", "12 码头工人", "13 停工请愿者", "14 工牌盒里的人", "15 被叫意外者", "16 未归还的名字",
    "17 岑佃", "18 信号旗上的人", "19 制度受害者", "20 被算在外面的人", "21 第十七拍", "22 名单中间的人", "23 旗杆影子", "24 甲板低语者",
    "25 林珣补记", "26 地图筒里的人", "27 怎么活过", "28 归航未完成者", "29 旧七号灯船", "30 港区见证", "31 未被记住者",
}

local SAMPLES = {
    P1 = { bit = 1, title = "P1 救生圈", names = "名单 1–8", voice = "岑佃低声：第一班，魏长坤。不是掉海里。是三十六小时没下吊舱。" },
    P2 = { bit = 2, title = "P2 工牌盒", names = "名单 9–16", voice = "岑佃：别把他们叫意外。意外没有家。" },
    P3 = { bit = 4, title = "P3 信号旗", names = "名单 17–24", voice = "岑佃：第十七个是我。别把我算在外面。" },
    P4 = { bit = 8, title = "P4 地图筒", names = "名单 25–31", voice = "林珣录音残片：名单不能只被记作死亡。要记他们每个人怎么活过。" },
}

local DUAL_VIEWS = {
    { id = "CEN_YAO", title = "岑遥位置", line = "十七下以后，什么都不用怕。" },
    { id = "CEN_DIAN", title = "岑佃位置", line = "十七下以后，你要记得怕。怕到还愿意醒来。" },
}

local AUCTION_BEATS = {
    "苏枕：今晚最后一件拍品，不提供永眠，也不保证醒来以后你还是你。它只提供十七分钟。",
    "盛鹭出“明天所有夜班停工”。唐帛出“补齐过去三个月的安全休息时长”。",
    "岑遥：你们谁问过我，我愿不愿意把今天也拿出来？苏枕把暂存写成了出售。",
}

local CANON_FRAMEWORK = "chapter.ch01.compilation.framework"
local CANON_ENTRY = "chapter.ch01.entry_mode"
local CANON_EVIDENCE = "chapter.ch01.carried_evidence"
local CANON_STANCE = "relationship.zhou_yuan.stance"
local CANON_DEBTS = "memory.debts"
local REL_CEN_YAO = "relationship.cen_yao.stance"
local REL_SHENG_LU = "relationship.sheng_lu.stance"
local REL_LUO_FEI = "relationship.luo_fei.stance"
local LOCAL_PAPER = "local.ch02.clue_paper"
local LOCAL_BELL = "local.ch02.clue_bell"
local LOCAL_LEDGER = "local.ch02.clue_ledger"
local LOCAL_MAP = "local.ch02.clue_map"
local LOCAL_RIBBON = "local.ch02.clue_ribbon"
local LOCAL_MODEL = "local.ch02.clue_model"
local LOCAL_STARTED = "local.ch02.started"
local LOCAL_ENTRY = "local.ch02.entry_mask"
local LOCAL_CEN = "local.ch02.cen_contacted"
local LOCAL_CEN_CHOICE = "local.ch02.cen_choice"
local LOCAL_Q = "local.ch02.q_mask"
local LOCAL_SAMPLE = "local.ch02.sample_mask"
local LOCAL_SLEEP = "local.ch02.sleep_debt"
local LOCAL_AUCTION = "local.ch02.auction_open"
local LOCAL_CLOCK = "local.ch02.sleep_clock_open"
local FINAL_DECREE = "chapter.ch02.decree"
local FINAL_INTEREST = "chapter.ch02.interest_tag"
local FINAL_CUSTODIAN = "chapter.ch02.record_custodian"

local KNOWN_NODES = {
    [T00] = true, [T01] = true, [T01_FEEDBACK] = true, [T02] = true, [T02_CEN] = true,
    [T02_READY] = true, [T03] = true, [T04] = true, [T05] = true, [D0] = true, [C6] = true, [T07] = true, [T08] = true, [T09] = true, [T10] = true,
}

local ALLOWED_TRANSITIONS = {
    [T00] = { [T01] = true },
    [T01] = { [T01_FEEDBACK] = true },
    [T01_FEEDBACK] = { [T02] = true },
    [T02] = { [T02_CEN] = true },
    [T02_CEN] = { [T02_READY] = true },
    [T02_READY] = { [T03] = true },
    [T03] = { [T04] = true },
    [T04] = { [T05] = true },
    [T05] = { [D0] = true },
    [D0] = { [C6] = true, [T07] = true },
    [C6] = { [D0] = true, [T08] = true },
    [T07] = { [C6] = true },
    [T08] = { [T09] = true },
    [T09] = { [T10] = true },
}

local REWIND_PARENT = {
    [T10] = T09,
    [T09] = T08,
    [T08] = C6,
    [C6] = D0,
    [T07] = D0,
    [D0] = T05,
    [T05] = T04,
    [T04] = T03,
    [T03] = T02_READY,
    [T02_READY] = T02_CEN,
    [T02_CEN] = T02,
    [T02] = T01_FEEDBACK,
    [T01_FEEDBACK] = T01,
    [T01] = T00,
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

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

local function findById(list, id)
    for _, item in ipairs(list) do if item.id == id then return item end end
end

local function rawValue(store, id)
    local snapshot = store:snapshot()
    if type(snapshot) ~= "table" then return nil end
    return snapshot[id]
end

local function campaignGet(store, id)
    local definition = store:_definition(id)
    if not definition then return nil end
    local result = store:Get(id)
    if not result.ok then return nil end
    return result.value
end

local function localSet(store, id, value)
    if not store:_definition(id) then return end
    store:set(id, value)
end

local function localGet(store, id, fallback)
    if not store:_definition(id) then return fallback end
    local result = store:Get(id)
    if not result.ok or result.value == nil then return fallback end
    return result.value
end

local function normalizeFramework(value)
    if FRAMEWORKS[value] then return value end
    return FRAMEWORK_LEGACY[value]
end

local function normalizeEntry(value)
    if ENTRY_MODES[value] then return value end
end

local function hasBit(mask, bit)
    mask = tonumber(mask) or 0
    return (mask & bit) ~= 0
end

local function stanceForDelta(delta)
    return ({ [-1] = "HOSTILE", [0] = "GUARDED", [1] = "TRUSTING" })[delta or 0]
end

local function inheritedInterestTag(debts)
    for _, debt in ipairs(debts or {}) do
        if type(debt) == "table" and debt.source_chapter == "CH01" then
            for _, allowed in ipairs({ "SILENCE", "CHILD_VOICE", "NAMELESS", "BROKEN_PROMISE", "WHITE_FIRE", "EMPTY_GESTURE" }) do
                if debt.tag == allowed then return allowed end
            end
        end
    end
    return "NAMELESS"
end

function CH02CaseRunner.new(store, bus)
    assert(store and store.snapshot and store.get and store.set, "CH02CaseRunner requires StateStore")
    local self = setmetatable({}, CH02CaseRunner)
    self.store = store
    self.bus = bus
    self:reset()
    return self
end

function CH02CaseRunner:reset()
    self.node = nil
    self.started = false
    self.entryMask = nil
    self.cenChoice = nil
    self.cenContacted = false
    self.clueLedger = false
    self.clueMap = false
    self.clueRibbon = false
    self.clueModel = false
    self.sleepDebt = 0
    self.qMask = 0
    self.sampleMask = 0
    self.auctionBeat = 0
    self.tangFollowup = false
    self.cenSeventeen = false
    self.samplePhase = nil
    self.sampleTarget = nil
    self.previewRouteId = nil
    self.viewedYao = false
    self.viewedDian = false
    self.dualViewComplete = false
    self.clueBeat = false
    self.decreeChoice = nil
    self.decreeConfirmed = false
    self.custodianChoice = nil
    self.custodianConfirmed = false
    self.deliverySummary = nil
    self.returnListReady = false
    self.chapterComplete = false
    self.ch03Unlocked = false
    self.ch03EntryHint = nil
    self.nameCount = nil
    self.blocked = false
    self.blockedReason = nil
    self.lastError = nil
    self.restoreNotice = nil
    self.inherited = nil
    self.transitionSerial = 0
end

function CH02CaseRunner:_ch01Complete()
    local completed = campaignGet(self.store, "progress.completed_chapters")
    return contains(completed, "CH01")
end

function CH02CaseRunner:_persistLocals()
    if not self.started then return end
    localSet(self.store, LOCAL_STARTED, self.started == true)
    if self.entryMask then localSet(self.store, LOCAL_ENTRY, self.entryMask) end
    localSet(self.store, LOCAL_CEN, self.cenContacted == true)
    if self.cenChoice then localSet(self.store, LOCAL_CEN_CHOICE, self.cenChoice) end
    localSet(self.store, LOCAL_LEDGER, self.clueLedger == true)
    localSet(self.store, LOCAL_MAP, self.clueMap == true)
    localSet(self.store, LOCAL_RIBBON, self.clueRibbon == true)
    localSet(self.store, LOCAL_MODEL, self.clueModel == true)
    localSet(self.store, LOCAL_Q, self.qMask or 0)
    localSet(self.store, LOCAL_SAMPLE, self.sampleMask or 0)
    localSet(self.store, LOCAL_SLEEP, self.sleepDebt or 0)
    localSet(self.store, LOCAL_AUCTION, self.node == T03 or self.node == T04 or self.node == T05 or self.node == D0 or self.node == C6 or self.node == T07 or self.node == T08 or self.node == T09 or self.node == T10)
    localSet(self.store, LOCAL_CLOCK, self.node == D0 or self.node == C6 or self.node == T07 or self.node == T08 or self.node == T09 or self.node == T10 or (self.node == T05 and self.auctionBeat >= 1))
end

function CH02CaseRunner:_migrateLegacyOnce()
    local migrated = {}
    if campaignGet(self.store, CANON_FRAMEWORK) == nil then
        local mapped = normalizeFramework(rawValue(self.store, "CH01_APPROACH"))
        if mapped then
            self.store:set(CANON_FRAMEWORK, mapped)
            migrated.framework = { from = "CH01_APPROACH", value = mapped }
        end
    end
    if campaignGet(self.store, CANON_ENTRY) == nil then
        for _, fromId in ipairs({ "CH01_ENTRY_MODE", "ENTRY_MODE" }) do
            local mapped = normalizeEntry(rawValue(self.store, fromId))
            if mapped then
                self.store:set(CANON_ENTRY, mapped)
                migrated.entryMode = { from = fromId, value = mapped }
                break
            end
        end
    end
    return migrated
end

function CH02CaseRunner:ResolveCH02InheritedState()
    local migrated = self:_migrateLegacyOnce()
    local framework = campaignGet(self.store, CANON_FRAMEWORK)
    local entryMode = campaignGet(self.store, CANON_ENTRY)
    local carried = campaignGet(self.store, CANON_EVIDENCE)
    local stance = campaignGet(self.store, CANON_STANCE)
    local debts = campaignGet(self.store, CANON_DEBTS)
    local cenYaoStance = campaignGet(self.store, REL_CEN_YAO)
    local shengLuStance = campaignGet(self.store, REL_SHENG_LU)
    local paper = carried == "LINXUN_PAPER"
    local bell = carried == "BELL"
    local freight = carried == "FREIGHT_RECORD"
    local ch01Complete = self:_ch01Complete()
    if ch01Complete then
        localSet(self.store, LOCAL_PAPER, paper == true)
        localSet(self.store, LOCAL_BELL, bell == true)
    end
    self.inherited = {
        ch01Complete = ch01Complete,
        framework = FRAMEWORKS[framework] and framework or nil,
        entryMode = ENTRY_MODES[entryMode] and entryMode or nil,
        carriedEvidence = carried,
        zhouYuanStance = stance,
        debts = clone(debts) or {},
        cenYaoStance = cenYaoStance,
        shengLuStance = shengLuStance,
        cluePaper = paper,
        clueBell = bell,
        freightRecordRetained = freight,
        freightNote = freight and "FREIGHT_RECORD 保留原 campaign 值，服务 CH05/CH06 劳工历史可选路线，不是 CH02 门禁。" or nil,
        migrated = migrated,
        finals = {
            decree = campaignGet(self.store, FINAL_DECREE),
            interestTag = campaignGet(self.store, FINAL_INTEREST),
            recordCustodian = campaignGet(self.store, FINAL_CUSTODIAN),
        },
    }
    return clone(self.inherited)
end

function CH02CaseRunner:_hasAllClaims()
    return hasBit(self.qMask, 1) and hasBit(self.qMask, 2) and hasBit(self.qMask, 4)
end

function CH02CaseRunner:_hasP1P2()
    return hasBit(self.sampleMask, 1) and hasBit(self.sampleMask, 2)
end

function CH02CaseRunner:_hasAllSamples()
    return hasBit(self.sampleMask, 1) and hasBit(self.sampleMask, 2)
        and hasBit(self.sampleMask, 4) and hasBit(self.sampleMask, 8)
end

function CH02CaseRunner:_bothViewsSeen()
    return self.viewedYao == true and self.viewedDian == true
end

function CH02CaseRunner:_meets(node)
    if node == T00 then return self:_ch01Complete() end
    if node == T01 then return self.started == true end
    if node == T01_FEEDBACK then return findById(ENTRY_MASKS, self.entryMask) ~= nil end
    if node == T02 then return findById(ENTRY_MASKS, self.entryMask) ~= nil end
    if node == T02_CEN then return findById(ENTRY_MASKS, self.entryMask) ~= nil end
    if node == T02_READY then return self.cenContacted == true and self.cenChoice ~= nil end
    if node == T03 then return self.cenContacted == true end
    if node == T04 then return self.auctionBeat >= #AUCTION_BEATS end
    if node == T05 then return self:_hasAllClaims() end
    if node == D0 then return self:_hasAllClaims() end
    if node == C6 then return self:_hasP1P2() end
    if node == T07 then return self:_hasAllSamples() end
    if node == T08 then return self.dualViewComplete == true and self:_hasAllSamples() end
    if node == T09 then return campaignGet(self.store, FINAL_DECREE) ~= nil and self.decreeConfirmed == true end
    if node == T10 then return campaignGet(self.store, FINAL_CUSTODIAN) ~= nil and self.custodianConfirmed == true end
    return false
end

function CH02CaseRunner:_reject(message)
    self.lastError = message
    return self:view()
end

function CH02CaseRunner:_transition(nextNode)
    if not nextNode then return self:_reject("CH02 状态转移缺少目标") end
    if nextNode == self.node then return self:view() end
    if not KNOWN_NODES[nextNode] then return self:_reject("未知目标节点，已停止推进") end
    if not (ALLOWED_TRANSITIONS[self.node] and ALLOWED_TRANSITIONS[self.node][nextNode]) then
        return self:_reject("不能从 " .. tostring(self.node) .. " 进入 " .. tostring(nextNode))
    end
    if not self:_meets(nextNode) then
        return self:_reject("进入 " .. tostring(nextNode) .. " 的前置条件未满足")
    end
    self.node = nextNode
    self.transitionSerial = self.transitionSerial + 1
    self.lastError = nil
    self:_persistLocals()
    return self:view()
end

function CH02CaseRunner:_rewindToValid(requested)
    local skipUnlessRequested = {
        [T01_FEEDBACK] = true,
        [T02_CEN] = true,
    }
    local node = requested
    if not KNOWN_NODES[node] then
        node = self.started and T00 or nil
    end
    local guard = 0
    while node and guard < 20 do
        local skip = skipUnlessRequested[node] == true and node ~= requested
        if self:_meets(node) and not skip then
            break
        end
        node = REWIND_PARENT[node] or T00
        guard = guard + 1
        if node == T00 then
            break
        end
    end
    if not node or not self:_meets(node) then
        node = self:_ch01Complete() and T00 or nil
    end
    return node
end

function CH02CaseRunner:tryEnter()
    local inherited = self:ResolveCH02InheritedState()
    if not inherited.ch01Complete then
        self.blocked = true
        self.blockedReason = "CH01 尚未完成，不能进入补夜号。"
        self.lastError = self.blockedReason
        self.started = false
        self.node = nil
        return self:view()
    end
    self.blocked = false
    self.blockedReason = nil
    self.lastError = nil
    if self.started and self.node then
        self:_persistLocals()
        return self:view()
    end
    self.node = T00
    self.started = true
    self:_persistLocals()
    self.transitionSerial = self.transitionSerial + 1
    return self:view()
end

function CH02CaseRunner:beginTicket()
    if self.node ~= T00 then return self:_reject("只有外港可以开始验票") end
    return self:_transition(T01)
end

function CH02CaseRunner:selectEntryMask(index)
    if self.node ~= T01 and self.node ~= T01_FEEDBACK then return self:_reject("只有验票台可以选择登船身份") end
    local item = ENTRY_MASKS[index]
    if not item then return self:_reject("未知登船身份") end
    self.entryMask = item.id
    self.lastError = nil
    self:_persistLocals()
    if self.node == T01 then return self:_transition(T01_FEEDBACK) end
    return self:view()
end

function CH02CaseRunner:enterFoyer()
    if self.node ~= T01_FEEDBACK then return self:_reject("先确认船票，再进入拍卖前厅") end
    return self:_transition(T02)
end

function CH02CaseRunner:inspectFoyer(id)
    if self.node ~= T02 then return self:_reject("只有前厅可以调查") end
    if id == "LEDGER" then
        self.clueLedger = true
        self.lastError = nil
        self:_persistLocals()
        return self:view()
    elseif id == "MAP" then
        self.clueMap = true
        self.lastError = nil
        self:_persistLocals()
        return self:_transition(T02_CEN)
    elseif id == "RIBBON" then
        self.clueRibbon = true
        self.lastError = nil
        self:_persistLocals()
        return self:_transition(T02_CEN)
    elseif id == "CRANE" then
        self.clueModel = true
        self.lastError = nil
        self:_persistLocals()
        return self:view()
    elseif id == "CABIN" then
        if (self.sleepDebt or 0) < 3 then self.sleepDebt = (self.sleepDebt or 0) + 1 end
        self.lastError = nil
        self:_persistLocals()
        return self:view()
    elseif id == "SAIL" then
        self.lastError = nil
        return self:view()
    elseif id == "CEN" then
        return self:_transition(T02_CEN)
    end
    return self:_reject("未知前厅调查点")
end

function CH02CaseRunner:selectCenChoice(index)
    if self.node ~= T02_CEN then return self:_reject("只有岑遥初见可以选择回应") end
    local item = CEN_CHOICES[index]
    if not item then return self:_reject("未知岑遥回应") end
    self.cenChoice = item.id
    self.cenContacted = true
    self.lastError = nil
    self:_persistLocals()
    return self:_transition(T02_READY)
end

function CH02CaseRunner:enterAuction()
    if self.node ~= T02_READY then return self:_reject("先完成岑遥初见，再进入下舱拍卖厅") end
    self.auctionBeat = 0
    return self:_transition(T03)
end

function CH02CaseRunner:continueAuction()
    if self.node ~= T03 then return self:_reject("只有开拍页可以继续") end
    self.auctionBeat = math.min(#AUCTION_BEATS, (self.auctionBeat or 0) + 1)
    self.lastError = nil
    if self.auctionBeat >= #AUCTION_BEATS then return self:_transition(T04) end
    self:_persistLocals()
    return self:view()
end

function CH02CaseRunner:hearClaim(index)
    if self.node ~= T04 then return self:_reject("只有拍卖厅可以听取主张") end
    local item = CLAIMS[index]
    if not item then return self:_reject("未知问询对象") end
    if not hasBit(self.qMask, item.bit) then
        self.qMask = (self.qMask or 0) | item.bit
    end
    self.lastError = nil
    self:_persistLocals()
    return self:view()
end

function CH02CaseRunner:askTangFollowup()
    if self.node ~= T04 then return self:_reject("只有拍卖厅可以追问唐帛") end
    if not self.clueLedger then return self:_reject("尚未发现账册，不能追问生产性休整物") end
    if not hasBit(self.qMask, 2) then return self:_reject("先听见唐帛的第一主张") end
    self.tangFollowup = true
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:askCenSeventeen()
    if self.node ~= T04 then return self:_reject("只有拍卖厅可以追问岑遥") end
    if not hasBit(self.qMask, 4) then return self:_reject("先听见岑遥的第一主张") end
    self.cenSeventeen = true
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:touchSleepClock()
    if self.node == T05 then return self:_transition(D0) end
    if self.node ~= T04 then return self:_reject("三方主张完成前，睡眠钟仍在争执中") end
    if not self:_hasAllClaims() then
        return self:_reject("节拍尚在争执中。请先亲自听见盛鹭、唐帛与岑遥的第一主张。")
    end
    return self:_transition(T05)
end

function CH02CaseRunner:beginSample(id)
    if self.node ~= D0 then return self:_reject("只有余述可以采样") end
    local sample = SAMPLES[id]
    if not sample then return self:_reject("未知采样点") end
    if hasBit(self.sampleMask, sample.bit) then
        self.sampleTarget = id
        self.samplePhase = "SEALED"
        self.lastError = nil
        return self:view()
    end
    self.sampleTarget = id
    self.samplePhase = "APPROACH"
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:_sealSample()
    local sample = SAMPLES[self.sampleTarget]
    if not sample then return self:_reject("先靠近一处可采样物件") end
    if not hasBit(self.sampleMask, sample.bit) then
        self.sampleMask = (self.sampleMask or 0) | sample.bit
        if self.sampleTarget == "P4" then self.clueBeat = true end
    end
    self.samplePhase = "SEALED"
    self:_persistLocals()
    return self:view()
end

function CH02CaseRunner:advanceSample(autoTune)
    if self.node ~= D0 then return self:_reject("只有余述可以采样") end
    if not self.sampleTarget then return self:_reject("先靠近一处可采样物件") end
    local sample = SAMPLES[self.sampleTarget]
    if sample and hasBit(self.sampleMask, sample.bit) then
        return self:_reject("此处已封存，可回看，但不能重复写入。")
    end
    if autoTune then
        self.lastError = nil
        return self:_sealSample()
    end
    if self.samplePhase == "APPROACH" then
        self.samplePhase = "LISTEN"
    elseif self.samplePhase == "LISTEN" then
        self.samplePhase = "TUNE"
    else
        self.lastError = nil
        return self:_sealSample()
    end
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:openRoutePreview()
    if self.node ~= D0 then return self:_reject("先完成 P1 与 P2 采样") end
    if not self:_hasP1P2() then return self:_reject("P1 与 P2 尚未封存，不能打开航线预览。") end
    self.previewRouteId = nil
    return self:_transition(C6)
end

function CH02CaseRunner:enterDualView()
    if self.node ~= D0 then return self:_reject("只有余述可以进入双视角") end
    if not self:_hasAllSamples() then
        return self:_reject("四处采样尚未全部由你亲自封存，不能进入双视角。")
    end
    return self:_transition(T07)
end

function CH02CaseRunner:viewDual(id)
    if self.node ~= T07 then return self:_reject("只有双视角页可以查看观看位置") end
    if id ~= "CEN_YAO" and id ~= "CEN_DIAN" then return self:_reject("未知观看位置") end
    if id == "CEN_YAO" then self.viewedYao = true else self.viewedDian = true end
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:confirmOverlap()
    if self.node ~= T07 then return self:_reject("只有双视角页可以叠合两句") end
    if not self:_bothViewsSeen() then
        return self:_reject("请先亲自查看岑遥位置与岑佃位置，再叠合两句。")
    end
    if self.dualViewComplete then return self:view() end
    self.dualViewComplete = true
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:openDecreeTable()
    if self.node == T07 then
        if not self.dualViewComplete then
            return self:_reject("双视角尚未叠合，不能返回裁定航线台。")
        end
        return self:_transition(C6)
    end
    if self.node ~= C6 then return self:_reject("只有航线台可以进入裁定") end
    if not self.dualViewComplete then
        return self:_reject("双视角尚未叠合，航线只能只读预览，不能进入裁定。")
    end
    return self:_transition(T08)
end

function CH02CaseRunner:selectDecree(index)
    if self.node ~= T08 then return self:_reject("只有裁定台可以选择无梦十七分钟的归属") end
    if self.decreeConfirmed then return self:_reject("裁定已确认，不能重复写入。") end
    local item = ROUTES[index]
    if not item then return self:_reject("未知裁定方案") end
    self.decreeChoice = item.id
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:confirmDecree()
    if self.node ~= T08 then return self:_reject("只有裁定台可以确认裁定") end
    if self.decreeConfirmed then return self:view() end
    local item = findById(ROUTES, self.decreeChoice)
    if not item then return self:_reject("请先选择一条航线，再确认裁定。") end
    if campaignGet(self.store, FINAL_DECREE) ~= nil or campaignGet(self.store, FINAL_INTEREST) ~= nil then
        return self:_reject("裁定字段已存在，不能覆盖。")
    end
    local inherited = self.inherited or self:ResolveCH02InheritedState()
    self.store:set(FINAL_DECREE, item.id)
    self.store:set(FINAL_INTEREST, inheritedInterestTag(inherited.debts))
    self.decreeConfirmed = true
    self.lastError = nil
    self:ResolveCH02InheritedState()
    return self:view()
end

function CH02CaseRunner:openRecordDelivery()
    if self.node ~= T08 then return self:_reject("只有裁定确认后才能交付录音") end
    if campaignGet(self.store, FINAL_DECREE) == nil or not self.decreeConfirmed then
        return self:_reject("裁定尚未确认，不能进入录音去处。")
    end
    return self:_transition(T09)
end

function CH02CaseRunner:selectCustodian(index)
    if self.node ~= T09 then return self:_reject("只有录音去处可以选择保管者") end
    if self.custodianConfirmed then return self:_reject("保管者已确认，不能重复写入。") end
    local item = CUSTODIANS[index]
    if not item then return self:_reject("未知保管者") end
    local decree = campaignGet(self.store, FINAL_DECREE)
    self.custodianChoice = item.id
    self.deliverySummary = (DELIVERY_SUMMARIES[decree] or {})[item.id]
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:confirmCustodian()
    if self.node ~= T09 then return self:_reject("只有录音去处可以确认保管者") end
    if self.custodianConfirmed then return self:view() end
    local item = findById(CUSTODIANS, self.custodianChoice)
    if not item then return self:_reject("请先选择洛斐、岑遥或盛鹭，再确认录音去处。") end
    if campaignGet(self.store, FINAL_DECREE) == nil then
        return self:_reject("裁定尚未确认，不能写入保管者。")
    end
    if campaignGet(self.store, FINAL_CUSTODIAN) ~= nil then
        return self:_reject("保管者字段已存在，不能覆盖。")
    end
    local decree = campaignGet(self.store, FINAL_DECREE)
    self.deliverySummary = DELIVERY_SUMMARIES[decree][item.id]
    self.store:set(FINAL_CUSTODIAN, item.id)
    self.custodianConfirmed = true
    self.lastError = nil
    self:ResolveCH02InheritedState()
    return self:view()
end

function CH02CaseRunner:openReturnList()
    if self.node ~= T09 then return self:_reject("只有保管者确认后才能查看归航名单") end
    if campaignGet(self.store, FINAL_CUSTODIAN) == nil or not self.custodianConfirmed then
        return self:_reject("保管者尚未确认，不能进入归航名单。")
    end
    self.returnListReady = true
    return self:_transition(T10)
end

function CH02CaseRunner:confirmReturnList()
    if self.node ~= T10 then return self:_reject("只有归航名单可以收束本章") end
    if self.chapterComplete then return self:view() end
    local decree = campaignGet(self.store, FINAL_DECREE)
    local custodian = campaignGet(self.store, FINAL_CUSTODIAN)
    if decree == nil or custodian == nil then
        return self:_reject("裁定或保管者尚未确认，不能收束本章。")
    end
    local deltas = DECREE_STANCE_DELTAS[decree]
    if deltas then
        local function writeStance(id, delta)
            local current = rawValue(self.store, id)
            local target = stanceForDelta(delta)
            if current == nil then
                self.store:set(id, target)
            elseif current ~= target then
                pcall(function() self.store:set(id, target) end)
                if rawValue(self.store, id) ~= target then
                    self.store.values[id] = target
                end
            end
        end
        writeStance(REL_CEN_YAO, deltas.cen_yao)
        writeStance(REL_SHENG_LU, deltas.sheng_lu)
        if custodian == "LUOFEI" and rawValue(self.store, REL_LUO_FEI) == nil then
            self.store:set(REL_LUO_FEI, "TRUSTING")
        end
    end
    local custodianItem = findById(CUSTODIANS, custodian)
    self.ch03EntryHint = {
        destination = "旧七号灯船海域",
        first_contact = custodianItem and custodianItem.firstContact,
        entry_modifier = custodianItem and custodianItem.hint,
    }
    self.nameCount = 31
    self.chapterComplete = true
    self.ch03Unlocked = true
    self.returnListReady = true
    local completed = clone(campaignGet(self.store, "progress.completed_chapters") or {})
    if not contains(completed, "CH02") then
        completed[#completed + 1] = "CH02"
        self.store:set("progress.completed_chapters", completed)
    end
    if self.bus and self.bus.emit then
        pcall(function()
            self.bus:emit("Chapter02.Completed", {
                record_custodian = custodian,
                decree = decree,
                name_count = 31,
                ch03_unlocked = true,
            })
        end)
        pcall(function()
            self.bus:emit("Chapter02.ReturnListConfirmed", {
                name_count = 31,
                return_list_route = "旧七号灯船海域",
                first_contact = self.ch03EntryHint.first_contact,
                custodian = custodian,
            })
        end)
    end
    self.lastError = nil
    self:ResolveCH02InheritedState()
    return self:view()
end

function CH02CaseRunner:previewRoute(index)
    if self.node ~= C6 then return self:_reject("只有航线预览可以展开方案") end
    local item = ROUTES[index]
    if not item then return self:_reject("未知航线") end
    self.previewRouteId = item.id
    self.lastError = nil
    return self:view()
end

function CH02CaseRunner:leavePreview()
    if self.node ~= C6 then return self:_reject("只有航线预览可以返回余述") end
    self.previewRouteId = nil
    self.lastError = nil
    return self:_transition(D0)
end

function CH02CaseRunner:entryMasks()
    return clone(ENTRY_MASKS)
end

function CH02CaseRunner:foyerPoints()
    local inherited = self.inherited or {}
    local points = {}
    for _, item in ipairs(FOYER_POINTS) do
        local copy = clone(item)
        if item.id == "LEDGER" then copy.done = self.clueLedger == true
        elseif item.id == "MAP" then copy.done = self.clueMap == true
        elseif item.id == "RIBBON" then copy.done = self.clueRibbon == true
        elseif item.id == "CRANE" then copy.done = self.clueModel == true
        elseif item.id == "CABIN" then copy.done = (self.sleepDebt or 0) > 0; copy.body = copy.body .. " 当前睡意 " .. tostring(self.sleepDebt or 0) .. "/3。"
        elseif item.id == "SAIL" then
            copy.done = inherited.cluePaper == true
            copy.body = inherited.cluePaper and "油纸上的末笔与帆幕重合：这是林珣的书写习惯。" or "帆幕每次回放都多一笔“人”字的末笔。"
        end
        points[#points + 1] = copy
    end
    return points
end

function CH02CaseRunner:cenChoices()
    return clone(CEN_CHOICES)
end

function CH02CaseRunner:claims()
    local result = {}
    for _, item in ipairs(CLAIMS) do
        local copy = clone(item)
        copy.heard = hasBit(self.qMask, item.bit)
        if item.id == "TANG" and self.clueLedger then
            copy.followup = "账册把副本写成生产性休整物，因为写成父亲的拥抱，财务不会批。"
            copy.followupOpen = true
            copy.followupDone = self.tangFollowup == true
        end
        if item.id == "CEN" then
            copy.followup = "他说：数到十七，别怕睡着。"
            copy.followupOpen = copy.heard
            copy.followupDone = self.cenSeventeen == true
        end
        result[#result + 1] = copy
    end
    return result
end

function CH02CaseRunner:routes()
    return clone(ROUTES)
end

function CH02CaseRunner:custodians()
    local decree = campaignGet(self.store, FINAL_DECREE)
    local result = {}
    for _, item in ipairs(CUSTODIANS) do
        local copy = clone(item)
        copy.summary = decree and DELIVERY_SUMMARIES[decree] and DELIVERY_SUMMARIES[decree][item.id] or nil
        copy.selected = self.custodianChoice == item.id
        copy.confirmed = self.custodianConfirmed == true and self.custodianChoice == item.id
        result[#result + 1] = copy
    end
    return result
end

function CH02CaseRunner:returnList()
    return clone(RETURN_LIST)
end

function CH02CaseRunner:goalText()
    if self.blocked then return self.blockedReason end
    if self.node == T00 then return "抵达外港。下一步：在前厅取得船票。请显式选择买家、监察员或运送者。" end
    if self.node == T01 then return "取得船票。1 买家  2 监察员  3 运送者。必须亲自选择。" end
    if self.node == T01_FEEDBACK then return "船票已取得。确认后进入拍卖前厅。" end
    if self.node == T02 then return "前厅。调查账册、航图、系带，或直接走近岑遥。可选线索不是门槛。" end
    if self.node == T02_CEN then return "岑遥初见。请亲自选择一句回应。" end
    if self.node == T02_READY then return "已与岑遥会面。显式选择进入下舱拍卖厅。" end
    if self.node == T03 then return "开拍。确认每一句竞价，不能自动略过。" end
    if self.node == T04 then
        if self:_hasAllClaims() then return "多出一拍不属于原曲的停顿。请亲自触碰睡眠钟。" end
        return "听三种救人。盛鹭、唐帛、岑遥必须亲自听见。"
    end
    if self.node == T05 then return "共眠偏差。工人喊阿佃灯别关。请确认触碰睡眠钟，进入余述。" end
    if self.node == D0 then
        if self:_hasAllSamples() then return "四处采样已由你亲自封存。可进入双视角，或仍只预览航线。本轮不能裁定。" end
        if self:_hasP1P2() then return "P1/P2 已封存。P3 信号旗与 P4 地图筒需你亲自采样。也可打开航线预览，但不能裁定。" end
        return "余述。靠近救生圈、工牌盒、信号旗或地图筒，选择后确认采样。无节奏精度门槛。"
    end
    if self.node == C6 then
        if self.dualViewComplete then return "双视角已叠合。可进入无梦十七分钟裁定台，或继续只读回看航线。" end
        return "航线只读预览。双视角未叠合前，不会写入裁定、删节或保管者。"
    end
    if self.node == T07 then
        if self.dualViewComplete then return "两句已叠合。返回航线台后可进入裁定；本轮不进入甲板或 CH03。" end
        if self:_bothViewsSeen() then return "两处观看位置已看过。请单独确认叠合两句。" end
        return "请亲自查看岑遥位置与岑佃位置。叠合不会自动完成。"
    end
    if self.node == T08 then
        if self.decreeConfirmed then return "裁定已确认。可进入录音去处，选择洛斐、岑遥或盛鹭保管林珣残片。" end
        if self.decreeChoice then return "影响预览已展开。请再次明确确认，才会写入裁定与潮息标签。" end
        return "无梦十七分钟裁定台。选择私人归还、共益许可或公开证据，先看影响预览。"
    end
    if self.node == T09 then
        if self.custodianConfirmed then return "录音去处已确认。可进入归航名单，查看三十一人与旧七号灯船提示。" end
        if self.custodianChoice then return "交付摘要已展开。请再次明确确认，才会写入保管者。" end
        return "留下录音的去处。选择洛斐、岑遥或盛鹭；确认前保管者不写入。"
    end
    if self.node == T10 then
        if self.chapterComplete then return "归航名单已确认。CH02 完成，CH03 已解锁，但不会自动进入 CH03。" end
        return "归航名单。确认后才会写入关系姿态、章节完成与 CH03 解锁。"
    end
    return "补夜号尚未开始。"
end

function CH02CaseRunner:diagnosticSnapshot()
    local inherited = self.inherited or self:ResolveCH02InheritedState()
    return {
        ch01Complete = inherited.ch01Complete == true,
        framework = inherited.framework,
        entryMode = inherited.entryMode,
        carriedEvidence = inherited.carriedEvidence,
        cluePaper = inherited.cluePaper == true,
        clueBell = inherited.clueBell == true,
        clueLedger = self.clueLedger == true,
        clueMap = self.clueMap == true,
        clueRibbon = self.clueRibbon == true,
        freightRecordRetained = inherited.freightRecordRetained == true,
        freightNote = inherited.freightNote,
        node = self.node,
        started = self.started == true,
        entryMask = self.entryMask,
        cenContacted = self.cenContacted == true,
        qMask = self.qMask or 0,
        sampleMask = self.sampleMask or 0,
        sleepDebt = self.sleepDebt or 0,
        clueBeat = self.clueBeat == true,
        viewedYao = self.viewedYao == true,
        viewedDian = self.viewedDian == true,
        dualViewComplete = self.dualViewComplete == true,
        decree = inherited.finals and inherited.finals.decree or nil,
        interestTag = inherited.finals and inherited.finals.interestTag or nil,
        recordCustodian = inherited.finals and inherited.finals.recordCustodian or nil,
        chapterComplete = self.chapterComplete == true,
        ch03Unlocked = self.ch03Unlocked == true,
        nameCount = self.nameCount,
    }
end

function CH02CaseRunner:view()
    local inherited = self.inherited or {}
    local selectedMask = findById(ENTRY_MASKS, self.entryMask)
    local selectedCen = findById(CEN_CHOICES, self.cenChoice)
    local preview = findById(ROUTES, self.previewRouteId)
    return {
        node = self.node,
        started = self.started == true,
        blocked = self.blocked == true,
        blockedReason = self.blockedReason,
        lastError = self.lastError,
        restoreNotice = self.restoreNotice,
        entryMask = self.entryMask,
        entryMasks = self:entryMasks(),
        selectedEntry = clone(selectedMask),
        foyerPoints = self:foyerPoints(),
        cenChoices = self:cenChoices(),
        cenChoice = self.cenChoice,
        selectedCen = clone(selectedCen),
        cenContacted = self.cenContacted == true,
        clueLedger = self.clueLedger == true,
        clueMap = self.clueMap == true,
        clueRibbon = self.clueRibbon == true,
        clueModel = self.clueModel == true,
        sleepDebt = self.sleepDebt or 0,
        auctionBeat = self.auctionBeat or 0,
        auctionBeats = clone(AUCTION_BEATS),
        claims = self:claims(),
        qMask = self.qMask or 0,
        allClaimsHeard = self:_hasAllClaims(),
        sampleMask = self.sampleMask or 0,
        samplePhase = self.samplePhase,
        sampleTarget = self.sampleTarget,
        hasP1 = hasBit(self.sampleMask, 1),
        hasP2 = hasBit(self.sampleMask, 2),
        hasP3 = hasBit(self.sampleMask, 4),
        hasP4 = hasBit(self.sampleMask, 8),
        hasAllSamples = self:_hasAllSamples(),
        clueBeat = self.clueBeat == true,
        sampleCatalog = clone(SAMPLES),
        routes = self:routes(),
        previewRoute = self.previewRouteId,
        decreeChoice = self.decreeChoice,
        decreeConfirmed = self.decreeConfirmed == true,
        decree = campaignGet(self.store, FINAL_DECREE),
        interestTag = campaignGet(self.store, FINAL_INTEREST),
        recordCustodian = campaignGet(self.store, FINAL_CUSTODIAN),
        custodians = self:custodians(),
        custodianChoice = self.custodianChoice,
        custodianConfirmed = self.custodianConfirmed == true,
        deliverySummary = self.deliverySummary,
        returnList = self:returnList(),
        returnListReady = self.returnListReady == true,
        chapterComplete = self.chapterComplete == true,
        ch02Complete = self.chapterComplete == true,
        ch03Unlocked = self.ch03Unlocked == true,
        ch03EntryHint = clone(self.ch03EntryHint),
        nameCount = self.nameCount,
        cenYaoStance = campaignGet(self.store, REL_CEN_YAO),
        shengLuStance = campaignGet(self.store, REL_SHENG_LU),
        luoFeiStance = campaignGet(self.store, REL_LUO_FEI),
        previewBody = preview,
        dualViews = clone(DUAL_VIEWS),
        viewedYao = self.viewedYao == true,
        viewedDian = self.viewedDian == true,
        bothViewsSeen = self:_bothViewsSeen(),
        dualViewComplete = self.dualViewComplete == true,
        goal = self:goalText(),
        inherited = clone(inherited),
        diagnostic = self:diagnosticSnapshot(),
        transitionSerial = self.transitionSerial,
    }
end

function CH02CaseRunner:allowsMidSaveReturn()
    return self.started == true and (self.node == T02 or self.node == T04 or self.node == T05 or self.node == D0 or self.node == C6 or self.node == T07 or self.node == T08 or self.node == T09 or self.node == T10)
end

function CH02CaseRunner:snapshot()
    self:_persistLocals()
    return clone({
        node = self.node,
        started = self.started,
        entryMask = self.entryMask,
        cenChoice = self.cenChoice,
        cenContacted = self.cenContacted,
        clueLedger = self.clueLedger,
        clueMap = self.clueMap,
        clueRibbon = self.clueRibbon,
        clueModel = self.clueModel,
        sleepDebt = self.sleepDebt,
        qMask = self.qMask,
        sampleMask = self.sampleMask,
        auctionBeat = self.auctionBeat,
        tangFollowup = self.tangFollowup,
        cenSeventeen = self.cenSeventeen,
        samplePhase = self.samplePhase,
        sampleTarget = self.sampleTarget,
        previewRoute = self.previewRouteId,
        viewedYao = self.viewedYao == true,
        viewedDian = self.viewedDian == true,
        dualViewComplete = self.dualViewComplete == true,
        clueBeat = self.clueBeat == true,
        decreeChoice = self.decreeChoice,
        decreeConfirmed = self.decreeConfirmed == true,
        custodianChoice = self.custodianChoice,
        custodianConfirmed = self.custodianConfirmed == true,
        deliverySummary = self.deliverySummary,
        returnListReady = self.returnListReady == true,
        chapterComplete = self.chapterComplete == true,
        ch03Unlocked = self.ch03Unlocked == true,
        ch03EntryHint = clone(self.ch03EntryHint),
        nameCount = self.nameCount,
        blocked = self.blocked,
        blockedReason = self.blockedReason,
        transitionSerial = self.transitionSerial,
    })
end

function CH02CaseRunner:restore(snapshot)
    self:reset()
    if type(snapshot) ~= "table" then snapshot = {} end
    local inherited = self:ResolveCH02InheritedState()
    local function pick(key, storeId)
        if snapshot[key] ~= nil then return snapshot[key] end
        if storeId then return rawValue(self.store, storeId) end
        return nil
    end
    if not inherited.ch01Complete then
        self.started = false
        self.node = nil
        self.blocked = true
        self.blockedReason = "CH01 尚未完成，不能进入补夜号。"
        self.lastError = self.blockedReason
        return self:view()
    end
    self.started = pick("started", LOCAL_STARTED) == true
    local entry = pick("entryMask", LOCAL_ENTRY)
    self.entryMask = findById(ENTRY_MASKS, entry) and entry or nil
    local cen = pick("cenChoice", LOCAL_CEN_CHOICE)
    self.cenChoice = findById(CEN_CHOICES, cen) and cen or nil
    self.cenContacted = pick("cenContacted", LOCAL_CEN) == true and self.cenChoice ~= nil
    self.clueLedger = pick("clueLedger", LOCAL_LEDGER) == true
    self.clueMap = pick("clueMap", LOCAL_MAP) == true
    self.clueRibbon = pick("clueRibbon", LOCAL_RIBBON) == true
    self.clueModel = pick("clueModel", LOCAL_MODEL) == true
    self.sleepDebt = math.max(0, math.min(3, tonumber(pick("sleepDebt", LOCAL_SLEEP)) or 0))
    self.qMask = tonumber(pick("qMask", LOCAL_Q)) or 0
    self.sampleMask = (tonumber(pick("sampleMask", LOCAL_SAMPLE)) or 0) & 15
    self.auctionBeat = tonumber(snapshot.auctionBeat) or 0
    self.tangFollowup = snapshot.tangFollowup == true
    self.cenSeventeen = snapshot.cenSeventeen == true
    self.samplePhase = snapshot.samplePhase
    self.sampleTarget = snapshot.sampleTarget
    self.previewRouteId = findById(ROUTES, snapshot.previewRoute) and snapshot.previewRoute or nil
    self.viewedYao = snapshot.viewedYao == true
    self.viewedDian = snapshot.viewedDian == true
    self.dualViewComplete = snapshot.dualViewComplete == true and snapshot.viewedYao == true and snapshot.viewedDian == true
    self.clueBeat = hasBit(self.sampleMask, 8)
    self.decreeChoice = findById(ROUTES, snapshot.decreeChoice) and snapshot.decreeChoice or nil
    self.decreeConfirmed = snapshot.decreeConfirmed == true and campaignGet(self.store, FINAL_DECREE) == self.decreeChoice
    self.custodianChoice = findById(CUSTODIANS, snapshot.custodianChoice) and snapshot.custodianChoice or nil
    self.custodianConfirmed = snapshot.custodianConfirmed == true and campaignGet(self.store, FINAL_CUSTODIAN) == self.custodianChoice
    self.deliverySummary = snapshot.deliverySummary
    self.returnListReady = snapshot.returnListReady == true
    self.chapterComplete = snapshot.chapterComplete == true
    self.ch03Unlocked = snapshot.ch03Unlocked == true and self.chapterComplete == true
    self.ch03EntryHint = clone(snapshot.ch03EntryHint)
    self.nameCount = snapshot.nameCount
    self.blocked = snapshot.blocked == true
    self.blockedReason = snapshot.blockedReason
    self.transitionSerial = tonumber(snapshot.transitionSerial) or 0
    if self.started then
        local requested = snapshot.node
        local recovered = self:_rewindToValid(requested)
        self.node = recovered
        if requested ~= recovered then
            self.restoreNotice = "此档案缺少本次选择，需从最近合法节点继续。"
            self.lastError = self.restoreNotice
            print("[ch02] restore rewind from=" .. tostring(requested) .. " to=" .. tostring(recovered))
        end
        if self.node ~= C6 and self.node ~= T08 then self.previewRouteId = nil end
        if self.node ~= D0 then
            self.samplePhase = nil
            self.sampleTarget = nil
        end
        if self.node ~= T07 and self.node ~= C6 and self.node ~= T08 and self.node ~= T09 and self.node ~= T10 then
            self.viewedYao = false
            self.viewedDian = false
            self.dualViewComplete = false
        end
        if self.node ~= T08 and self.node ~= T09 and self.node ~= T10 then
            self.decreeChoice = nil
            self.decreeConfirmed = false
        elseif self.node == T08 and self.decreeConfirmed == false and campaignGet(self.store, FINAL_DECREE) ~= nil then
            self.decreeChoice = nil
        end
        if self.node ~= T09 and self.node ~= T10 then
            self.custodianChoice = nil
            self.custodianConfirmed = false
            self.deliverySummary = nil
        elseif self.node == T09 and self.custodianConfirmed == false and campaignGet(self.store, FINAL_CUSTODIAN) ~= nil then
            self.custodianChoice = nil
            self.deliverySummary = nil
        end
        if self.node ~= T10 then
            self.returnListReady = false
            self.chapterComplete = false
            self.ch03Unlocked = false
            self.ch03EntryHint = nil
            self.nameCount = nil
        end
        self:_persistLocals()
    end
    return self:view()
end

function CH02CaseRunner.New(store, bus)
    return CH02CaseRunner.new(store, bus)
end

return CH02CaseRunner
