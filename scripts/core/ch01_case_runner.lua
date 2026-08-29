local CH01CaseRunner = {}
CH01CaseRunner.__index = CH01CaseRunner

local ENTRY = "ENTRY"
local MARKET = "MARKET"
local QUESTION_POOL = "QUESTION_POOL"
local STATEMENT_PREVIEW = "STATEMENT_PREVIEW"
local STATEMENT_PLAYBACK = "STATEMENT_PLAYBACK"
local EVIDENCE_FEEDBACK = "EVIDENCE_FEEDBACK"
local RECOLLECTION = "RECOLLECTION"
local VIEWPOINT = "VIEWPOINT"
local RECONSTRUCTION = "RECONSTRUCTION"
local DRAFT = "DRAFT"
local REVIEW = "REVIEW"
local CONFIRM = "CONFIRM"
local ESCAPE = "ESCAPE"
local MANIFEST = "MANIFEST"
local AFTERMATH = "AFTERMATH"
local COMPLETE = "COMPLETE"

local BASE_QUESTIONS = {
    {
        id = "HE_GLASS", speaker = "闻絮", title = "玻璃里的人为什么会回来？",
        summary = "她出售的不是一段纪念，而是一句每天准时回来的称呼。",
        text = "闻雨叫我妈妈，叫得和活着时一模一样。玻璃里先有雾，再有她的手印；我知道那不是活人，可我还是每天把门留一条缝。直到她开始叫错我的名字——我才把那段记忆拿来交税。",
        evidence = { id = "MEM_MOTHER", title = "玻璃中的称呼", key = "闻雨叫我妈妈，叫得和活着时一模一样。", theme = "玻璃／回归者" },
    },
    {
        id = "ZHOU_SURVIVOR", speaker = "周原", title = "你为什么会是幸存者？",
        summary = "周原记得火灾里的三十七秒，也记得伤口在火后不肯结痂。",
        text = "我不是被谁救出来的。我是自己从货梯底下爬出来的，手臂上的伤从那以后一直往回长，像火还没决定烧到哪一天。所有人都说我欠闻絮一条命，可我只想要回我自己的那三十七秒。",
        evidence = { id = "MEM_SURVIVOR", title = "逆生的灼伤", key = "伤口像火还没决定烧到哪一天。", theme = "火灾／周原" },
    },
    {
        id = "SU_HANG_LEDGER", speaker = "苏杭", title = "借潮票是谁签下的？",
        summary = "苏杭手里的票据合法，却把目击者的记忆和签名拆成了两件事。",
        text = "票上签的是闻絮，见证栏也齐全。可见证人后来对我说，他不记得自己见过火，也不记得签过这张票。纸没有撒谎；它只是把一个人忘掉的那部分，也当成了付款。",
        evidence = { id = "MEM_RECORD", title = "失忆见证票", key = "纸没有撒谎；它把被忘掉的部分也当成了付款。", theme = "票据／火灾" },
    },
}

local DEEP_QUESTION = {
    id = "FIRE_SCAR_COMPARISON", speaker = "周原", title = "火灾、周原的伤口为什么在自愈？",
    summary = "把三份互相抵牾的证词放回同一场火里，伤口才显出它回退的方向。",
    text = "你们都把火说成了不同的东西：闻絮说它把人带回玻璃，苏杭说它把见证拆成票据。我只知道我的伤在往回长。也许它不是在愈合，是在替那场火补写一个没有我的版本。",
    evidence = { id = "MEM_FIRE_RECONSTRUCTION", title = "回退的火痕", key = "同一场火留下了三种都真实、却不能彼此替代的叙述。", theme = "火灾／回归者／玻璃" },
}

local FRAMEWORKS = {
    { id = "RETURN_OWNER", title = "归还原主", keep = "保留闻絮与周原各自拥有叙述的权利。", lose = "删去票据如何把见证人的遗忘折算成交易。" },
    { id = "PUBLIC_WITNESS", title = "公共共证", keep = "保留火灾的冲突版本，让城市共同承担其后果。", lose = "删去一部分私人称呼与归属，不替任何人证明唯一真相。" },
    { id = "TEMPORARY_SEAL", title = "临时封存", keep = "三方共管碎述，十二个月内不得继续流通。", lose = "删去火源争执，让裁定暂不假装完整。" },
}

