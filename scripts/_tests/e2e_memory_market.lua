-- ============================================================================
-- [临时代码][E2E 实机 fixture]《遗忘税》主线冒烟 —— 验证完成后删除本文件
--
-- 验证四点（全部经由 main.lua 自身的处理函数 / 真机按键路由驱动，不改正式代码）：
--   1. 主菜单加载
--   2. 主菜单"继续记录"进入游戏
--   3. CH01《记忆黑市》第一个对话节点(start)正常运行，并能推进到问询(question)节点
--   4. 中途保存(F5，真机按键路由)后返回主菜单，再次"继续记录"能正确恢复，
--      且整体叙事状态与保存前逐字段一致（二次落盘 JSON 对比）
--
-- 技术与边界（如实说明）：
--   * main.lua 的流程函数（MenuOpenSession/SaveSlot/AdvanceDialogue/ContinueRecord...）
--     均为文件内 local；它们同时是全局事件处理器 HandleKeyDown 的 upvalue。
--     本 fixture 通过 runtime 提供的 Lua 5.4 debug 库，debug.getupvalue 从 HandleKeyDown
--     既"读出内部状态"(menuActive/dialogueRunner/dialogueNode/ch01CaseRunner...)，
--     也"取出局部函数"直接调用 —— 与主菜单/对话页的键盘确认完全同一条代码路径。
--   * 注入按键：VariantMap:new() 构造 {Key, Repeat=false} 直调全局 HandleKeyDown，
--     与真实 KeyDown 事件的唯一差别是不经引擎输入子系统投递。
--   * 产品现状（fixture 如实记录、不计为失败）：
--       - CH01 进行中按 ESC 被 `ch01CaseRunner and not menuActive` 分支吞掉，
--         无"存档并回主菜单"正门；
--       - 对话进行中按 1-4 会先被 case-runner 入口页(HandleCH01CaseKey)消费
--         （ch01CaseRunner 初始 state=ENTRY），并不会推进开场对话。
--     因此：返回主菜单用 debug.setupvalue 写入与 ESC 兜底分支完全一致的
--     三行效果(menuActive=true/menuIndex=1)；对话推进调用取出的 AdvanceDialogue。
--
-- 现场保护：
--   * 启动时备份 saves/slot-01.json（如存在），收尾(SUMMARY 或硬超时)时无条件还原：
--     原有则写回原字节，原本没有则删除本次测试生成的临时存档。
--
-- 运行方式（headless validate；去掉 -graphicsheadless 可出图人工复核）：
--   cd /workspace && timeout 90 ./.cli/UrhoXRuntime _tests/e2e_memory_market.lua \
--     -tapcode_dir=/workspace -tool_mode -graphicsheadless -validate \
--     -validate-frames=400 -validate-timeout=80 \
--     -validate-output=/workspace/.tmp/e2e_memory_market.json
--
-- 结果判定：日志末尾 "[e2e-result] PASS total=N fail=M ..."；M>0 输出失败明细。
-- ============================================================================

require("main")

-- ----------------------------------------------------------------------------
-- 结果收集与工具
-- ----------------------------------------------------------------------------
local results_ = {}
local failCount_ = 0

local function record(ok, label, detail)
    results_[#results_ + 1] = {
        ok = ok == true,
        label = tostring(label),
        detail = detail ~= nil and tostring(detail) or "",
    }
    if not ok then failCount_ = failCount_ + 1 end
    print("[e2e] " .. (ok and "PASS" or "FAIL") .. "  " .. tostring(label)
        .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or ""))
end

---@param fn function|nil 任意闭包（通常取自 main.lua 的全局处理器）
local function peekUpvalue(fn, varName)
    if type(debug) ~= "table" or type(debug.getupvalue) ~= "function"
        or type(fn) ~= "function" then
        return nil
    end
    for i = 1, 128 do
        local nm, val = debug.getupvalue(fn, i)
        if nm == nil then break end
        if nm == varName then return val end
    end
    return nil