local DETAILS = {
    { id = "DOOR_SOUND", title = "门响", keep = "保留门体受力的声纹。", lose = "周原对责任的追诉会失去具体声源。", tag = "SILENCE" },
    { id = "PLEA", title = "求救", keep = "保留闻雨最后的求救。", lose = "闻絮再也听不见那声称呼。", tag = "CHILD_VOICE" },
    { id = "NAME", title = "姓名", keep = "保留闻雨进入公共档案的姓名。", lose = "匿名档案会抹去她的名字。", tag = "NAMELESS" },
    { id = "PROMISE", title = "承诺", keep = "保留闻絮答应过的事。", lose = "她会忘记自己曾经许下的保护。", tag = "BROKEN_PROMISE" },
    { id = "FIRE_SOURCE", title = "火源", keep = "保留货运单旁的火源争执。", lose = "制度无法立即追问火从哪里来。", tag = "WHITE_FIRE" },
    { id = "EMBRACE", title = "拥抱", keep = "保留两人在火场最后的动作记忆。", lose = "他们同时抬手，却再也碰不到彼此。", tag = "EMPTY_GESTURE" },
}

local VIEWPOINTS = {
    { id = "P1", label = "厨房", witness = "闻絮", evidence = "MEM_MOTHER", text = "湿毛巾塞进门缝，闻絮把两个人往后窗引。", residue = "闻雨：我去拿铃。闻絮：别回头。" },
    { id = "P2", label = "楼道", witness = "周原", evidence = "MEM_SURVIVOR", text = "防火门先被外力撞开，‘不要开’只剩下半句。", residue = "右耳耳鸣压过金属撞击声。" },
    { id = "P3", label = "储物间", witness = "闻雨的痕迹", evidence = "MEM_DAUGHTER", text = "货架下有鞋尖和铜铃反光，声纹留下不完整的求救。", residue = "滴答，滴答，门口别回家。" },
}

local CARRIED = {
    { id = "LINXUN_PAPER", title = "林珣油纸", text = "油纸夹着一层尚未归档的声纹。" },
    { id = "BELL", title = "闻雨铜铃", text = "铜铃只响出一个不完整的音。" },
    { id = "FREIGHT_RECORD", title = "火灾货运单", text = "货运单上的火源争执还没有被写进公共记录。" },
}

local MARKET_ACTIONS = {
    { id = "RAINCOAT", title = "查看儿童雨衣", text = "雨下得很大，火还是烧得很直。" },
    { id = "RECORD", title = "听盲盒唱片", text = "滴答，滴答，门口别回家。" },
    { id = "CAT", title = "跟随铁栏外的猫", text = "排水口露出半张写着林珣笔迹的油纸。" },
}

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do if value == expected then return true end end
    return false
end

local function findQuestion(id)
    for _, item in ipairs(BASE_QUESTIONS) do if item.id == id then return item end end
    if id == DEEP_QUESTION.id then return DEEP_QUESTION end
end

local function normalizeFrameworkId(id)
    if id == "PRIVATE" then return "RETURN_OWNER" end
    if id == "PUBLIC" then return "PUBLIC_WITNESS" end
    if id == "TEMPORARY" then return "TEMPORARY_SEAL" end
    return id
end

local function normalizeDetailId(id)
    if id == "KEEP_NAME" then return "NAME" end
    if id == "OMIT_NAME" then return "PLEA" end
    return id
end

local function findById(list, id)
    for _, item in ipairs(list) do if item.id == id then return item end end
end

local KNOWN_STATES = {
    [ENTRY] = true, [MARKET] = true, [QUESTION_POOL] = true, [STATEMENT_PREVIEW] = true,
    [STATEMENT_PLAYBACK] = true, [EVIDENCE_FEEDBACK] = true, [RECOLLECTION] = true,
    [VIEWPOINT] = true, [RECONSTRUCTION] = true, [DRAFT] = true, [REVIEW] = true,
    [CONFIRM] = true, [ESCAPE] = true, [MANIFEST] = true, [AFTERMATH] = true, [COMPLETE] = true,
}

local ALLOWED_TRANSITIONS = {
    [ENTRY] = { [MARKET] = true },
    [MARKET] = { [QUESTION_POOL] = true },
    [QUESTION_POOL] = { [STATEMENT_PREVIEW] = true },
    [STATEMENT_PREVIEW] = { [STATEMENT_PLAYBACK] = true },
    [STATEMENT_PLAYBACK] = { [EVIDENCE_FEEDBACK] = true },
    [EVIDENCE_FEEDBACK] = { [QUESTION_POOL] = true, [RECOLLECTION] = true },
    [RECOLLECTION] = { [VIEWPOINT] = true },
    [VIEWPOINT] = { [RECONSTRUCTION] = true },
    [RECONSTRUCTION] = { [DRAFT] = true },
    [DRAFT] = { [REVIEW] = true },
    [REVIEW] = { [CONFIRM] = true, [DRAFT] = true },
    [CONFIRM] = { [ESCAPE] = true },
    [ESCAPE] = { [MANIFEST] = true },
    [MANIFEST] = { [AFTERMATH] = true },
    [AFTERMATH] = { [COMPLETE] = true },
}

local REWIND_PARENT = {
    [COMPLETE] = AFTERMATH,
    [AFTERMATH] = MANIFEST,
    [MANIFEST] = ESCAPE,
    [ESCAPE] = CONFIRM,
    [CONFIRM] = REVIEW,
    [REVIEW] = DRAFT,
    [DRAFT] = RECONSTRUCTION,
    [RECONSTRUCTION] = VIEWPOINT,
    [VIEWPOINT] = RECOLLECTION,
    [RECOLLECTION] = QUESTION_POOL,
    [EVIDENCE_FEEDBACK] = STATEMENT_PLAYBACK,
    [STATEMENT_PLAYBACK] = STATEMENT_PREVIEW,
    [STATEMENT_PREVIEW] = QUESTION_POOL,
    [QUESTION_POOL] = MARKET,
    [MARKET] = ENTRY,
}

local ECHO_BY_CARRY = {
    LINXUN_PAPER = "油纸里的第二层声纹在洛斐频道中醒来。",
    BELL = "铜铃在卷宗夹中自己响了一次。",
    FREIGHT_RECORD = "货运单上的火源争执被梁未注意到。",
}