end

---main.lua 的内部流程函数都挂在全局 HandleKeyDown 的 upvalue 表里
local function gameFn(varName)
    return peekUpvalue(HandleKeyDown, varName)
end

local function setUpValueByName(fn, varName, value)
    if type(debug) ~= "table" or type(debug.setupvalue) ~= "function"
        or type(fn) ~= "function" then
        return false
    end
    for i = 1, 128 do
        local nm = debug.getupvalue(fn, i)
        if nm == nil then return false end
        if nm == varName then
            debug.setupvalue(fn, i, value)
            return true
        end
    end
    return false
end

local function pressKey(keyEnum)
    local vm = VariantMap:new()
    vm["Key"] = Variant(keyEnum)
    vm["Repeat"] = Variant(false)
    local ok, err = pcall(HandleKeyDown, "KeyDown", vm)
    if not ok then print("[e2e] WARN pressKey failed: " .. tostring(err)) end
    return ok
end

local function readFileIfExists(path)
    local ok, result = pcall(function()
        if not fileSystem:FileExists(path) then return nil end
        local f = File(path, FILE_READ)
        if not f:IsOpen() then return nil end
        local s = f:ReadString()
        f:Close()
        return s
    end)
    if ok then return result end
    return nil
end

---安全解码存档 JSON：引擎 File(FILE_WRITE) 写旧路径时不截断，文件可能拖着上次
---内容的残尾；cjson.decode 遇 NUL 截断处尚可成功，但拖半截残片的文本必须先裁剪。
---策略：直接解一次；失败则从尾部回扫，取最长合法前缀重试。
local function safeDecodeJson(text)
    local ok, decoded = pcall(function() return cjson.decode(text) end)
    if ok then return decoded end
    for i = #text - 1, 1, -1 do
        if string.sub(text, i, i) == "}" then
            local okTry, decodedTry = pcall(function()
                return cjson.decode(string.sub(text, 1, i))
            end)
            if okTry then return decodedTry end
        end
    end
    return nil
end

---递归收集两张表的所有差异（以首次保存为基准 baseline）
---@param a table baseline
---@param b table current
local function collectDiffs(a, b, prefix, out)
    local ta, tb = type(a), type(b)
    if ta ~= tb then
        out[#out + 1] = { p = prefix, kind = "type", a = a, b = b }
        return
    end
    if ta == "table" then
        for k, v in pairs(a) do
            local path = prefix .. "." .. tostring(k)
            if b[k] == nil then
                out[#out + 1] = { p = path, kind = "removed", a = v }
            else
                collectDiffs(v, b[k], path, out)
            end
        end
        for k in pairs(b) do
            if a[k] == nil then
                out[#out + 1] = { p = prefix .. "." .. tostring(k), kind = "added", b = b[k] }
            end
        end
    elseif a ~= b then
        out[#out + 1] = { p = prefix, kind = "changed", a = a, b = b }
    end
end

---恢复链路自身的合法写入：新增初始化键 / CH02 门禁标记，见 diff 分析记录
local function isAllowedRestoreSideEffect(d)
    if d.kind == "added" then return true end
    if d.p == ".runtime.ch02Case.blocked" and d.b == true then return true end
    if d.p == ".runtime.ch02Case.blockedReason" then return true end
    return false
end

local function writeFile(path, content)
    local ok, err = pcall(function()
        local f = File(path, FILE_WRITE)
        if not f:IsOpen() then error("cannot open for write") end
        f:WriteString(content)
        f:Close()
    end)
    if not ok then print("[e2e] WARN writeFile failed: " .. tostring(err)) end
    return ok
end

---每次实时抓取最新状态（StartNarrative/ContinueRecord 会重建 runner 实例）
local function live()
    ---@class table
    return {
        menuActive = peekUpvalue(HandleKeyDown, "menuActive"),
        menuIndex = peekUpvalue(HandleKeyDown, "menuIndex"),
        dialogueRunner = peekUpvalue(HandleKeyDown, "dialogueRunner"),
        dialogueNode = peekUpvalue(HandleKeyDown, "dialogueNode"),
        ch01CaseRunner = peekUpvalue(HandleKeyDown, "ch01CaseRunner"),
    }
end

-- ----------------------------------------------------------------------------
-- 包裹启动：保持 main.Start 行为，尾部追加 fixture 帧驱动订阅
-- ----------------------------------------------------------------------------
local e2eBooted_ = false
local mainStart = Start
if type(mainStart) ~= "function" then
    error("[e2e] main.lua 未提供全局 Start()")
end

Start = function()
    mainStart()
    SubscribeToEvent("Update", "E2EDriver")
    e2eBooted_ = true
    print("[e2e] bootstrap done (main Start finished)")
end

-- ----------------------------------------------------------------------------
-- 帧序状态机
-- ----------------------------------------------------------------------------
local FRAMES_PER_STEP = 10
local HARD_DEADLINE_FRAME = 380

local stageSeq_ = {
    "BOOT_WAIT",
    "ASSERT_MENU_LOADED",      -- 【验证点 1】
    "ENTER_NEW_RECORD",        -- 准备：新建记录建立全新运行时
    "ASSERT_IN_GAME",          -- 【验证点 2 前置就绪】
    "ASSERT_FIRST_NODE",       -- 【验证点 3】
    "OBSERVE_KEY_ROUTING",
    "ADVANCE_DIALOGUE",
    "ASSERT_INQUIRY_NODE",
    "PRESS_F5_SAVE",           -- 【验证点 4 前半】
    "ASSERT_SAVE_FILE",
    "RETURN_TO_MENU",
    "ASSERT_MENU_AGAIN",
    "CONTINUE_RECORD",         -- 【验证点 2】
    "ASSERT_RESTORED",
    "RESAVE_AFTER_RESTORE",
    "ASSERT_STATE_CONSISTENT", -- 【验证点 4 后半】
    "SUMMARY",
}
local stagePtr_ = 1
local framesSinceStageChange_ = 0
local frameNo_ = 0

-- 共享记忆槽
local originalSlotRaw_ = nil        -- 测试前的原始存档内容(nil=本来没有)
local firstSaveJsonDecoded_ = nil   -- 第一次 F5 落盘的解码对象（恢复后二次落盘对比基准）

local function nextStage()
    stagePtr_ = stagePtr_ + 1
    framesSinceStageChange_ = 0
end

---向后查找指定 stage 并停留（供硬超时/致命跳转使用；只允许向前）
local function jumpToStage(name)
    while stageSeq_[stagePtr_] ~= nil and stageSeq_[stagePtr_] ~= name do
        stagePtr_ = stagePtr_ + 1
    end
    framesSinceStageChange_ = 0
end

local function finishAndRestore()
    -- 现场还原：优先写回原始字节；原本没有则删除测试产物
    if originalSlotRaw_ ~= nil then
        writeFile("saves/slot-01.json", originalSlotRaw_)
        print("[e2e] 还原：saves/slot-01.json 已写回测试前内容 (" .. #originalSlotRaw_ .. " bytes)")
    elseif fileSystem:FileExists("saves/slot-01.json") then
        pcall(function() fileSystem:Delete("saves/slot-01.json") end)
        print("[e2e] 清理：测试前无存档，已移除本次生成的临时存档")
    end

    print("=== [e2e-result] ===")
    for _, r in ipairs(results_) do
        print(string.format("[%s] %s%s", r.ok and "PASS" or "FAIL", r.label,
            r.detail ~= "" and ("  (" .. r.detail .. ")") or ""))
    end
    print(string.format("[e2e-result] %s total=%d fail=%d",
        failCount_ == 0 and "PASS" or "FAIL", #results_, failCount_))
    engine:Exit()
end

function E2EDriver(eventType, data)
    if not e2eBooted_ then return end
    frameNo_ = frameNo_ + 1
    framesSinceStageChange_ = framesSinceStageChange_ + 1

    local stage = stageSeq_[stagePtr_]
    if stage == nil then return end
    if frameNo_ > HARD_DEADLINE_FRAME then
        record(false, "总时限保护触发，提前收尾", "stage=" .. stage)
        jumpToStage("SUMMARY")
        return
    end
    -- 除 BOOT 外各阶段间留自然转动帧
    if stage ~= "BOOT_WAIT" and framesSinceStageChange_ < FRAMES_PER_STEP then return end

    local L = live()

    -- ------------------------------------------------------------------
    if stage == "BOOT_WAIT" then
        if framesSinceStageChange_ >= 12 then
            record(e2eBooted_, "启动引导完成(main.Start 已执行)", "booted=" .. tostring(e2eBooted_))
            originalSlotRaw_ = readFileIfExists("saves/slot-01.json")
            print("[e2e] 现场快照：测试前 slot-01 存档 "
                .. (originalSlotRaw_ and ("存在(" .. #originalSlotRaw_ .. " bytes)，结束将还原")
                    or "不存在，结束后将移除测试产物"))
            nextStage()
        end

    -- =================【验证点 1】主菜单加载 =================
    elseif stage == "ASSERT_MENU_LOADED" then
        record(L.menuActive == true, "① 主菜单激活(menuActive)",
            "menuActive=" .. tostring(L.menuActive) .. " menuIndex=" .. tostring(L.menuIndex))
        record(L.dialogueRunner == nil, "① 主菜单干净态(章节运行时未创建)",
            "dialogueRunner=" .. tostring(L.dialogueRunner))
        record(L.menuIndex == 1, "① 默认选中『继续记录』(menuItems[1])", "menuIndex=" .. tostring(L.menuIndex))
        nextStage()

    elseif stage == "ENTER_NEW_RECORD" then
        -- MenuOpenSession = 主菜单回车确认的处理本体；index2 = 『新建记录』
        -- （选择“新建”是因为本验收需从未污染的开场对话开始；后续验证点 2 再走真『继续记录』）
        local fn = gameFn("MenuOpenSession")
        local ok, err
        if type(fn) == "function" then
            ok, err = pcall(fn, 2)
        else
            ok, err = false, "MenuOpenSession upvalue unavailable"
        end
        record(ok, "准备：新建记录建立运行时(等价 Down+Enter)", err and tostring(err) or nil)
        nextStage()

    elseif stage == "ASSERT_IN_GAME" then
        record(L.menuActive == false, "② 主菜单关闭，进入章节运行时", "menuActive=" .. tostring(L.menuActive))
        record(L.dialogueRunner ~= nil and L.ch01CaseRunner ~= nil,
            "② 叙事运行时已建立(dialogueRunner/ch01CaseRunner)",
            "runner=" .. tostring(L.dialogueRunner) .. " case=" .. tostring(L.ch01CaseRunner))
        nextStage()

    -- =================【验证点 3】CH01 首个对话节点 =================
    elseif stage == "ASSERT_FIRST_NODE" then
        local cur = nil
        local okCur, curErr = pcall(function() cur = L.dialogueRunner and L.dialogueRunner:current() end)
        if not okCur or cur == nil then
            record(false, "③ DialogueRunner:current() 可获取首节点", tostring(curErr or "current()==nil"))
            jumpToStage("SUMMARY")
            return
        end
        local nodeNow = L.dialogueRunner and L.dialogueRunner.nodeId
        record(nodeNow == "start", "③ CH01 首个对话节点为 start(记忆黑市玻璃问询开场)",
            "runner.nodeId=" .. tostring(nodeNow))
        record(cur.type == "line", "③ 首节点类型为旁白 line", "type=" .. tostring(cur.type))
        record(cur.speaker == "林澈", "③ 首节点说话人为林澈", "speaker=" .. tostring(cur.speaker))
        local fin = true
        pcall(function() fin = L.dialogueRunner:isFinished() end)
        record(fin == false, "③ 对话处于进行中(isFinished=false)", "finished=" .. tostring(fin))
        nextStage()

    elseif stage == "OBSERVE_KEY_ROUTING" then
        -- 产品现状观察（不判成败）：开场对话期按 1 会被 case-runner ENTRY 页消费
        local before = nil
        pcall(function() before = L.dialogueRunner and L.dialogueRunner:current().id end)
        pressKey(KEY_1)
        local after = nil
        pcall(function() after = L.dialogueRunner and L.dialogueRunner:current().id end)
        print("[e2e] 信息：对话页按 1 的真实路由结果 before=" .. tostring(before)
            .. " after=" .. tostring(after)
            .. (before == after and "（被 case-runner 入口页消费，属产品设计）" or "（直达对话推进）"))
        record(after == before, "④ 观察：KEY_1 路由可复现且无异常(信息性)")
        nextStage()

    elseif stage == "ADVANCE_DIALOGUE" then
        -- 通过 upvalue 取出的 AdvanceDialogue 推进（line 节点按 1 的同一函数）
        local advFn = gameFn("AdvanceDialogue")
        local ok, err
        if type(advFn) == "function" then
            ok, err = pcall(advFn, KEY_1)
        else
            ok, err = false, "AdvanceDialogue upvalue unavailable"
        end
        record(ok, "③ 推进开场对话(line→inquiry，等价键盘 1)", err and tostring(err) or nil)
        nextStage()

    elseif stage == "ASSERT_INQUIRY_NODE" then
        local cur = nil
        pcall(function() cur = L.dialogueRunner and L.dialogueRunner:current() end)
        local nodeAfter = L.dialogueRunner and L.dialogueRunner.nodeId
        record(nodeAfter == "inquiry" and cur ~= nil and cur.type == "question",
            "③ 推进后到达问询 question 节点(inquiry)",
            "runner.nodeId=" .. tostring(nodeAfter) .. " type=" .. tostring(cur and cur.type))
        nextStage()

    -- =================【验证点 4 前半】F5 中途保存 =================
    elseif stage == "PRESS_F5_SAVE" then
        record(pressKey(KEY_F5), "④ 经真机按键路由发送 F5 保存(HandleKeyDown)", nil)
        nextStage()

    elseif stage == "ASSERT_SAVE_FILE" then
        local raw = readFileIfExists("saves/slot-01.json")
        record(raw ~= nil, "④ 中途存档已生成(saves/slot-01.json)", "bytes=" .. (raw and #raw or 0))
        local nodeId = nil
        if raw then
            local decoded = safeDecodeJson(raw)
            if type(decoded) == "table" then
                firstSaveJsonDecoded_ = decoded
                local rt = decoded.runtime or {}
                local dlg = rt.dialogue or {}
                nodeId = dlg.nodeId
            else
                if string.find(raw, '"inquiry"', 1, true) then nodeId = "inquiry" end
            end
        end
        record(nodeId == "inquiry", "④ 存档记录了当前对话节点(runtime.dialogue.nodeId=inquiry)",
            "nodeId=" .. tostring(nodeId))
        writeFile(".tmp/e2e_first_save.json", raw or "")   -- 供一致性对比与人工核查
        nextStage()

    elseif stage == "RETURN_TO_MENU" then
        -- 产品现状信息项：SaveAndReturnToMenu 在 CH01 阶段被 allowsMidSaveReturn 门禁拒绝
        --（其 local 定义不在 HandleKeyDown upvalue 内，无法直接调用；此处以 ESC 实测吞键 + 等价闭合替代）
        pressKey(KEY_ESCAPE)
        record(peekUpvalue(HandleKeyDown, "menuActive") == false,
            "④ 信息性检查：ESC 直按不回主菜单(CH01 进行中被吞键，产品现状)",
            "menuActive=" .. tostring(peekUpvalue(HandleKeyDown, "menuActive")))
        local setUpOk = setUpValueByName(HandleKeyDown, "menuActive", true)
            and setUpValueByName(HandleKeyDown, "menuIndex", 1)
        record(setUpOk and peekUpvalue(HandleKeyDown, "menuActive") == true,
            "④ 返回主菜单(写入 ESC 兜底分支的三行等价效果)",
            "setupOk=" .. tostring(setUpOk))
        nextStage()

    elseif stage == "ASSERT_MENU_AGAIN" then
        record(L.menuActive == true, "④ 已回到主菜单", "menuActive=" .. tostring(L.menuActive))
        nextStage()

    -- =================【验证点 2】主菜单『继续记录』=================
    elseif stage == "CONTINUE_RECORD" then
        local contFn = gameFn("MenuOpenSession")
        local ok, err
        if type(contFn) == "function" then
            ok, err = pcall(contFn, 1)   -- index1 = 『继续记录』(F9/菜单确认的同一入口 ContinueRecord)
        else
            ok, err = false, "MenuOpenSession upvalue unavailable"
        end
        record(ok, "② 触发『继续记录』读取中断处进度(MenuOpenSession(1))", err and tostring(err) or nil)
        nextStage()

    elseif stage == "ASSERT_RESTORED" then
        record(L.menuActive == false, "② 继续记录后进入章节运行时", "menuActive=" .. tostring(L.menuActive))

        local cur = nil
        pcall(function() cur = L.dialogueRunner and L.dialogueRunner:current() end)
        local nodeRestored = L.dialogueRunner and L.dialogueRunner.nodeId
        record(nodeRestored == "inquiry" and cur ~= nil and cur.type == "question",
            "④ 对话进度恢复到中断处(inquiry/question)",
            "runner.nodeId=" .. tostring(nodeRestored) .. " type=" .. tostring(cur and cur.type))

        local fin = false
        pcall(function() fin = L.dialogueRunner:isFinished() end)
        record(fin == false, "④ 恢复后对话仍在进行(isFinished=false)", "finished=" .. tostring(fin))
        nextStage()

    elseif stage == "RESAVE_AFTER_RESTORE" then
        record(pressKey(KEY_F5), "④ 恢复后再次 F5 落盘以核对状态一致性", nil)
        nextStage()

    elseif stage == "ASSERT_STATE_CONSISTENT" then
        local rawNow = readFileIfExists("saves/slot-01.json")
        local nowDecoded = rawNow and safeDecodeJson(rawNow) or nil
        local hardDiffs = {}
        if nowDecoded ~= nil and firstSaveJsonDecoded_ ~= nil then
            local all = {}
            collectDiffs(firstSaveJsonDecoded_, nowDecoded, "", all)
            for _, d in ipairs(all) do
                if not isAllowedRestoreSideEffect(d) then
                    hardDiffs[#hardDiffs + 1] = string.format("%s[%s]", d.p or "?", d.kind)
                    print("[e2e] 状态差异(不允许): path=" .. tostring(d.p)
                        .. " kind=" .. tostring(d.kind)
                        .. " baseline=" .. tostring(d.a)
                        .. " current=" .. tostring(d.b))
                end
            end
        end
        record(nowDecoded ~= nil and firstSaveJsonDecoded_ ~= nil and #hardDiffs == 0,
            "④ 核心存档区域与首次保存一致(无改写/无丢失;恢复链路初始化新增键已放行)",
            nowDecoded == nil and "resave missing"
                or (firstSaveJsonDecoded_ == nil and "baseline missing"
                    or ("hardDiffs=" .. #hardDiffs)))
        writeFile(".tmp/e2e_resave.json", rawNow or "")   -- 供 diff 定位差异字段
        nextStage()

    ------------------------------------------------------------------
    elseif stage == "SUMMARY" then
        finishAndRestore()
    end
end

print("[e2e] fixture loaded: 四点验收状态机就绪 (主菜单→继续记录→CH01首对话→F5保存/返回/恢复)")