local function sanitizeIdList(list, catalog)
    local result = {}
    for _, item in ipairs(list or {}) do
        if type(item) == "string" and findById(catalog, item) and not contains(result, item) then
            result[#result + 1] = item
        end
    end
    return result
end

local function knownFramework(id)
    return id and findById(FRAMEWORKS, id) or nil
end

local function knownDetail(id)
    return id and findById(DETAILS, id) or nil
end

local function knownCarried(id)
    return id and findById(CARRIED, id) or nil
end

function CH01CaseRunner.new()
    local self = setmetatable({}, CH01CaseRunner)
    self:reset(); return self
end

function CH01CaseRunner:reset()
    self.state = ENTRY
    self.entryMode = nil
    self.marketSeen = {}
    self.completed = {}
    self.evidence = {}
    self.pending = nil
    self.feedback = nil
    self.pendingViewpoint = nil
    self.completedViewpoints = {}
    self.framework = nil
    self.detail = nil
    self.carriedEvidence = nil
    self.draftCommitted = false
    self.completedChapter = false
    self.transitionSerial = 0
    self.lastError = nil
    self.restoreNotice = nil
end

function CH01CaseRunner:_hasDeepQuestion()
    return contains(self.completed, DEEP_QUESTION.id)
end

function CH01CaseRunner:_hasAllViewpoints()
    return contains(self.completedViewpoints, "P1")
        and contains(self.completedViewpoints, "P2")
        and contains(self.completedViewpoints, "P3")
end

function CH01CaseRunner:_pendingReady()
    return type(self.pending) == "table" and type(self.pending.text) == "string"
        and type(self.pending.evidence) == "table" and type(self.pending.evidence.id) == "string"
end

function CH01CaseRunner:_meets(state)
    if state == ENTRY then return true end
    if state == MARKET or state == QUESTION_POOL then return self.entryMode ~= nil end
    if state == STATEMENT_PREVIEW or state == STATEMENT_PLAYBACK then return self:_pendingReady() end
    if state == EVIDENCE_FEEDBACK then
        return self:_pendingReady() and type(self.feedback) == "table" and type(self.feedback.evidence) == "table"
    end
    if state == RECOLLECTION or state == VIEWPOINT then
        return self:_hasDeepQuestion()
    end
    if state == RECONSTRUCTION or state == DRAFT then
        return self:_hasDeepQuestion() and self:_hasAllViewpoints()
    end
    if state == REVIEW or state == CONFIRM then
        return self:_hasDeepQuestion() and self:_hasAllViewpoints()
            and knownFramework(self.framework) and knownDetail(self.detail)
    end
    if state == ESCAPE then
        return self:_hasDeepQuestion() and self:_hasAllViewpoints()
            and knownFramework(self.framework) and knownDetail(self.detail)
            and self.draftCommitted == true
    end
    if state == MANIFEST or state == AFTERMATH then
        return self:_hasDeepQuestion() and self:_hasAllViewpoints()
            and knownFramework(self.framework) and knownDetail(self.detail)
            and self.draftCommitted == true and knownCarried(self.carriedEvidence)
    end
    if state == COMPLETE then
        return self:_hasDeepQuestion() and self:_hasAllViewpoints()
            and knownFramework(self.framework) and knownDetail(self.detail)
            and self.draftCommitted == true and knownCarried(self.carriedEvidence)
            and self.completedChapter == true
    end
    return false
end

function CH01CaseRunner:_reject(message)
    self.lastError = message
    return self:view()
end

function CH01CaseRunner:_transition(nextState)
    if not nextState then return self:_reject("CH01 状态转移缺少目标") end
    if nextState == self.state then return self:view() end
    if not KNOWN_STATES[nextState] then return self:_reject("未知目标状态，已停止推进") end
    if not (ALLOWED_TRANSITIONS[self.state] and ALLOWED_TRANSITIONS[self.state][nextState]) then
        return self:_reject("不能从 " .. tostring(self.state) .. " 进入 " .. tostring(nextState))
    end
    if not self:_meets(nextState) then
        return self:_reject("进入 " .. tostring(nextState) .. " 的前置条件未满足")
    end
    self.state = nextState
    self.transitionSerial = self.transitionSerial + 1
    self.lastError = nil
    self.restoreNotice = nil
    return self:view()
end

function CH01CaseRunner:_rewindToValid(requested)
    local state = requested
    if state == "ECHO" then state = COMPLETE end
    if not KNOWN_STATES[state] then state = ENTRY end
    local guard = 0
    while state and not self:_meets(state) and guard < 20 do
        state = REWIND_PARENT[state] or ENTRY
        guard = guard + 1
    end
    if not state or not self:_meets(state) then state = ENTRY end
    return state
end

function CH01CaseRunner:_clearUnearnedDraft()
    if not self:_hasAllViewpoints() then
        self.framework = nil
        self.detail = nil
        self.draftCommitted = false
        self.carriedEvidence = nil
        self.completedChapter = false
        return
    end
    if not knownFramework(self.framework) then self.framework = nil end
    if not knownDetail(self.detail) then self.detail = nil end
    if not (self.framework and self.detail) then
        self.draftCommitted = false
        self.carriedEvidence = nil
        self.completedChapter = false
        return
    end
    if self.draftCommitted ~= true then
        self.carriedEvidence = nil
        self.completedChapter = false
        return
    end
    if not knownCarried(self.carriedEvidence) then
        self.carriedEvidence = nil
        self.completedChapter = false
        return
    end
    if self.completedChapter ~= true then self.completedChapter = false end
end

function CH01CaseRunner:entryModes()
    return {
        { id = "OFFICIAL", title = "出示税吏身份", text = "述税局。开门。" },
        { id = "BUYER", title = "伪装成买家", text = "我想找一段没交过税的声音。" },
        { id = "HE_BRANCH", title = "报贺枝名字", text = "贺枝让我来取一件寄存物。" },
    }
end

function CH01CaseRunner:marketActions() return clone(MARKET_ACTIONS) end
function CH01CaseRunner:carriedEvidenceOptions() return clone(CARRIED) end
function CH01CaseRunner:viewpointOptions() return clone(VIEWPOINTS) end
function CH01CaseRunner:frameworks() return clone(FRAMEWORKS) end
function CH01CaseRunner:details() return clone(DETAILS) end

function CH01CaseRunner:chooseEntry(index)
    if self.state ~= ENTRY then return self:_reject("只有入口页可以选择身份") end
    local item = self:entryModes()[index]
    if not item then return self:_reject("未知入口身份") end
    self.entryMode = item.id
    return self:_transition(MARKET)
end

function CH01CaseRunner:inspectMarket(index)
    if self.state ~= MARKET then return self:_reject("只有镜市页可以观察摊位") end
    if not MARKET_ACTIONS[index] then return self:_reject("未知摊位") end
    self.marketSeen[MARKET_ACTIONS[index].id] = true
    self.lastError = nil
    return self:view()
end

function CH01CaseRunner:enterInquiry()
    if self.state ~= MARKET then return self:_reject("只有镜市页可以进入问询") end
    return self:_transition(QUESTION_POOL)
end

function CH01CaseRunner:_isDeepUnlocked() return #self.completed >= #BASE_QUESTIONS end

function CH01CaseRunner:questions()
    local result = {}
    for _, item in ipairs(BASE_QUESTIONS) do
        result[#result + 1] = { id = item.id, speaker = item.speaker, title = item.title, summary = item.summary,
            complete = contains(self.completed, item.id), available = not contains(self.completed, item.id), unlockReason = nil }
    end
    result[#result + 1] = { id = DEEP_QUESTION.id, speaker = DEEP_QUESTION.speaker, title = DEEP_QUESTION.title,
        summary = DEEP_QUESTION.summary, complete = contains(self.completed, DEEP_QUESTION.id),
        available = self:_isDeepUnlocked() and not contains(self.completed, DEEP_QUESTION.id),
        unlockReason = self:_isDeepUnlocked() and "已核对闻絮、周原与苏杭的三份基础证词。" or "需要核对闻絮、周原与苏杭的三份基础证词。" }
    return result
end

function CH01CaseRunner:selectQuestion(index)
    if self.state ~= QUESTION_POOL then return self:_reject("只有问询池可以选择问题") end
    local question = self:questions()[index]
    if not question or not question.available then return self:_reject("该问题锁定或已收录") end
    local source = findQuestion(question.id)
    if not source or not source.text or not source.evidence then
        return self:_reject("预览材料不完整，无法进入确认页")
    end
    self.pending = clone(source)
    self.feedback = nil
    return self:_transition(STATEMENT_PREVIEW)
end

function CH01CaseRunner:confirmStatement()
    if self.state == STATEMENT_PLAYBACK or self.state == EVIDENCE_FEEDBACK then return self:view() end
    if self.state ~= STATEMENT_PREVIEW then return self:_reject("确认陈述只能在预览页进行") end
    if not self:_pendingReady() then return self:_reject("预览材料不完整，无法播放证词") end
    return self:_transition(STATEMENT_PLAYBACK)
end

function CH01CaseRunner:continueStatement()
    if self.state == EVIDENCE_FEEDBACK then return self:view() end
    if self.state ~= STATEMENT_PLAYBACK then return self:_reject("只有播放页可以收录证据") end
    if not self:_pendingReady() then return self:_reject("播放材料不完整，无法收录证据") end
    if not contains(self.completed, self.pending.id) then
        self.completed[#self.completed + 1] = self.pending.id
        self.evidence[#self.evidence + 1] = clone(self.pending.evidence)
    end
    local deepUnlocked = self:_isDeepUnlocked()
    self.feedback = {
        evidence = clone(self.pending.evidence),
        unlocked = deepUnlocked,
        unlockReason = deepUnlocked and "三份基础证词已齐，火灾与逆生伤口的比对入口已开启。" or nil,
    }
    return self:_transition(EVIDENCE_FEEDBACK)
end

function CH01CaseRunner:continueFeedback()
    if self.state ~= EVIDENCE_FEEDBACK then return self:_reject("只有证据反馈页可以继续") end
    local deep = self.pending and self.pending.id == DEEP_QUESTION.id
    if deep and not self:_hasDeepQuestion() then
        return self:_reject("深挖问题尚未完成，不能进入记忆重建")
    end
    local nextState = deep and RECOLLECTION or QUESTION_POOL
    local view = self:_transition(nextState)
    if self.state == nextState then
        self.pending = nil
        self.feedback = nil
        return self:view()
    end
    return view
end

function CH01CaseRunner:enterViewpoints()
    if self.state ~= RECOLLECTION then return self:_reject("只有记忆重建入口可以进入观看位置") end
    return self:_transition(VIEWPOINT)
end

function CH01CaseRunner:selectViewpoint(index)
    if self.state ~= VIEWPOINT then return self:_reject("只有观看位置页可以选择节点") end
    local item = VIEWPOINTS[index]
    if not item then return self:_reject("未知观看位置") end
    self.pendingViewpoint = clone(item)
    self.lastError = nil
    return self:view()
end

function CH01CaseRunner:completeViewpoint()
    if self.state ~= VIEWPOINT then return self:_reject("只有观看位置页可以扫描") end
    if not self.pendingViewpoint then return self:_reject("先选择一个观看位置") end
    if not contains(self.completedViewpoints, self.pendingViewpoint.id) then
        self.completedViewpoints[#self.completedViewpoints + 1] = self.pendingViewpoint.id
        self.evidence[#self.evidence + 1] = {
            id = self.pendingViewpoint.evidence,
            title = self.pendingViewpoint.label .. "的余述",
            key = self.pendingViewpoint.text,
            theme = "余述重建",
        }
    end
    self.pendingViewpoint = nil
    if self:_hasAllViewpoints() then return self:_transition(RECONSTRUCTION) end
    self.lastError = nil
    return self:view()
end

function CH01CaseRunner:continueReconstruction()
    if self.state ~= RECONSTRUCTION then return self:_reject("三处重建点完成前不能进入定稿") end
    return self:_transition(DRAFT)
end

function CH01CaseRunner:selectFramework(index)
    if self.state ~= DRAFT and self.state ~= REVIEW then return self:_reject("只有定稿页可以选择叙述骨架") end
    if not FRAMEWORKS[index] then return self:_reject("未知叙述骨架") end
    self.framework = FRAMEWORKS[index].id
    self.lastError = nil
    if self.state == REVIEW then return self:_transition(DRAFT) end
    return self:view()
end

function CH01CaseRunner:selectDetail(index)
    if self.state ~= DRAFT and self.state ~= REVIEW then return self:_reject("只有定稿页可以选择删节细节") end
    if not DETAILS[index] then return self:_reject("未知删节细节") end
    self.detail = DETAILS[index].id
    self.lastError = nil
    if self.state == REVIEW then return self:_transition(DRAFT) end
    return self:view()
end

function CH01CaseRunner:selectDraftFrame(index)
    return self:selectFramework(index)
end

function CH01CaseRunner:selectDraftDetail(index)
    return self:selectDetail(index)
end

function CH01CaseRunner:reviewDraft()
    if self.state ~= DRAFT then return self:_reject("只有定稿页可以进入复核") end
    if not knownFramework(self.framework) or not knownDetail(self.detail) then
        return self:_reject("先选择叙述骨架与删节细节")
    end
    return self:_transition(REVIEW)
end

function CH01CaseRunner:confirmDraftReview()
    if self.state ~= REVIEW then return self:_reject("只有复核页可以进入明确确认") end
    return self:_transition(CONFIRM)
end

function CH01CaseRunner:commitDraft()
    if self.state == ESCAPE or self.state == MANIFEST or self.state == AFTERMATH or self.state == COMPLETE then
        return self:view()
    end
    if self.state ~= CONFIRM then return self:_reject("只有确认页可以定稿") end
    if not knownFramework(self.framework) or not knownDetail(self.detail) then
        return self:_reject("定稿确认不完整")
    end
    self.draftCommitted = true
    return self:_transition(ESCAPE)
end

function CH01CaseRunner:outcome()
    assert(self.state == COMPLETE and self:_meets(COMPLETE),
        "CH01 outcome requires completed aftermath")
    local detail = knownDetail(self.detail)
    assert(detail and knownFramework(self.framework) and knownCarried(self.carriedEvidence),
        "CH01 outcome requires player-selected framework, detail and carried evidence")
    return {
        chapter = "CH01",
        core_facts = {
            "FACT_FIRE_CASE_HAS_MULTIPLE_NONINTERCHANGEABLE_ACCOUNTS",
            "FACT_MEMORY_BLACK_MARKET_DOES_NOT_ERASE_INSTITUTIONAL_HARM",
            "FACT_LINXUN_LEFT_A_TRACE_IN_THE_MARKET",
            "FACT_CH02_NIGHT_FERRY_ROUTE_EXISTS",
        },
        irreversible_choices = {
            framework = self.framework,
            erased_detail = self.detail,
            carried_evidence = self.carriedEvidence,
            entry_mode = self.entryMode,
        },
        campaign_writes = {
            ["chapter.ch01.compilation.framework"] = self.framework,
            ["chapter.ch01.compilation.erased_detail"] = self.detail,
            ["chapter.ch01.carried_evidence"] = self.carriedEvidence,
            ["chapter.ch01.entry_mode"] = self.entryMode,
            ["relationship.wen_xu.stance"] = self.framework == "RETURN_OWNER" and "TRUSTING" or "NEUTRAL",
            ["relationship.zhou_yuan.stance"] = self.framework == "PUBLIC_WITNESS" and "TRUSTING" or "NEUTRAL",
            ["memory.debts"] = {{
                debt_id = "CH01_" .. self.detail,
                source_chapter = "CH01",
                source_anchor_id = nil,
                detail_id = self.detail,
                tag = detail.tag,
                intensity = ({ DOOR_SOUND = 0.40, PLEA = 0.55, NAME = 0.65, PROMISE = 0.60, FIRE_SOURCE = 0.75, EMBRACE = 0.35 })[self.detail],
                channels = { "AUDIO", "SUBTITLE" },
                permanent = true,
                accessibility_fallback_key = "CH01_DEBT_" .. self.detail,
            }},
        },
        presentation_tags = { "DEBT_" .. detail.tag },
        event_ids = { "Chapter01.MultiAccountEvidenceConfirmed", "Compilation.Confirmed", "Compilation.DetailErased", "Evidence.CarriedOut" },
        readable_summary_key = "CH01_NO_NUMBERED_GLASS_COMPLETE",
    }
end

function CH01CaseRunner:manifestationText()
    if self.state ~= MANIFEST and self.state ~= AFTERMATH and self.state ~= COMPLETE then return nil end
    local detail = knownDetail(self.detail)
    if not detail then return nil end
    if detail.tag == "CHILD_VOICE" then return "你把她叫妈妈的那一半拿走了。" end
    if detail.tag == "NAMELESS" then return "没有名字的东西，最容易被带走。" end
    if detail.tag == "BROKEN_PROMISE" then return "你删掉了答应。现在谁都不用负责了。" end
    if detail.tag == "WHITE_FIRE" then return "白色的火最好看。照不到手，也照不到推人的人。" end
    if detail.tag == "SILENCE" then return "你保存了一场雨。那雨里的人呢？" end
    if detail.tag == "EMPTY_GESTURE" then return "他们同时抬手，却再也碰不到彼此。" end
    return nil
end

function CH01CaseRunner:carryEvidence(index)
    if self.state ~= ESCAPE then return self:_reject("只有退潮巷可以选择携带证物") end
    if not CARRIED[index] then return self:_reject("未知携带证物") end
    self.carriedEvidence = CARRIED[index].id
    return self:_transition(MANIFEST)
end

function CH01CaseRunner:continueManifest()
    if self.state ~= MANIFEST then return self:_reject("只有显现页可以继续上行") end
    return self:_transition(AFTERMATH)
end

function CH01CaseRunner:finishAftermath()
    if self.state ~= AFTERMATH then return self:_reject("只有余波页可以提交章节结果") end
    self.completedChapter = true
    return self:_transition(COMPLETE)
end

function CH01CaseRunner:result()
    if self.state ~= COMPLETE and self.state ~= AFTERMATH then return nil end
    if not self:_meets(self.state) then return nil end
    local framework = knownFramework(self.framework)
    local detail = knownDetail(self.detail)
    local carried = knownCarried(self.carriedEvidence)
    if not framework or not detail or not carried then return nil end
    return {
        framework = clone(framework),
        detail = clone(detail),
        evidence = clone(self.evidence),
        debt = detail.tag,
        carriedEvidence = carried.id,
        echo = ECHO_BY_CARRY[carried.id],
    }
end

function CH01CaseRunner:view()
    return {
        state = self.state,
        entryMode = self.entryMode,
        entryModes = self:entryModes(),
        marketActions = self:marketActions(),
        marketSeen = clone(self.marketSeen),
        pending = clone(self.pending),
        questions = self:questions(),
        feedback = clone(self.feedback),
        viewpoints = self:viewpointOptions(),
        completedViewpoints = clone(self.completedViewpoints),
        pendingViewpoint = clone(self.pendingViewpoint),
        frameworks = self:frameworks(),
        details = self:details(),
        framework = self.framework,
        detail = self.detail,
        carriedEvidence = self.carriedEvidence,
        carriedEvidenceOptions = self:carriedEvidenceOptions(),
        complete = self.state == COMPLETE and self:_meets(COMPLETE),
        result = self:result(),
        lastError = self.lastError,
        restoreNotice = self.restoreNotice,
        transitionSerial = self.transitionSerial,
    }
end

function CH01CaseRunner:snapshot()
    return clone({
        state = self.state,
        entryMode = self.entryMode,
        marketSeen = self.marketSeen,
        completed = self.completed,
        evidence = self.evidence,
        pending = self.pending,
        feedback = self.feedback,
        completedViewpoints = self.completedViewpoints,
        pendingViewpoint = self.pendingViewpoint,
        framework = self.framework,
        detail = self.detail,
        carriedEvidence = self.carriedEvidence,
        draftCommitted = self.draftCommitted,
        completedChapter = self.completedChapter,
        transitionSerial = self.transitionSerial,
    })
end

function CH01CaseRunner:restore(snapshot)
    assert(type(snapshot) == "table" and type(snapshot.state) == "string"
        and type(snapshot.completed) == "table" and type(snapshot.evidence) == "table", "Invalid CH01 snapshot")
    self:reset()
    self.entryMode = snapshot.entryMode
    self.marketSeen = type(snapshot.marketSeen) == "table" and clone(snapshot.marketSeen) or {}
    self.completed = {}
    for _, id in ipairs(snapshot.completed) do
        if type(id) == "string" and findQuestion(id) and not contains(self.completed, id) then
            self.completed[#self.completed + 1] = id
        end
    end
    self.evidence = clone(snapshot.evidence)
    self.pending = type(snapshot.pending) == "table" and clone(snapshot.pending) or nil
    self.feedback = type(snapshot.feedback) == "table" and clone(snapshot.feedback) or nil
    local viewpointSource = snapshot.completedViewpoints
    if type(viewpointSource) ~= "table" then
        viewpointSource = {}
        for _, id in ipairs(snapshot.viewpoints or {}) do
            if type(id) == "string" then viewpointSource[#viewpointSource + 1] = id end
        end
    end
    self.completedViewpoints = sanitizeIdList(viewpointSource, VIEWPOINTS)
    self.pendingViewpoint = type(snapshot.pendingViewpoint) == "table" and snapshot.pendingViewpoint.id
        and findById(VIEWPOINTS, snapshot.pendingViewpoint.id) and clone(snapshot.pendingViewpoint) or nil
    self.framework = knownFramework(normalizeFrameworkId(snapshot.framework)) and normalizeFrameworkId(snapshot.framework) or nil
    self.detail = knownDetail(normalizeDetailId(snapshot.detail)) and normalizeDetailId(snapshot.detail) or nil
    self.carriedEvidence = knownCarried(snapshot.carriedEvidence) and snapshot.carriedEvidence or nil
    local recoveredCarried = knownCarried(snapshot.carriedEvidence) and snapshot.carriedEvidence or nil
    self.draftCommitted = snapshot.draftCommitted == true
        or snapshot.state == ESCAPE
        or snapshot.state == MANIFEST
        or snapshot.state == AFTERMATH
        or snapshot.state == COMPLETE
        or (snapshot.state == "ECHO" and recoveredCarried ~= nil)
    self.completedChapter = snapshot.completedChapter == true
    self.transitionSerial = tonumber(snapshot.transitionSerial) or 0
    self:_clearUnearnedDraft()
    local requested = snapshot.state
    local recovered = self:_rewindToValid(requested)
    self.state = recovered
    if requested ~= recovered then
        self.restoreNotice = "此档案缺少本次定稿，需重新核对"
        self.lastError = self.restoreNotice
    else
        self.restoreNotice = nil
        self.lastError = nil
    end
    if not self:_pendingReady() then
        if self.state == STATEMENT_PREVIEW or self.state == STATEMENT_PLAYBACK or self.state == EVIDENCE_FEEDBACK then
            self.state = self:_rewindToValid(QUESTION_POOL)
            self.pending = nil
            self.feedback = nil
            self.restoreNotice = "此档案缺少本次定稿，需重新核对"
            self.lastError = self.restoreNotice
        end
    end
end

function CH01CaseRunner.New() return CH01CaseRunner.new() end
return CH01CaseRunner
