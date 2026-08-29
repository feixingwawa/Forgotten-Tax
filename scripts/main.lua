require "LuaScripts/Utilities/Sample"
local ContractLoader = require("core.contracts")
local StateStore = require("core.state_store")
local EventBus = require("core.event_bus")
local ConditionEvaluator = require("core.condition_evaluator")
local DialogueRunner = require("core.dialogue")
local CH01CaseRunner = require("core.ch01_case_runner")
local CH02CaseRunner = require("core.ch02_runner")
local CH02Touch = require("core.ch02_touch")
local InvestigationRunner = require("core.investigation")
local RecollectionRunner = require("core.recollection")
local CompilationRunner = require("core.compilation")
local PresentationResolver = require("core.presentation")
local SaveManager = require("core.save_manager")
local OutcomeCommitter = require("core.outcome_committer")
local EvidenceStore = require("systems.investigation.evidence_store")
local dialogueContent = require("content.ch01_dialogue")
local investigationContent = require("content.ch01_investigation")
local recollectionContent = require("content.ch01_recollection")
local compilationContent = require("content.ch01_compilation")
local Cohabitation = require("systems.cohabitation")
local CH03RunnerModule = require("systems.ch03_runner")
local CH03InputReader = require("systems.ch03_input_reader")
local ch03Content = require("content.ch03_dialogue")
local ParallaxBG = require("systems.presentation.parallax_bg")
local Panorama = require("systems.presentation.transition_panorama")
local VideoTransition = require("systems.presentation.video_transition")
local Explorer3D = require("systems.explorer3d")
local Recollection3D = require("systems.presentation.recollection3d")
local chapterTransitionsData = require("content.chapter_transitions")
local hubDialogues = require("content.hub_dialogues")

-- 章末过场视频路径（V4 剪影画版，10s，16:9）
local CHAPTER_VIDEO_PATH = "video/cgt-20260827121227-gbjv9_20260827041500.mp4"
local CHAPTER_VIDEO_DURATION_SEC = 10

---@type NVGContextWrapper
local vg = nil
local fontId = -1
local imageHandles = {}
local backgroundAssets = {
    menu = "image/ft_menu_bg_20260820152552.png",
    dialogue = "image/ft_dialogue_bg_20260820152539.png",
    evidence = "image/ft_evidence_bg_20260820152638.png",
    recollection = "image/ft_recollection_bg_20260820152627.png",
    compilation = "image/ft_compilation_bg_20260820152632.png",
}
local graphicsMode = "mid"
local function ParallaxActive()
    return graphicsMode ~= "off"
end

local view = {
    w = 0,
    h = 0,
    dpr = 1,
    physicalW = 0,
    physicalH = 0,
    aspect = 1,
    portrait = false,
    compact = false,
    fontScale = 1,
}
local time = 0
local narrativeStore = nil
local narrativeBus = nil
local narrativeEvaluator = nil
local dialogueRunner = nil
local ch01CaseRunner = nil
local ch02CaseRunner = nil
local dialogueNode = nil
local dialogueError = nil
local investigationRunner = nil
local evidenceStore = nil
local recollectionRunner = nil
local recollectionOpen = false
local recollectionNotice = nil
local compilationRunner = nil
local presentationResolver = nil
local saveManager = nil
local saveNotice = nil
local ch03Runner = nil
local ch03Engine = nil
local ch03Active = false
local ch03Petitioner = "CENYAO"
local ch03Plan = nil
local ch03Limits = {}
local EngineStorage
local compilationOpen = false
local compilationNotice = nil
local investigationHotspotIndex = 1
local evidenceBoardOpen = false
local evidenceNotice = nil
local menuActive = true
local menuIndex = 1
local menuNotice = nil
local panoramaOpen = false
local videoTransitionOpen = false   -- FR-12 add-on：章末过场视频优先，失败回落至 panoramaOpen
-- FR-15 视差 fallback 输入状态跟踪（桌面键盘 + 手机触摸双指模拟设备倾斜/陀螺仪）
local keyTilt = { l = false, r = false, u = false, d = false }
local touchPointers = {} -- touchID -> {x,y}
-- 前向声明：定义在文件后方，供更早定义的输入/渲染闭包引用（否则为 undefined-global，运行时是 nil）
local ExitHubDialogueBackToExplorer ---@type fun()
local DrawRecollectionSkeleton ---@type fun()
-- T2 FR-18 枢纽 NPC 对话：对话图替换栈 + 角色位置保留（离开对话回到 NPC 旁）
local hubDialogueActive = false
local hubDialoguePrevRunner = nil       -- 旧 dialogueRunner 引用
local hubDialoguePrevSnapshot = nil    -- 旧 runner snapshot
local hubDialoguePrevGraphContent = nil -- 旧 runner graph（ch01Content/ch03Content 引用，restore 时不实际使用但便于排错）
local hubDialogueReturnToHub = false   -- 对话 isFinished 后是否自动回到枢纽（而不是 CH01 对话继续）
local hubDialogueNPCId = nil           -- 这次对话来自哪个 NPC id，返回 HUD 时高亮用
-- T3 FR-14 脚本运镜表现层状态：纯表现，零写叙事（零状态；advance 一条路）
local cinePlaying_ = nil                 -- {nodeId, start, dur, seq, capBy, skip}；nil 表示未播放
local cineAccum_ = 0                     -- 当前章节累计已占用时长（s），用于单章 ≤90s PRD 预警（不卡）
local menuItems = { "继续记录", "新建记录", "卷宗回望", "设置", "退出" }
local ch02FocusIndex = 1
local ch02FocusNode = nil
local ch01ListIndex = 1
local ch01FocusState = nil
local pointerX = 0
local pointerY = 0
local MenuOpenSession
local InteractHotspot
local ObserveRecollection
local SelectCompilationFramework
local LockCompilationDetail
local ArchiveCompilation
local CommitCH01
local SaveSlot
local LoadSlot
local SaveAndReturnToMenu
local ContinueRecord
local AdvanceDialogue
local HandleCH01CasePointerClick
local HandleCH01CaseKey
local DrawCH01Case
local HandleCH02CasePointerClick
local HandleCH02CaseKey
local DrawCH02Case
local TryEnterCH02
local TryEnterCH03
local ResumeCH03IfActive
local ApplyCH03Cohab
local CompleteCH03
local CH02Layout
local HitCH02Action
local ApplyCH02Action
local Color

local C = {
    bg = {30, 44, 52, 255},
    tide = {73, 115, 145, 255},
    paper = {235, 226, 208, 255},
    soft = {158, 170, 178, 255},
    white = {245, 242, 235, 255},
    accent = {188, 76, 59, 255},
    copper = {196, 157, 104, 255},
}

local function DrawImageBackground(assetKey, tint)
    -- FR-15：仅调查场景（dialogue = CH01/CH02 调查面板背景）走 S1 三层视差。
    -- 证据板 evidence / 编纂 compilation / 主菜单 menu 都是 PRD §02 分级表冻结的 S0，
    -- 明确排除；余述 recollection 未来由 FR-13 的 S2 场景接管，不走这里的视差。
    if ParallaxActive() and assetKey == "dialogue" and ParallaxBG.Draw(vg, view, time) then return end
    if imageHandles[assetKey] == nil then return end
    local image = imageHandles[assetKey]
    if image <= 0 then return end
    local sourceAspect = 16 / 9
    local drawW, drawH = view.w, view.h
    local offsetX, offsetY = 0, 0
    if view.aspect > sourceAspect then
        drawH = view.w / sourceAspect
        offsetY = (view.h - drawH) * 0.5
    else
        drawW = view.h * sourceAspect
        offsetX = (view.w - drawW) * 0.5
    end
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillPaint(vg, nvgImagePatternTinted(vg, offsetX, offsetY, drawW, drawH, 0, image, tint or nvgRGBA(255, 255, 255, 255)))
    nvgFill(vg)
end

local function PointInRect(px, py, rx, ry, rw, rh)
    return px >= rx and px <= rx + rw and py >= ry and py <= ry + rh
end

local function MenuHitTest(x, y)
    local left = math.max(46, view.w * 0.075)
    local titleY = math.max(92, view.h * 0.22)
    local menuY = titleY + 142
    if view.portrait then
        left = math.max(28, view.w * 0.08)
        titleY = math.max(72, view.h * 0.12)
        menuY = titleY + 118
    end
    for index = 1, #menuItems do
        local itemY = menuY + (index - 1) * 42
        if PointInRect(x, y, left + 8, itemY - 22, 260, 44) then return index end
    end
    return nil
end

local function HandlePointerClick(x, y)
    pointerX, pointerY = x, y
    ParallaxBG.UpdatePointer(view, x, y)
    -- FR-12 video transition：全屏任意点击跳过
    if videoTransitionOpen and VideoTransition.IsOpen() then
        VideoTransition.Skip()
        videoTransitionOpen = false
        return
    end
    if panoramaOpen and Panorama.IsOpen() then
        local hit = Panorama.HitTest(Panorama.ProjectNodes(view.dpr), x, y, 34)
        Panorama.SelectChapter(hit)
        return
    end
    if menuActive then
        local index = MenuHitTest(x, y)
        if index then
            menuIndex = index
            MenuOpenSession(index)
        end
        return
    end
    -- T2 FR-18 枢纽 NPC 对话优先：激活时直接走对话面板点击
    if hubDialogueActive and dialogueNode then
        local panelY = view.h - 196
        local panelW = view.w - 56
        if dialogueNode.type == "line" and PointInRect(x, y, 28, panelY, panelW, 168) then
            AdvanceDialogue(KEY_1)
            if dialogueRunner and dialogueRunner:isFinished() then ExitHubDialogueBackToExplorer() end
            return
        elseif dialogueNode.type == "question" then
            local choices = dialogueRunner:questionChoices()
            for index = 1, #choices do
                local bx = 28 + 18 + (index - 1) * ((panelW - 54) / 4)
                if PointInRect(x, y, bx, panelY + 106, (panelW - 66) / 4, 52) then
                    if choices[index].available then
                        AdvanceDialogue(KEY_1 + index - 1)
                    else
                        dialogueError = "该问题需要先取得对应线索"
                    end
                    if dialogueRunner and dialogueRunner:isFinished() then ExitHubDialogueBackToExplorer() end
                    return
                end
            end
            return
        elseif dialogueNode.type == "choice" and PointInRect(x, y, 46, panelY + 106, panelW - 36, 40) then
            AdvanceDialogue(KEY_1)
            if dialogueRunner and dialogueRunner:isFinished() then ExitHubDialogueBackToExplorer() end
            return
        end
        return
    end
    -- T2 枢纽探索模式：点击交给 Explorer3D（NPC 名牌/交互提示）
    if Explorer3D.IsActiveNow() then
        if Explorer3D.HandleClick(x, y, view) then return end
        return
    end
    if ch02CaseRunner and ch02CaseRunner:view().started then
        if HandleCH02CasePointerClick(x, y) then return end
    end
    if ch01CaseRunner then
        if HandleCH01CasePointerClick(x, y) then return end
    end
    if evidenceBoardOpen then
        local top, margin, gap = 58, 28, 12
        local boardW = view.w - margin * 2
        local colW = (boardW - gap * 2) / 3
        local cardY = top + 56
        for index, hotspot in ipairs(investigationContent.hotspots) do
            local column = index == 1 and 1 or (index == 2 and 2 or 3)
            local cardX = margin + (column - 1) * (colW + gap) + 10
            if PointInRect(x, y, cardX, cardY, colW - 20, 112) then
                investigationHotspotIndex = index
                InteractHotspot()
                return
            end
        end
        if PointInRect(x, y, view.w - 190, view.h - 70, 160, 42) then evidenceBoardOpen = false end
        return
    end
    if recollectionOpen then
        for index = 1, 3 do
            local cy = 150 + (index - 1) * 150
            if PointInRect(x, y, 40, cy - 35, 180, 70) then
                recollectionRunner:switchViewpoint(({ "P1", "P2", "P3" })[index])
                recollectionNotice = nil
                return
            end
        end
        if PointInRect(x, y, 220, view.h - 72, 230, 42) then ObserveRecollection() end
        return
    end
    if compilationOpen then
        local cardW = (view.w - 96) / 3
        for index = 1, 3 do
            local x0 = 30 + (index - 1) * (cardW + 18)
            if PointInRect(x, y, x0, 100, cardW, 210) then SelectCompilationFramework(index); return end
        end
        if PointInRect(x, y, 30, 398, view.w - 60, 55) then LockCompilationDetail(); return end
        if PointInRect(x, y, view.w - 190, view.h - 62, 160, 38) then
            if compilationRunner:canArchive() then CommitCH01() end
        end
        return
    end
    if dialogueNode then
        if dialogueNode.type == "cine" then
            local b = _cineSkipBtn_
            if b and PointInRect(x, y, b.x, b.y, b.w, b.h) then
                cinePlaying_ = nil
                AdvanceDialogue(KEY_1)
            end
            return
        end
        local panelY = view.h - 196
        local panelW = view.w - 56
        if dialogueNode.type == "question" then
            local choices = dialogueRunner:questionChoices()
            for index = 1, #choices do
                local bx = 28 + 18 + (index - 1) * ((panelW - 54) / 4)
                if PointInRect(x, y, bx, panelY + 106, (panelW - 66) / 4, 52) then
                    if choices[index].available then
                        AdvanceDialogue(KEY_1 + index - 1)
                    else
                        dialogueError = "该问题需要先取得对应线索"
                    end
                    return
                end
            end
        elseif dialogueNode.type == "choice" and PointInRect(x, y, 46, panelY + 106, panelW - 36, 40) then
            AdvanceDialogue(KEY_1)
            return
        elseif dialogueNode.type == "line" and PointInRect(x, y, 28, panelY, panelW, 168) then
            AdvanceDialogue(KEY_1)
            return
        end
    end
end

Color = function(c, a) return nvgRGBA(c[1], c[2], c[3], a or c[4] or 255) end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

local function Refresh()
    local g = GetGraphics()
    view.dpr = math.max(1, g:GetDPR())
    view.physicalW, view.physicalH = g:GetWidth(), g:GetHeight()
    view.w = math.max(1, view.physicalW / view.dpr)
    view.h = math.max(1, view.physicalH / view.dpr)
    view.aspect = view.w / view.h
    view.portrait = view.aspect < 0.82
    view.compact = view.w < 900 or view.h < 620
    view.fontScale = math.max(0.78, math.min(1.18, math.min(view.w / 1280, view.h / 720)))
end

local function Text(x, y, s, size, color, align)
    if fontId == -1 then return end
    nvgFontFaceId(vg, fontId)
    nvgFontSize(vg, size)
    local a = NVG_ALIGN_LEFT
    if align == "c" then a = NVG_ALIGN_CENTER elseif align == "r" then a = NVG_ALIGN_RIGHT end
    nvgTextAlign(vg, a + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, Color(color))
    nvgText(vg, x, y, s, nil)
end

-- 水平居中文本（cine 过场标题 / 说明 / 跳过按钮用）
local function TextCenter(x, y, s, size, color)
    return Text(x, y, s, size, color, "c")
end

local function DrawButton(x, y, w, h, label, active, hint, focused)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 4)
    nvgFillColor(vg, nvgRGBA(active and 49 or 12, active and 76 or 24, active and 76 or 30, active and 220 or 210))
    nvgFill(vg)
    nvgStrokeColor(vg, Color((active or focused) and C.copper or C.tide, (active or focused) and 230 or 130))
    nvgStrokeWidth(vg, (active or focused) and 2 or 1)
    nvgStroke(vg)
    Text(x + 14, y + h * 0.46, (focused and "› " or "") .. label, 13, (active or focused) and C.paper or C.soft, nil)
    if hint then Text(x + w - 12, y + h * 0.46, hint, 10, C.soft, "r") end
end

local function DrawTide(y, amp, alpha, speed)
    nvgBeginPath(vg)
    for i = 0, 24 do
        local x = view.w * i / 24
        local wave = math.sin(time * speed + i * 0.9) * amp
        if i == 0 then nvgMoveTo(vg, x, y + wave) else nvgLineTo(vg, x, y + wave) end
    end
    nvgStrokeColor(vg, Color(C.tide, alpha))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

local function StartNarrative()
    local contracts = ContractLoader.load()
    local function constructor(module, name, ...)
        local factory = module.new or module.New
        assert(type(factory) == "function", name .. ": missing constructor")
        return factory(...)
    end
    narrativeStore = constructor(StateStore, "StateStore", contracts)
    narrativeBus = constructor(EventBus, "EventBus", contracts)
    narrativeEvaluator = constructor(ConditionEvaluator, "ConditionEvaluator", narrativeStore)
    dialogueRunner = constructor(DialogueRunner, "DialogueRunner", narrativeStore, narrativeBus, narrativeEvaluator, dialogueContent)
    ch01CaseRunner = CH01CaseRunner.New()
    ch02CaseRunner = CH02CaseRunner.New(narrativeStore, narrativeBus)
    compilationOpen = false
    recollectionOpen = false
    evidenceBoardOpen = false
    dialogueNode = nil
    dialogueError = nil
    ch03Runner = nil
ch03Engine = nil
ch03Active = false
ch03Petitioner = "CENYAO"
ch03Plan = nil
ch03Limits = {}
    dialogueRunner:start()
    investigationRunner = constructor(InvestigationRunner, "InvestigationRunner", narrativeStore, narrativeBus, narrativeEvaluator, investigationContent)
    evidenceStore = EvidenceStore.New(contracts, narrativeStore, narrativeBus)
    recollectionRunner = constructor(RecollectionRunner, "RecollectionRunner", narrativeStore, narrativeBus, narrativeEvaluator, recollectionContent)
    compilationRunner = constructor(CompilationRunner, "CompilationRunner", narrativeStore, narrativeBus, narrativeEvaluator,
        contracts:getChapterContract("CH01"), compilationContent)
    presentationResolver = constructor(PresentationResolver, "PresentationResolver", narrativeStore)
    saveManager = constructor(SaveManager, "SaveManager", contracts, EngineStorage())
    if recollectionOpen then recollectionRunner:enter() end
    print("[dialogue] CH01 示例对话已启动")
    print("[investigation] CH01 市场热点已接入证据板")
end

AdvanceDialogue = function(key)
    if not dialogueRunner or dialogueRunner:isFinished() then return end
    local ok, result = pcall(function()
        local node = dialogueRunner:current()
        if node.type == "line" then
            return dialogueRunner:advance()
        elseif node.type == "question" then
            local answerIndex = key == KEY_4 and 5 or key - KEY_1 + 1
            local choices = dialogueRunner:questionChoices()
            if not choices[answerIndex] or not choices[answerIndex].available then
                error("该问题需要先取得对应线索")
            end
            return dialogueRunner:choose(answerIndex)
        elseif node.type == "choice" then
            local option = node.options and node.options[1]
            local payload = option and option.cohab
            local nextNode = dialogueRunner:choose(1)
            ApplyCH03Cohab(payload)
            return nextNode
        end
    end)
    if ok then
        dialogueNode, dialogueError = result, nil
        if ch03Active and dialogueRunner and dialogueRunner:isFinished() then CompleteCH03() end
    else
        dialogueError = tostring(result)
        print("[dialogue] ERROR: " .. dialogueError)
    end
end

EngineStorage = function()
    fileSystem:CreateDir("saves")
    return {
        write = function(_, path, value)
            local file = File(path, FILE_WRITE)
            if not file:IsOpen() then return false, "无法打开存档文件" end
            file:WriteString(value)
            file:Close()
            return true
        end,
        read = function(_, path)
            if not fileSystem:FileExists(path) then return nil end
            local file = File(path, FILE_READ)
            if not file:IsOpen() then return nil end
            local value = file:ReadString()
            file:Close()
            return value
        end,
        exists = function(_, path) return fileSystem:FileExists(path) end,
        list = function(_)
            return fileSystem:ScanDir("saves/", "*.json", SCAN_FILES, false)
        end,
    }
end

local function SaveContext()
    return {
        store = narrativeStore,
        bus = narrativeBus,
        runners = {
            dialogue = dialogueRunner,
            investigation = investigationRunner,
            recollection = recollectionRunner,
            compilation = compilationRunner,
            ch01Case = ch01CaseRunner,
            ch02Case = ch02CaseRunner,
        },
        achievementLedger = {},
    }
end

-- FR-12 章末过场策略：
--   "panorama" (默认，PRD 正选)：3D 全景过场（已实机验收通过，Web 平台最可靠）
--   "video"：mp4 视频过场 — 仅当 UrhoX 原生 VideoPlayer 组件可用时启用，否则自动回落 panorama
local CHAPTER_END_STRATEGY = "panorama"

CommitCH01 = function()
    if not ch01CaseRunner then
        saveNotice = "章节尚未完成，不能提交结果"
        return false
    end
    local view = ch01CaseRunner:view()
    if view.state ~= "COMPLETE" or not view.complete or not view.result then
        saveNotice = "章节尚未完成，不能提交结果"
        return false
    end
    local okOutcome, outcome = pcall(function() return ch01CaseRunner:outcome() end)
    if not okOutcome then
        saveNotice = "CH01 提交失败：" .. tostring(outcome)
        return false
    end
    local contracts = ContractLoader.load()
    local committer = OutcomeCommitter.new(narrativeStore, narrativeBus, contracts)
    local ok, report = committer:commit(outcome)
    if ok then
        saveNotice = "CH01 已提交：归档与事件完成"
        local panoramaEnabled = Panorama.IsEnabled()
        print("[commit-ch01] ok. strategy=" .. CHAPTER_END_STRATEGY .. " panoramaEnabled=" .. tostring(panoramaEnabled))

        -- 策略：video（仅当检测到原生视频组件）
        if CHAPTER_END_STRATEGY == "video" and panoramaEnabled and VideoTransition.IsSupported() then
            local finished = function()
                videoTransitionOpen = false
            end
            local vOk, vErr = VideoTransition.Enter(CHAPTER_VIDEO_PATH, finished, {
                durationSec = CHAPTER_VIDEO_DURATION_SEC,
            })
            videoTransitionOpen = vOk == true
            if not vOk then
                print("[commit-ch01] video failed; fallback panorama. err=" .. tostring(vErr))
            end
        end

        -- 默认 / 视频失败回落：走 3D 全景（PRD FR-12 正选）
        if not videoTransitionOpen then
            if panoramaEnabled then
                local entered, enterErr = Panorama.Enter(chapterTransitionsData)
                panoramaOpen = entered == true
                print("[commit-ch01] panorama enter=" .. tostring(entered) .. " err=" .. tostring(enterErr or ""))
            end
        end
        SaveSlot()
        return true
    end
    saveNotice = "CH01 提交失败：" .. tostring(report)
    print("[commit-ch01] FAILED: " .. tostring(report))
    return false
end

SaveSlot = function()
    if not saveManager then
        saveNotice = "保存失败：记录器未就绪。仍停留在当前页。"
        return false, "记录器未就绪"
    end
    local ok, err = saveManager:save("slot-01", SaveContext())
    saveNotice = ok and "已保存：存档槽 01" or ("保存失败：" .. tostring(err) .. "。仍停留在当前页。")
    if ok then
        print("[ch02] save ok node=" .. tostring(ch02CaseRunner and ch02CaseRunner:view().node))
    else
        print("[ch02] save failed: " .. tostring(err))
    end
    return ok, err
end

SaveAndReturnToMenu = function()
    if not ch02CaseRunner or not ch02CaseRunner:allowsMidSaveReturn() then
        saveNotice = "当前页不能保存返回。请留在补夜号继续。"
        print("[ch02] save-return rejected node=" .. tostring(ch02CaseRunner and ch02CaseRunner:view().node))
        return false
    end
    local ok, err = SaveSlot()
    if not ok then
        saveNotice = "保存失败：" .. tostring(err or "未知错误") .. "。仍停留在当前页，进度未改变。"
        return false
    end
    menuActive = true
    menuIndex = 1
    menuNotice = "记录已保存。选择继续记录可回到同一节点。"
    saveNotice = "已保存并返回主菜单。"
    print("[ch02] save-return ok node=" .. tostring(ch02CaseRunner:view().node))
    return true
end

ContinueRecord = function()
    StartNarrative()
    if not saveManager or not saveManager.storage:exists("saves/slot-01.json") then
        menuActive = true
        menuNotice = "没有可继续的记录。"
        saveNotice = "没有可继续的记录。"
        print("[ch02] continue missing save")
        return false
    end
    local ok, err = saveManager:load("slot-01", SaveContext())
    if not ok then
        menuActive = true
        menuNotice = "读档失败：" .. tostring(err)
        saveNotice = "读档失败：" .. tostring(err)
        print("[ch02] continue load failed: " .. tostring(err))
        return false
    end
    evidenceBoardOpen = false
    recollectionOpen = false
    compilationOpen = false
    menuActive = false
    if ResumeCH03IfActive() then return true end
    local view = ch02CaseRunner and ch02CaseRunner:view() or {}
    if view.started and view.node then
        saveNotice = view.restoreNotice or ("已继续记录：" .. tostring(view.node))
        print("[ch02] continue node=" .. tostring(view.node)
            .. " mask=" .. tostring(view.entryMask)
            .. " cen=" .. tostring(view.cenChoice)
            .. " q=" .. tostring(view.qMask)
            .. " sample=" .. tostring(view.sampleMask)
            .. " beat=" .. tostring(view.clueBeat)
            .. " yao=" .. tostring(view.viewedYao)
            .. " dian=" .. tostring(view.viewedDian)
            .. " dual=" .. tostring(view.dualViewComplete)
            .. " clock=" .. tostring(view.node == "D0" or view.node == "C6" or view.node == "T05" or view.node == "T07")
            .. " decree=" .. tostring(view.diagnostic and view.diagnostic.decree))
        return true
    end
    if TryEnterCH02() then return true end
    if TryEnterCH03() then return true end
    saveNotice = "已还原：存档槽 01"
    return true
end

LoadSlot = function()
    return ContinueRecord()
end

local function DrawSaveNotice()
    if not saveNotice then return end
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 28, view.h - 82, 360, 42, 5)
    nvgFillColor(vg, nvgRGBA(9, 18, 24, 235))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 180))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(42, view.h - 61, saveNotice, 12, C.paper, nil)
end

local function DrawDebtEcho()
    if not presentationResolver then return end
    local resolved = presentationResolver:resolve()
    if #resolved.loadScreenText == 0 then return end
    local entry = resolved.loadScreenText[1]
    nvgBeginPath(vg)
    nvgRoundedRect(vg, view.w - 314, view.h - 110, 286, 68, 5)
    nvgFillColor(vg, nvgRGBA(34, 25, 26, 220))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.accent, 210))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(view.w - 298, view.h - 86, "记忆债务 · 裂纹印章", 12, C.accent, nil)
    Text(view.w - 298, view.h - 60, entry.text, 11, C.paper, nil)
end

local function EnterCompilation()
    compilationOpen = true
    compilationNotice = nil
end

local function ExitCompilation()
    compilationOpen = false
    compilationNotice = nil
end

SelectCompilationFramework = function(index)
    local frameworks = compilationRunner:availableFrameworks()
    local frameworkId = frameworks[index]
    if frameworkId then
        local ok, err = pcall(function() compilationRunner:selectFramework(frameworkId) end)
        compilationNotice = ok and nil or tostring(err)
    end
end

local function SelectCompilationDetail(delta)
    local details = compilationRunner:details()
    local current = compilationRunner:selectedDetail()
    local index = 1
    for i, detail in ipairs(details) do if detail.id == current then index = i end end
    local nextIndex = ((index - 1 + delta) % #details) + 1
    compilationNotice = details[nextIndex].id
end

LockCompilationDetail = function()
    local detailId = compilationNotice
    if detailId == nil or not string.match(detailId, "^[A-Z_]+$") then
        compilationNotice = "先选择要删节的细节"
        return
    end
    local ok, err = pcall(function() compilationRunner:eraseDetail(detailId) end)
    compilationNotice = ok and ("已删节：" .. detailId) or tostring(err)
end

ArchiveCompilation = function()
    local OutcomeCommitter = require("core.outcome_committer")
    local committer = OutcomeCommitter.new(narrativeStore, narrativeBus, ContractLoader.load())
    local ok, err = committer:commit(compilationRunner:archive())
    compilationNotice = ok and "编纂已归档：公共叙述已写入" or tostring(err)
end

local GRAPHICS_MODES = { "high", "mid", "off" }
local GRAPHICS_MODE_LABELS = { high = "精致", mid = "流畅", off = "关闭" }

local function RestoreGraphicsMode()
    if not fileSystem:FileExists("settings/graphics.txt") then return end
    local file = File("settings/graphics.txt", FILE_READ)
    if not file:IsOpen() then return end
    local value = file:ReadString()
    file:Close()
    if type(value) ~= "string" then return end
    value = value:gsub("%s+", "")
    for index = 1, #GRAPHICS_MODES do
        if GRAPHICS_MODES[index] == value then
            graphicsMode = value
            print("[graphics] restored mode=" .. graphicsMode)
            return
        end
    end
    print("[graphics] ignore invalid saved mode: " .. tostring(value))
end

local function CycleGraphicsMode()
    for index = 1, #GRAPHICS_MODES do
        if GRAPHICS_MODES[index] == graphicsMode then
            graphicsMode = GRAPHICS_MODES[(index % #GRAPHICS_MODES) + 1]
            break
        end
    end
    fileSystem:CreateDir("settings")
    local file = File("settings/graphics.txt", FILE_WRITE)
    if file:IsOpen() then
        file:WriteString(graphicsMode)
        file:Close()
    else
        print("[graphics] WARN persist failed, keep session-only")
    end
    ParallaxBG.SetEnabled(ParallaxActive())
    Panorama.SetEnabled(ParallaxActive())
    Explorer3D.SetEnabled(ParallaxActive())
    Recollection3D.SetEnabled(ParallaxActive())
    Recollection3D.SetEnabled(ParallaxActive())
    if not ParallaxActive() and panoramaOpen then
        Panorama.Leave()
        panoramaOpen = false
        saveNotice = "3D 章节过场已按画质档关闭，回落静态过场图。"
    end
    if not ParallaxActive() and recollectionOpen then
        Recollection3D.Leave()
    end
    if not ParallaxActive() and Explorer3D.IsOpen() then
        Explorer3D.Leave()
        menuActive = true
        menuIndex = 1
        saveNotice = "3D 枢纽探索已按画质档关闭，返回主菜单。"
    end
    menuNotice = "画质档位：" .. (GRAPHICS_MODE_LABELS[graphicsMode] or graphicsMode)
        .. (graphicsMode == "off" and "（视差与 3D 过场/枢纽关闭）" or "（视差背景+3D 枢纽开启）")
    print("[graphics] mode=" .. graphicsMode)
end

-- =============================================================================
-- T2 FR-18：枢纽 NPC 对话栈
-- 设计（NFR-09 合规）：
--   1. Explorer3D 交互成功后，把当前 dialogueRunner 的快照存下（含 graph 引用）
--   2. 用 hubDialogues[id] 构建一个新 DialogueRunner（与 CH01/CH03 运行时零耦合）
--   3. AdvanceDialogue / DrawDialogue 的现有代码会直接用新 runner（dialogueNode 每次调用 current 刷新）
--   4. 对话跑完或用户按 ESC，还原旧 runner 的 snapshot + 旧 runner 指针，切回 Explorer3D 视图
--   5. 若用户尚未进入任何章节（narrativeStore=nil，比如 Ctrl+Shift+E 直接从主菜单进），
--      则临时创建一个迷你 narrative 环境（contracts/store/bus/evaluator），对话结束丢弃。
-- =============================================================================
local function EnsureNarrativeRuntimeForHub()
    if narrativeStore and narrativeBus and narrativeEvaluator then return true end
    local ok, err = pcall(function()
        local contracts = ContractLoader.load()
        local function ctor(mod, name, ...)
            local f = mod.new or mod.New
            assert(type(f) == "function", name .. ": missing constructor")
            return f(...)
        end
        narrativeStore = ctor(StateStore, "StateStore", contracts)
        narrativeBus = ctor(EventBus, "EventBus", contracts)
        narrativeEvaluator = ctor(ConditionEvaluator, "ConditionEvaluator", narrativeStore)
    end)
    if not ok then
        saveNotice = "枢纽叙事环境初始化失败：" .. tostring(err)
        print("[hub-fr18] init failed: " .. tostring(err))
        return false
    end
    print("[hub-fr18] narrative runtime bootstrapped for hub dialogue")
    return true
end

function EnterHubNPCDialogue(npcId)
    if not Explorer3D.IsOpen() then
        saveNotice = "枢纽 NPC 对话只能在灯下栈桥探索中触发"
        return false
    end
    if hubDialogueActive then
        saveNotice = "已有对话进行中，先退出当前对话"
        return false
    end
    -- 映射 NPC 占位 id 到对话图 key（RegisterNPC 时写的 dialogueEntryId 是占位 TBD 字符串；
    -- 这里先手动映射，FR-18 后续对接真实 dialogueEntryId 再改成按 id 查 hubDialogues[npc.dialogueEntryId]）
    local graphKeyMap = {
        liangwei_shed = "HUB_LIANGWEI_PRESS_KIOSK",
        grocer       = "HUB_GROCER_OLD_STALL",
    }
    local key = graphKeyMap[npcId]
    local graph = key and hubDialogues[key] or nil
    if not graph then
        saveNotice = "（T2 原型）该 NPC 对话尚未编入内容：npcId=" .. tostring(npcId)
        return false
    end
    if not EnsureNarrativeRuntimeForHub() then return false end
    -- 保存旧 runner 快照（若存在）
    hubDialoguePrevRunner = dialogueRunner
    hubDialoguePrevSnapshot = nil
    hubDialoguePrevGraphContent = nil
    if dialogueRunner then
        local okSnap, snap = pcall(function() return dialogueRunner:snapshot() end)
        if okSnap then hubDialoguePrevSnapshot = snap end
        if dialogueRunner.graph then hubDialoguePrevGraphContent = dialogueRunner.graph.id end
    end
    -- 构建 NPC runner
    local okBuild, newRunner = pcall(function()
        return DialogueRunner.new(narrativeStore, narrativeBus, narrativeEvaluator, graph)
    end)
    if not okBuild then
        saveNotice = "NPC 对话构建失败：" .. tostring(newRunner)
        hubDialoguePrevRunner = nil; hubDialoguePrevSnapshot = nil
        return false
    end
    dialogueRunner = newRunner
    local okStart, startErr = pcall(function() dialogueRunner:start() end)
    if not okStart then
        saveNotice = "NPC 对话启动失败：" .. tostring(startErr)
        dialogueRunner = hubDialoguePrevRunner
        hubDialoguePrevRunner = nil; hubDialoguePrevSnapshot = nil
        return false
    end
    local okCurr, curr = pcall(function() return dialogueRunner:current() end)
    dialogueNode = okCurr and curr or nil
    dialogueError = nil
    hubDialogueActive = true
    hubDialogueReturnToHub = true
    hubDialogueNPCId = npcId
    saveNotice = "进入 NPC 对话：" .. (graph.id or key)
    print("[hub-fr18] enter npc=" .. tostring(npcId) .. " graph=" .. tostring(graph.id))
    return true
end

ExitHubDialogueBackToExplorer = function()
    if not hubDialogueActive then return end
    -- 还原旧 runner 指针 + 快照
    dialogueRunner = hubDialoguePrevRunner
    if dialogueRunner and hubDialoguePrevSnapshot then
        pcall(function() dialogueRunner:restore(hubDialoguePrevSnapshot) end)
    end
    if dialogueRunner then
        local ok, curr = pcall(function() return dialogueRunner:current() end)
        dialogueNode = ok and curr or nil
    else
        dialogueNode = nil
    end
    dialogueError = nil
    hubDialogueActive = false
    hubDialoguePrevRunner = nil
    hubDialoguePrevSnapshot = nil
    hubDialoguePrevGraphContent = nil
    hubDialogueReturnToHub = false
    hubDialogueNPCId = nil
    saveNotice = "已离开 NPC 对话，回到灯下栈桥探索（ESC 回主菜单）"
    print("[hub-fr18] exit dialogue, back to explorer")
end

MenuOpenSession = function(index)
    if index == 1 then
        ContinueRecord()
        return
    elseif index == 2 then
        menuNotice = "新建记录将重置当前章节；当前原型继续使用 CH01 运行时"
        StartNarrative()
        menuActive = false
        menuNotice = nil
        return
    elseif index == 3 then
        menuNotice = "卷宗回望：F9 还原最近一次记录"
    elseif index == 4 then
        CycleGraphicsMode()
    elseif index == 5 then
        engine:Exit()
    end
end

local function MoveMenu(delta)
    menuIndex = ((menuIndex - 1 + delta) % #menuItems) + 1
    menuNotice = nil
end

local function DrawMenuSeal(x, y, radius)
    nvgBeginPath(vg)
    nvgCircle(vg, x, y, radius)
    nvgStrokeColor(vg, Color(C.copper, 150))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x - radius * 0.62, y)
    nvgLineTo(vg, x + radius * 0.62, y)
    nvgMoveTo(vg, x, y - radius * 0.62)
    nvgLineTo(vg, x, y + radius * 0.62)
    nvgStrokeColor(vg, Color(C.tide, 100))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(x, y + 2, "税", 18, C.paper, "c")
end

local function DrawMainMenu()
    -- NFR-08：已对照 FT_REF_05_主菜单.png。采用雨夜档案入口、左侧动词菜单、右下版本信息；
    -- 重要信息以文字+印章/线条双通道传达，中心保留无干扰的世界层空间。
    local w, h = view.w, view.h
    local left = math.max(46, w * 0.075)
    local titleY = math.max(92, h * 0.22)
    local menuY = titleY + 142
    local panelW = math.min(350, w * 0.3)
    if view.portrait then
        left = math.max(28, w * 0.08)
        titleY = math.max(72, h * 0.12)
        menuY = titleY + 118
        panelW = math.min(310, w * 0.78)
    end

    DrawImageBackground("menu", nvgRGBA(205, 220, 220, 150))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, h)
    nvgFillColor(vg, nvgRGBA(3, 10, 15, 72))
    nvgFill(vg)

    -- 雨夜与港口的低对比结构层，替代常驻背景图也保持参考图的空间重心。
    for i = 1, 8 do
        local x = w * (0.48 + i * 0.065)
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, h * 0.12)
        nvgLineTo(vg, x - 18, h * 0.72)
        nvgStrokeColor(vg, nvgRGBA(73, 115, 145, 16 + i * 2))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
    end
    nvgBeginPath(vg)
    nvgRect(vg, w * 0.42, h * 0.68, w * 0.58, h * 0.32)
    nvgFillColor(vg, nvgRGBA(18, 29, 35, 185))
    nvgFill(vg)
    DrawTide(h * 0.78, 5, 65, 0.45)
    DrawTide(h * 0.84, 4, 38, 0.7)

    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w * 0.46, h)
    nvgFillColor(vg, nvgRGBA(3, 10, 15, 224))
    nvgFill(vg)

    Text(left, titleY, "《遗忘税》", math.min(58, h * 0.09) * view.fontScale, C.paper, nil)
    Text(left + 3, titleY + 48, "记忆并未消失，只是改写了归属", 14, C.soft, nil)
    nvgBeginPath(vg)
    nvgMoveTo(vg, left, titleY + 74)
    nvgLineTo(vg, left + math.min(300, panelW), titleY + 74)
    nvgStrokeColor(vg, Color(C.copper, 150))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    DrawMenuSeal(left + math.min(316, panelW + 16), titleY + 74, 13)

    nvgBeginPath(vg)
    nvgMoveTo(vg, left - 8, menuY - 18)
    nvgLineTo(vg, left - 8, menuY + #menuItems * 42)
    nvgStrokeColor(vg, Color(C.copper, 180))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    for index, label in ipairs(menuItems) do
        local y = menuY + (index - 1) * 42
        local active = index == menuIndex
        if active then
            nvgBeginPath(vg)
            nvgRoundedRect(vg, left + 16, y - 19, math.min(230, panelW - 14), 38, 3)
            nvgFillColor(vg, nvgRGBA(49, 76, 76, 135))
            nvgFill(vg)
            nvgStrokeColor(vg, Color(C.copper, 210))
            nvgStrokeWidth(vg, 1)
            nvgStroke(vg)
            Text(left + 28, y, "›", 19, C.copper, nil)
        end
        Text(left + 54, y, label, active and 18 or 16, active and C.paper or C.soft, nil)
        if index == 4 then
            Text(left + 54, y + 20, "画质：" .. (GRAPHICS_MODE_LABELS[graphicsMode] or graphicsMode) .. "（点击切换）", 11, C.tide, nil)
        end
    end

    nvgBeginPath(vg)
    nvgRoundedRect(vg, left - 8, h - 112, math.min(240, panelW), 62, 4)
    nvgFillColor(vg, nvgRGBA(8, 17, 22, 235))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 120))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(left + 10, h - 88, "CH01 记忆黑市", 13, C.paper, nil)
    Text(left + 10, h - 65, "上次归档：雨夜 · R1.0", 11, C.soft, nil)

    Text(w - 28, h - 22, "R1.0", 12, C.soft, "r")
    Text(w - 28, 24, "述税档案局  /  记忆归档 · 交易核验 · 过息征收", 11, C.soft, "r")
    if menuNotice then Text(left, h - 132, menuNotice, 11, C.copper, nil) end
end

local function DrawCompilation()
    DrawImageBackground("compilation", nvgRGBA(210, 220, 220, 105))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillColor(vg, nvgRGBA(4, 11, 17, 135))
    nvgFill(vg)
    Text(30, 28, "CH01 记忆黑市", 18, C.paper, nil)
    Text(30, 58, "叙述编纂", 14, C.accent, nil)
    local frameworks = compilationRunner:availableFrameworks()
    local selected = compilationRunner:selectedFramework()
    local cardW = (view.w - 96) / 3
    for index, frameworkId in ipairs(frameworks) do
        local item = compilationContent.frameworks[index]
        local x = 30 + (index - 1) * (cardW + 18)
        local active = frameworkId == selected
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, 100, cardW, 210, 7)
        nvgFillColor(vg, nvgRGBA(10, 19, 25, 225))
        nvgFill(vg)
        nvgStrokeColor(vg, Color(active and C.accent or C.tide, active and 230 or 110))
        nvgStrokeWidth(vg, active and 2 or 1)
        nvgStroke(vg)
        Text(x + 16, 130, item.title, 18, active and C.paper or C.soft, nil)
        Text(x + 16, 164, "公共叙述骨架", 11, C.soft, nil)
        Text(x + 16, 194, "需要删节：1 项", 12, C.accent, nil)
        Text(x + 16, 222, "容量：" .. item.capacity, 12, C.soft, nil)
        Text(x + 16, 252, "最低证据：" .. item.minimumEvidence, 12, C.soft, nil)
    end

    local warning = compilationRunner:hasEvidenceWarning()
    Text(30, 346, warning and "感知／证据不足：方案仍可编纂，后果文本将不同" or "感知充分：所有方案保持可选", 13,
        warning and C.accent or C.tide, nil)
    Text(view.w - 30, 346, "已保存 3 / 5", 13, C.paper, "r")

    Text(30, 388, "必须删节一项细节", 16, C.paper, nil)
    local details = compilationRunner:details()
    local selectedDetail = compilationRunner:selectedDetail()
    for index, detail in ipairs(details) do
        local x = 30 + (index - 1) * ((view.w - 60) / #details)
        local active = detail.id == selectedDetail or detail.id == compilationNotice
        Text(x + 10, 424, detail.title, 12, active and C.accent or C.soft, nil)
        if active then
            nvgBeginPath(vg)
            nvgRect(vg, x + 8, 438, 88, 2)
            nvgFillColor(vg, Color(C.accent))
            nvgFill(vg)
        end
    end
    Text(30, view.h - 64, "裂纹印章：被删去的细节不会消失，会以另一种形式继续存在", 13, C.accent, nil)
    DrawButton(view.w - 190, view.h - 62, 160, 38, "归档编纂", true, "Enter")
    Text(30, view.h - 30, "点击卡片选骨架 · 点击细节锁定 · 点击归档", 12, C.soft, nil)
    if compilationNotice then Text(view.w - 30, view.h - 30, compilationNotice, 12, C.paper, "r") end
end

local function EnterRecollection()
    recollectionOpen = true
    recollectionNotice = nil
    recollectionRunner:enter()
    -- FR-13 S2：精致档+关闭档以外（high/mid）加载 3D 场景，首机位用 recollectionRunner.currentViewpoint()
    -- （currentViewpoint 的初始值由 recollectionContent.defaultViewpoint 决定，CH01 是 P1）
    if Recollection3D.IsEnabled() then
        Recollection3D.Enter(recollectionRunner:currentViewpoint())
    end
end

local function ExitRecollection()
    recollectionRunner:exit()
    recollectionOpen = false
    recollectionNotice = nil
    if Recollection3D.IsOpen() then Recollection3D.Leave() end
end

local function SwitchRecollection(delta)
    local ids = { "P1", "P2", "P3" }
    local current = recollectionRunner:currentViewpoint()
    local index = 1
    for i, id in ipairs(ids) do if id == current then index = i end end
    local nextIndex = ((index - 1 + delta) % #ids) + 1
    local nextId = ids[nextIndex]
    -- 同步：叙事层 + 3D 层同时切，NFR-13 同机位确定性（叙事层唯一真相源）
    recollectionRunner:switchViewpoint(nextId)
    if Recollection3D.IsActiveNow() then Recollection3D.SwitchTo(nextId) end
    recollectionNotice = nil
end

ObserveRecollection = function()
    local observation = recollectionRunner:observe()
    recollectionRunner:completeViewpoint(recollectionRunner:currentViewpoint())
    recollectionNotice = "已记录：" .. observation.observationId
end

local function DrawStabilityWave(x, y, w, h)
    nvgBeginPath(vg)
    for i = 0, 24 do
        local px = x + w * i / 24
        local py = y + h * 0.5 + math.sin(time * 2 + i * 0.8) * h * 0.35
        if i == 0 then nvgMoveTo(vg, px, py) else nvgLineTo(vg, px, py) end
    end
    nvgStrokeColor(vg, Color(C.paper, 190))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

local function DrawRecollection()
    DrawImageBackground("recollection", nvgRGBA(205, 220, 225, 130))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillColor(vg, nvgRGBA(4, 12, 20, 122))
    nvgFill(vg)
    DrawRecollectionSkeleton()
end

-- 余述重建的 UI 骨架（S0 与 S2 共享，S2 不画背景矩形以免覆盖 UrhoX 3D 视口）
-- 包含：标题、稳定度模块、P1/P2/P3 竖排机位切换、中央线索说明、元信息卡、扫描按钮、notice
DrawRecollectionSkeleton = function()
    local observation = recollectionRunner:observe()
    local current = recollectionRunner:currentViewpoint()
    local completed = narrativeStore:get("local.ch01.viewpoints_completed")
    Text(30, 28, "CH01 记忆黑市", 18, C.paper, nil)
    Text(30, 58, "余述重建" .. (Recollection3D.IsActiveNow() and " · S2 机位" or " · S0 插画"), 14, C.accent, nil)

    Text(view.w - 250, 28, "余述稳定度", 14, C.paper, nil)
    Text(view.w - 88, 28, "72%", 22, C.accent, "r")
    DrawStabilityWave(view.w - 250, 45, 220, 24)

    local ids = { "P1", "P2", "P3" }
    for index, id in ipairs(ids) do
        local y = 150 + (index - 1) * 150
        local selected = id == current
        nvgBeginPath(vg)
        nvgCircle(vg, 86, y, selected and 25 or 20)
        nvgFillColor(vg, Color(selected and C.accent or C.tide, selected and 180 or 90))
        nvgFill(vg)
        nvgStrokeColor(vg, Color(C.paper, selected and 220 or 80))
        nvgStrokeWidth(vg, selected and 2 or 1)
        nvgStroke(vg)
        Text(86, y, id, 12, C.paper, "c")
        local vp = recollectionContent.viewpoints[index]
        Text(126, y - 12, vp.label, 14, selected and C.paper or C.soft, nil)
        Text(126, y + 12, vp.witness, 11, C.soft, nil)
        if contains(completed, id) then Text(126, y + 34, "已完成", 10, C.tide, nil) end
    end

    nvgBeginPath(vg)
    nvgRoundedRect(vg, 220, 120, view.w - 470, view.h - 250, 8)
    nvgFillColor(vg, nvgRGBA(8, 18, 25, Recollection3D.IsActiveNow() and 155 or 175))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 120))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(248, 154, observation.label .. " · " .. observation.witness, 16, C.paper, nil)
    Text(248, 188, observation.observationId, 12, C.accent, nil)
    Text(248, 230, observation.text, 14, C.paper, nil)
    for i, residue in ipairs(observation.sensoryResidue) do
        Text(248, 280 + (i - 1) * 28, "· " .. residue, 12, C.soft, nil)
    end

    nvgBeginPath(vg)
    nvgRoundedRect(vg, view.w - 260, 86, 230, 70, 5)
    nvgFillColor(vg, nvgRGBA(50, 43, 35, 220))
    nvgFill(vg)
    Text(view.w - 245, 108, recollectionContent.location, 11, C.paper, nil)
    Text(view.w - 245, 134, recollectionContent.date, 11, C.soft, nil)
    DrawButton(220, view.h - 72, 230, 42, "扫描当前余述", true, "点击")
    Text(520, view.h - 28, "Q / E 切换机位 · F 扫描 · Esc 返回", 13, C.soft, nil)
    if recollectionNotice then Text(view.w - 30, view.h - 28, recollectionNotice, 12, C.accent, "r") end
end

-- FR-13 S2 专用渲染：UrhoX 视口先渲染好 3D，这里叠 recollection3d.DrawHUD（雨幕/黑场过渡）+ 通用 UI 骨架
local function DrawRecollection3D()
    Recollection3D.DrawHUD(vg, view, time)
    DrawRecollectionSkeleton()
end

local function CurrentHotspot()
    return investigationContent.hotspots[investigationHotspotIndex]
end

local function MoveHotspot(delta)
    local count = #investigationContent.hotspots
    investigationHotspotIndex = ((investigationHotspotIndex - 1 + delta) % count) + 1
    evidenceNotice = nil
end

InteractHotspot = function()
    local hotspot = CurrentHotspot()
    local status = investigationRunner:status(hotspot.id)
    if status == "observable" then
        local evidence = investigationRunner:interact(hotspot.id)
        if evidence then
            local added = evidenceStore:AddEvidence(evidence.id, {
                source = hotspot.id,
                text = evidence.id,
                tags = {},
                chapter_source = "CH01",
            })
            if not added.ok and added.err.code ~= "DUPLICATE_EVIDENCE" then
                evidenceNotice = "证据记录失败：" .. added.err.code
                return
            end
            evidenceNotice = "已调查：" .. evidence.id .. " · " .. evidence.reliability
        end
    elseif status == "investigated" then
        investigationRunner:archive(hotspot.evidenceId)
        evidenceNotice = "已归档：" .. hotspot.evidenceId
    elseif status == "archived" then
        evidenceNotice = "已归档：" .. hotspot.evidenceId
    else
        evidenceNotice = "该热点尚未显形"
    end
end

local function DrawEvidenceCard(hotspot, x, y, w, h, selected)
    local status = investigationRunner:status(hotspot.id)
    local border = status == "archived" and C.paper or (selected and C.accent or C.tide)
    local fill = status == "undiscovered" and {16, 25, 30, 180} or {10, 20, 26, 230}
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 6)
    nvgFillColor(vg, Color(fill))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(border, status == "undiscovered" and 65 or 210))
    nvgStrokeWidth(vg, selected and 2 or 1)
    nvgStroke(vg)

    local title = status == "undiscovered" and "未发现" or hotspot.evidenceId
    Text(x + 12, y + 20, title, 13, status == "undiscovered" and C.soft or C.paper, nil)
    if status == "undiscovered" then
        Text(x + 12, y + 48, "靠近后主动观察", 11, C.soft, nil)
    else
        Text(x + 12, y + 44, "可靠性：" .. hotspot.reliability, 11, C.soft, nil)
        Text(x + 12, y + 67, "支持 " .. tostring(#(hotspot.supports or {})) .. " · 冲突 " .. tostring(#(hotspot.contradicts or {})), 11, C.soft, nil)
        local stamp = status == "archived" and "已归档" or "已调查"
        Text(x + w - 12, y + h - 14, stamp, 10, status == "archived" and C.paper or C.tide, "r")
    end
end

local function DrawEvidenceBoard()
    DrawImageBackground("evidence", nvgRGBA(205, 218, 214, 120))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillColor(vg, nvgRGBA(3, 10, 15, 150))
    nvgFill(vg)
    local margin, top, gap = 28, 58, 12
    local boardW, boardH = view.w - margin * 2, view.h - top - 92
    local colW = (boardW - gap * 2) / 3
    nvgBeginPath(vg)
    nvgRoundedRect(vg, margin, top, boardW, boardH, 8)
    nvgFillColor(vg, nvgRGBA(9, 16, 21, 245))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.paper, 150))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    local columns = { "私人记忆", "事件核心", "公共／法律记录" }
    for index, title in ipairs(columns) do
        local x = margin + (index - 1) * (colW + gap)
        Text(x + 12, top + 24, title, 14, index == 2 and C.accent or C.paper, nil)
        nvgBeginPath(vg)
        nvgMoveTo(vg, x + 8, top + 40)
        nvgLineTo(vg, x + colW - 8, top + 40)
        nvgStrokeColor(vg, Color(C.tide, 100))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
    end

    local cardY = top + 56
    for index, hotspot in ipairs(investigationContent.hotspots) do
        local column = index == 1 and 1 or (index == 2 and 2 or 3)
        local x = margin + (column - 1) * (colW + gap) + 10
        DrawEvidenceCard(hotspot, x, cardY, colW - 20, 112, index == investigationHotspotIndex)
    end
    Text(margin + 12, top + boardH - 30, "←/→ 选择热点   Space 调查／归档   Esc 返回", 12, C.soft, nil)
    DrawButton(view.w - 190, top + boardH - 50, 160, 38, "关闭证据板", false, "Esc")
    if evidenceNotice then Text(view.w - margin - 12, top + boardH - 30, evidenceNotice, 12, C.accent, "r") end
end

local function DrawWrappedText(x, y, width, text, size, color, lineHeight, maxLines)
    local line, lineCount = "", 0
    local limit = math.max(8, math.floor(width / math.max(1, size)))
    for _, code in utf8.codes(text or "") do
        local char = utf8.char(code)
        if utf8.len(line) >= limit and lineCount < maxLines then
            Text(x, y + lineCount * lineHeight, line, size, color, nil)
            line, lineCount = "", lineCount + 1
        end
        line = line .. char
    end
    if line ~= "" and lineCount < maxLines then
        Text(x, y + lineCount * lineHeight, line, size, color, nil)
        lineCount = lineCount + 1
    end
    return lineCount
end

local function FindById(list, id)
    for _, item in ipairs(list or {}) do if item.id == id then return item end end
    return nil
end

local function CasePanelRect()
    return CH02Touch.casePanelRect(view.w, view.h)
end

local function DraftLayout()
    local px, py, pw, ph = CasePanelRect()
    local buttonY = py + ph - 62
    local contentTop = py + 72
    local available = math.max(180, buttonY - 12 - contentTop)
    local frameGap, detailGap = 6, 6
    local frameH, detailH, labelH = 56, 50, 20
    local needed = 3 * frameH + 2 * frameGap + labelH + 3 * detailH + 2 * detailGap
    if needed > available then
        local scale = available / needed
        frameH = math.max(42, math.floor(frameH * scale))
        detailH = math.max(38, math.floor(detailH * scale))
    end
    local frameworks = {}
    for i = 1, 3 do
        frameworks[i] = {
            x = px + 24,
            y = contentTop + (i - 1) * (frameH + frameGap),
            w = pw - 48,
            h = frameH,
        }
    end
    local labelY = contentTop + 3 * (frameH + frameGap) - frameGap + 4
    local detailTop = labelY + 16
    local detailW = (pw - 70) / 2
    local details = {}
    for i = 1, 6 do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        details[i] = {
            x = px + 24 + col * (detailW + 22),
            y = detailTop + row * (detailH + detailGap),
            w = detailW,
            h = detailH,
        }
    end
    return {
        px = px, py = py, pw = pw, ph = ph, buttonY = buttonY,
        frameworks = frameworks, details = details, labelY = labelY,
    }
end

DrawCH01Case = function()
    if not ch01CaseRunner then return end
    local state = ch01CaseRunner:view() or { state = "ENTRY" }
    if ch01FocusState ~= state.state then
        ch01FocusState = state.state
        ch01ListIndex = 1
    end
    DrawImageBackground("dialogue", nvgRGBA(205, 220, 220, 115))
    nvgBeginPath(vg); nvgRect(vg, 0, 0, view.w, view.h); nvgFillColor(vg, nvgRGBA(3, 10, 15, 132)); nvgFill(vg)
    local px, py, pw, ph = CasePanelRect()
    nvgBeginPath(vg); nvgRoundedRect(vg, px, py, pw, ph, 8); nvgFillColor(vg, nvgRGBA(9, 18, 24, 242)); nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 190)); nvgStrokeWidth(vg, 1); nvgStroke(vg)
    Text(px + 28, py + 30, "CH01 记忆黑市 · " .. tostring(state.state), 17, C.paper, nil)
    if state.restoreNotice then Text(px + 28, py + 48, state.restoreNotice, 12, C.accent, nil) end
    if state.lastError and state.lastError ~= state.restoreNotice then Text(px + 28, py + 48, state.lastError, 12, C.accent, nil) end
    local buttonY = py + ph - 68
    local function card(y, title, body, active, xOverride, wOverride, hOverride, selected)
        local cardX = xOverride or (px + 24)
        local cardW = wOverride or (pw - 48)
        local cardH = hOverride or 64
        nvgBeginPath(vg); nvgRoundedRect(vg, cardX, y, cardW, cardH, 5)
        nvgFillColor(vg, nvgRGBA(16, 31, 38, active == false and 140 or 235)); nvgFill(vg)
        nvgStrokeColor(vg, Color(selected and C.accent or (active == false and C.soft or C.copper), selected and 230 or (active == false and 90 or 210))); nvgStrokeWidth(vg, selected and 2 or 1); nvgStroke(vg)
        Text(cardX + 16, y + 18, (selected and "› " or "") .. title, 14, (selected or active ~= false) and C.paper or C.soft, nil)
        DrawWrappedText(cardX + 16, y + 43, cardW - 32, body or "", 11, C.soft, 14, 2)
    end
    if state.state == "ENTRY" then
        Text(px + 28, py + 62, "潮下入口：选择你准备以什么身份进入镜市。", 13, C.soft, nil)
        for i, item in ipairs(state.entryModes) do card(py + 92 + (i - 1) * 88, tostring(i) .. " · " .. item.title, item.text, true, nil, nil, nil, i == ch01ListIndex) end
        Text(px + 28, buttonY + 22, "↑↓ 高亮，Enter 确认；也可数字键或鼠标", 12, C.soft, nil)
    elseif state.state == "MARKET" then
        Text(px + 28, py + 62, "镜市漫游：先观察摊位，也可以直接前往无号摊。", 13, C.soft, nil)
        for i, item in ipairs(state.marketActions) do card(py + 92 + (i - 1) * 88, tostring(i) .. " · " .. item.title, item.text, true, nil, nil, nil, i == ch01ListIndex) end
        DrawButton(px + 28, buttonY, pw - 56, 40, "前往无号玻璃与三人问询", true, "Enter / Space / 点击", ch01ListIndex == #(state.marketActions or {}) + 1)
    elseif state.state == "QUESTION_POOL" then
        Text(px + 28, py + 62, "你要先问谁？完成的证词会留在卷宗里。", 13, C.soft, nil)
        for i, q in ipairs(state.questions) do
            local status = q.complete and "已收录" or (q.available and "可询问" or "锁定：" .. q.unlockReason)
            card(py + 82 + (i - 1) * 78, tostring(i) .. " · " .. q.speaker .. " · " .. q.title, status, q.available or q.complete, nil, nil, nil, i == ch01ListIndex)
        end
        Text(px + 28, buttonY + 22, "↑↓ 高亮，Enter 确认；也可数字键或鼠标", 12, C.soft, nil)
    elseif state.state == "STATEMENT_PREVIEW" then
        local q = state.pending or {}
        local evidence = q.evidence or {}
        Text(px + 28, py + 68, (q.speaker or "未知") .. " · " .. (q.title or "待确认陈述"), 19, C.accent, nil)
        Text(px + 28, py + 106, "卷宗摘要：" .. (q.summary or "摘要尚未生成。"), 14, C.paper, nil)
        DrawWrappedText(px + 28, py + 148, pw - 56, evidence.key or "证据尚未生成。", 14, C.soft, 22, 3)
        DrawButton(px + 28, buttonY, pw - 56, 40, "收录这条陈述", true, "Enter / Space / 点击")
    elseif state.state == "STATEMENT_PLAYBACK" then
        local q = state.pending or {}
        Text(px + 28, py + 68, (q.speaker or "未知") .. " · 完整证词", 19, C.accent, nil)
        DrawWrappedText(px + 28, py + 112, pw - 56, q.text or "证词文本尚未生成。", 16, C.paper, 26, 9)
        DrawButton(px + 28, buttonY, pw - 56, 40, "证词已读完，收录证据", true, "Enter / Space / 点击")
    elseif state.state == "EVIDENCE_FEEDBACK" then
        local f = state.feedback or {}
        local evidence = f.evidence or {}
        Text(px + 28, py + 70, "卷宗已盖章 · " .. (evidence.title or "待确认证据"), 20, C.copper, nil)
        DrawWrappedText(px + 28, py + 120, pw - 56, (evidence.key or "证据尚未生成。") .. "\n来源角色：" .. (state.pending and state.pending.speaker or "周原"), 15, C.paper, 24, 4)
        if f.unlockReason then Text(px + 28, py + 250, f.unlockReason, 13, C.copper, nil) end
        DrawButton(px + 28, buttonY, pw - 56, 40, "继续调查", true, "Enter / Space / 点击")
    elseif state.state == "RECOLLECTION" then
        Text(px + 28, py + 78, "三人证词已齐。进入一场不退潮的雨，切换 P1/P2/P3 观看位置。", 16, C.paper, nil)
        DrawButton(px + 28, buttonY, pw - 56, 40, "进入余述重建", true, "Enter / Space / 点击")
    elseif state.state == "VIEWPOINT" then
        Text(px + 28, py + 62, "观看位置不是答案；每一处都保存一份感知证据。", 13, C.soft, nil)
        for i, vp in ipairs(state.viewpoints) do
            local done = contains(state.completedViewpoints, vp.id)
            card(py + 92 + (i - 1) * 88, tostring(i) .. " · " .. vp.label .. " · " .. vp.witness, done and "已记录：" .. vp.evidence or vp.text, true, nil, nil, nil, i == ch01ListIndex)
        end
        if state.pendingViewpoint then
            DrawButton(px + 28, buttonY, pw - 56, 40, "扫描当前位置", true, "Enter / Space / 点击", ch01ListIndex == #(state.viewpoints or {}) + 1)
        else
            Text(px + 28, buttonY + 22, "↑↓ 高亮，Enter 确认", 12, C.soft, nil)
        end
    elseif state.state == "RECONSTRUCTION" then
        Text(px + 28, py + 74, "玻璃中的记忆重建", 22, C.copper, nil)
        DrawWrappedText(px + 28, py + 122, pw - 56, "同一场火存在互相冲突、却各自真实的叙述。火灾、回归者与玻璃不能被压成唯一答案。", 16, C.paper, 28, 5)
        DrawButton(px + 28, buttonY, pw - 56, 40, "进入叙述编纂", true, "Enter / Space / 点击")
    elseif state.state == "DRAFT" then
        local layout = DraftLayout()
        Text(px + 28, py + 52, "选择公共叙述骨架与一项删节。1–3 选骨架，4–9 选删节。", 12, C.soft, nil)
        for i, item in ipairs(state.frameworks) do
            local rect = layout.frameworks[i]
            local selected = state.framework == item.id
            card(rect.y, tostring(i) .. " · " .. item.title .. (selected and "  · 已选" or ""),
                selected and ("叙述：" .. item.keep .. "  代价：" .. item.lose) or item.keep,
                true, rect.x, rect.w, rect.h, selected or i == ch01ListIndex)
        end
        Text(px + 28, layout.labelY, "删节细节  ·  4门响 5求救 6姓名 7承诺 8火源 9拥抱", 12, C.paper, nil)
        for i, item in ipairs(state.details) do
            local rect = layout.details[i]
            local selected = state.detail == item.id
            card(rect.y, tostring(i + 3) .. " · " .. item.title .. (selected and "  · 将删去" or ""),
                selected and ("缺口：" .. item.lose) or item.keep,
                true, rect.x, rect.w, rect.h, selected)
        end
        if state.framework and state.detail then
            DrawButton(px + 28, layout.buttonY, pw - 56, 40, "预览定稿", true, "Enter / Space / 点击")
        else
            local missing = (not state.framework and not state.detail) and "仍需选择叙述骨架 / 仍需选择一项删节"
                or (not state.framework and "仍需选择叙述骨架" or "仍需选择一项删节")
            Text(px + 28, layout.buttonY + 16, missing, 12, C.accent, nil)
        end
    elseif state.state == "REVIEW" then
        local f = FindById(state.frameworks, state.framework)
        local d = FindById(state.details, state.detail)
        Text(px + 28, py + 70, "确认前复核", 22, C.copper, nil)
        if not f or not d then
            DrawWrappedText(px + 28, py + 120, pw - 56, "此档案缺少本次定稿，需重新核对。请返回选择叙述骨架与删节。", 15, C.accent, 26, 4)
        else
            DrawWrappedText(px + 28, py + 120, pw - 56, "保存：" .. f.keep .. "\n删去：" .. d.title .. "——" .. d.lose .. "\n影响：闻絮、周原与闻雨；删去的细节将生成 " .. d.tag .. " 债务。", 15, C.paper, 26, 7)
            DrawButton(px + 28, buttonY, pw - 56, 40, "我已阅读，进入明确确认", true, "Enter / Space / 点击")
        end
    elseif state.state == "CONFIRM" then
        Text(px + 28, py + 72, "你正在让一段叙述获得现实资格。", 21, C.paper, nil)
        Text(px + 28, py + 120, "被删去的细节不会消失；它将不再属于任何人。", 15, C.accent, nil)
        DrawButton(px + 28, buttonY, pw - 56, 40, "确认编纂并进入退潮巷", true, "Enter / Space / 点击")
    elseif state.state == "ESCAPE" then
        Text(px + 28, py + 64, "梁未已到场。选择一件证物带出镜市，另外两件会留在潮里。", 14, C.soft, nil)
        for i, item in ipairs(state.carriedEvidenceOptions) do card(py + 92 + (i - 1) * 88, tostring(i) .. " · " .. item.title, item.text, true, nil, nil, nil, i == ch01ListIndex) end
    elseif state.state == "MANIFEST" then
        Text(px + 28, py + 82, "退潮巷中段，墙面水渍凝成一个背对你的轮廓。", 18, C.paper, nil)
        DrawWrappedText(px + 28, py + 136, pw - 56, ch01CaseRunner:manifestationText(), 16, C.accent, 26, 4)
        DrawButton(px + 28, buttonY, pw - 56, 40, "继续上行", true, "Enter / Space / 点击")
    elseif state.state == "AFTERMATH" then
        local result = state.result
        local carriedTitle = result and result.carriedEvidence or state.carriedEvidence
        local echo = result and result.echo
        Text(px + 28, py + 78, "余波：贺枝已看见你带走的东西。林珣留下的路没有消失。", 18, C.paper, nil)
        DrawWrappedText(px + 28, py + 132, pw - 56, (carriedTitle and ("携带证物：" .. carriedTitle) or "携带证物尚未选择，不能结算。") .. "\n" .. (echo or "") .. "\n卷宗已准备好进入下一章。", 15, C.soft, 26, 5)
        if result then DrawButton(px + 28, buttonY, pw - 56, 40, "完成 CH01 余波结算", true, "Enter / Space / 点击") end
    elseif state.state == "COMPLETE" then
        local result = state.result
        if not result or not result.framework or not result.detail or not result.carriedEvidence then
            Text(px + 28, py + 78, "此档案缺少本次定稿，需重新核对", 20, C.accent, nil)
            DrawWrappedText(px + 28, py + 128, pw - 56, "结算尚未生成。主叙述、删节与携证物都必须由你亲自选择，不能用缺省值结案。", 15, C.paper, 26, 5)
        else
            Text(px + 28, py + 78, "CH01 记录状态", 22, C.copper, nil)
            DrawWrappedText(px + 28, py + 128, pw - 56, "主叙述：" .. result.framework.title .. "\n删节：" .. result.detail.title .. "\n携证物：" .. result.carriedEvidence .. "\n第一笔未被记住者债务：" .. result.debt .. "\n即时余响：" .. (result.echo or ""), 15, C.paper, 26, 7)
            DrawButton(px + 28, buttonY, pw - 56, 40, "保存并返回主菜单", true, "Enter / Space / 点击")
        end
    else
        Text(px + 28, py + 78, "当前页无法识别，已停止推进", 20, C.accent, nil)
        DrawWrappedText(px + 28, py + 128, pw - 56, "状态：" .. tostring(state.state) .. "。不会生成章节结果，也不会返回主菜单。", 15, C.paper, 26, 4)
    end
end

HandleCH01CasePointerClick = function(x, y)
    if not ch01CaseRunner then return false end
    local state = ch01CaseRunner:view()
    local px, py, pw, ph = CasePanelRect()
    local function buttonHit() return PointInRect(x, y, px + 28, py + ph - 68, pw - 56, 40) end
    local function listHit(index, startY, step, height)
        local y0 = py + startY + (index - 1) * step
        return PointInRect(x, y, px + 24, y0, pw - 48, height)
    end
    if state.state == "ENTRY" then
        for i = 1, #state.entryModes do if listHit(i, 92, 88, 70) then ch01CaseRunner:chooseEntry(i); return true end end
    elseif state.state == "MARKET" then
        for i = 1, #state.marketActions do if listHit(i, 92, 88, 70) then ch01CaseRunner:inspectMarket(i); return true end end
        if buttonHit() then ch01CaseRunner:enterInquiry(); return true end
    elseif state.state == "QUESTION_POOL" then
        for i, question in ipairs(state.questions) do if question.available and listHit(i, 82, 78, 64) then ch01CaseRunner:selectQuestion(i); return true end end
    elseif state.state == "STATEMENT_PREVIEW" and buttonHit() then ch01CaseRunner:confirmStatement(); return true
    elseif state.state == "STATEMENT_PLAYBACK" and buttonHit() then ch01CaseRunner:continueStatement(); return true
    elseif state.state == "EVIDENCE_FEEDBACK" and buttonHit() then ch01CaseRunner:continueFeedback(); return true
    elseif state.state == "RECOLLECTION" and buttonHit() then ch01CaseRunner:enterViewpoints(); return true
    elseif state.state == "VIEWPOINT" then
        for i = 1, #state.viewpoints do if listHit(i, 92, 88, 70) then ch01CaseRunner:selectViewpoint(i); return true end end
        if state.pendingViewpoint and buttonHit() then ch01CaseRunner:completeViewpoint(); return true end
    elseif state.state == "RECONSTRUCTION" and buttonHit() then ch01CaseRunner:continueReconstruction(); return true
    elseif state.state == "DRAFT" then
        local layout = DraftLayout()
        for i = 1, #state.frameworks do
            local rect = layout.frameworks[i]
            if PointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then ch01CaseRunner:selectDraftFrame(i); return true end
        end
        for i = 1, #state.details do
            local rect = layout.details[i]
            if PointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then ch01CaseRunner:selectDraftDetail(i); return true end
        end
        if PointInRect(x, y, px + 28, layout.buttonY, pw - 56, 40) and state.framework and state.detail then
            ch01CaseRunner:reviewDraft()
            return true
        end
    elseif state.state == "REVIEW" and buttonHit() then ch01CaseRunner:confirmDraftReview(); return true
    elseif state.state == "CONFIRM" and buttonHit() then ch01CaseRunner:commitDraft(); return true
    elseif state.state == "ESCAPE" then
        for i = 1, #state.carriedEvidenceOptions do if listHit(i, 92, 88, 70) then ch01CaseRunner:carryEvidence(i); return true end end
    elseif state.state == "MANIFEST" and buttonHit() then ch01CaseRunner:continueManifest(); return true
    elseif state.state == "AFTERMATH" and buttonHit() then ch01CaseRunner:finishAftermath(); return true
    elseif state.state == "COMPLETE" and buttonHit() then
        if CommitCH01() then menuActive = true; menuIndex = 1 end
        return true
    end
    return false
end

HandleCH01CaseKey = function(key)
    if not ch01CaseRunner then return false end
    local state = ch01CaseRunner:view()
    local confirm = key == KEY_RETURN or key == KEY_SPACE
    local listCount = 0
    if state.state == "ENTRY" then listCount = #(state.entryModes or {})
    elseif state.state == "MARKET" then listCount = #(state.marketActions or {}) + 1
    elseif state.state == "QUESTION_POOL" then listCount = #(state.questions or {})
    elseif state.state == "VIEWPOINT" then listCount = #(state.viewpoints or {}) + (state.pendingViewpoint and 1 or 0)
    elseif state.state == "DRAFT" then listCount = #(state.frameworks or {})
    elseif state.state == "ESCAPE" then listCount = #(state.carriedEvidenceOptions or {})
    end
    if listCount > 0 then
        if ch01ListIndex < 1 or ch01ListIndex > listCount then ch01ListIndex = 1 end
        if key == KEY_UP then ch01ListIndex = ((ch01ListIndex - 2) % listCount) + 1; return true end
        if key == KEY_DOWN then ch01ListIndex = (ch01ListIndex % listCount) + 1; return true end
        if confirm then
            if state.state == "ENTRY" then ch01CaseRunner:chooseEntry(ch01ListIndex)
            elseif state.state == "MARKET" then
                if ch01ListIndex > #(state.marketActions or {}) then ch01CaseRunner:enterInquiry()
                else ch01CaseRunner:inspectMarket(ch01ListIndex) end
            elseif state.state == "QUESTION_POOL" then
                local q = state.questions[ch01ListIndex]
                if q and q.available then ch01CaseRunner:selectQuestion(ch01ListIndex) end
            elseif state.state == "VIEWPOINT" then
                if state.pendingViewpoint and ch01ListIndex > #(state.viewpoints or {}) then ch01CaseRunner:completeViewpoint()
                else ch01CaseRunner:selectViewpoint(ch01ListIndex) end
            elseif state.state == "DRAFT" then ch01CaseRunner:selectDraftFrame(ch01ListIndex)
            elseif state.state == "ESCAPE" then ch01CaseRunner:carryEvidence(ch01ListIndex)
            end
            return true
        end
    end
    if state.state == "ENTRY" then if key >= KEY_1 and key <= KEY_3 then ch01CaseRunner:chooseEntry(key - KEY_1 + 1) end; return true end
    if state.state == "MARKET" then
        if key >= KEY_1 and key <= KEY_3 then ch01CaseRunner:inspectMarket(key - KEY_1 + 1)
        elseif confirm then ch01CaseRunner:enterInquiry() end
        return true
    end
    if state.state == "QUESTION_POOL" then
        if key >= KEY_1 and key <= KEY_4 and state.questions[key - KEY_1 + 1] and state.questions[key - KEY_1 + 1].available then ch01CaseRunner:selectQuestion(key - KEY_1 + 1) end
        return true
    end
    if state.state == "STATEMENT_PREVIEW" and confirm then ch01CaseRunner:confirmStatement(); return true end
    if state.state == "STATEMENT_PLAYBACK" and confirm then ch01CaseRunner:continueStatement(); return true end
    if state.state == "EVIDENCE_FEEDBACK" and confirm then ch01CaseRunner:continueFeedback(); return true end
    if state.state == "RECOLLECTION" and confirm then ch01CaseRunner:enterViewpoints(); return true end
    if state.state == "VIEWPOINT" then
        if key >= KEY_1 and key <= KEY_3 then ch01CaseRunner:selectViewpoint(key - KEY_1 + 1) elseif confirm and state.pendingViewpoint then ch01CaseRunner:completeViewpoint() end
        return true
    end
    if state.state == "RECONSTRUCTION" and confirm then ch01CaseRunner:continueReconstruction(); return true end
    if state.state == "DRAFT" then
        if key >= KEY_1 and key <= KEY_3 then ch01CaseRunner:selectDraftFrame(key - KEY_1 + 1)
        elseif key >= KEY_4 and key <= KEY_9 then ch01CaseRunner:selectDraftDetail(key - KEY_4 + 1)
        elseif confirm then ch01CaseRunner:reviewDraft() end
        return true
    end
    if state.state == "REVIEW" and confirm then ch01CaseRunner:confirmDraftReview(); return true end
    if state.state == "CONFIRM" and confirm then ch01CaseRunner:commitDraft(); return true end
    if state.state == "ESCAPE" then if key >= KEY_1 and key <= KEY_3 then ch01CaseRunner:carryEvidence(key - KEY_1 + 1) end; return true end
    if state.state == "MANIFEST" and confirm then ch01CaseRunner:continueManifest(); return true end
    if state.state == "AFTERMATH" and confirm then ch01CaseRunner:finishAftermath(); return true end
    if state.state == "COMPLETE" and confirm then
        if CommitCH01() then menuActive = true; menuIndex = 1 end
        return true
    end
    return true
end

TryEnterCH02 = function()
    if not ch02CaseRunner then return false end
    local view = ch02CaseRunner:tryEnter()
    if view.blocked then
        saveNotice = view.blockedReason or "CH01 尚未完成，不能进入补夜号。"
        return false
    end
    local snap = ch02CaseRunner:diagnosticSnapshot()
    print("[ch02] node=" .. tostring(snap.node)
        .. " evidence=" .. tostring(snap.carriedEvidence)
        .. " paper=" .. tostring(snap.cluePaper)
        .. " bell=" .. tostring(snap.clueBell)
        .. " entryMask=" .. tostring(snap.entryMask)
        .. " decree=" .. tostring(snap.decree)
        .. " interest=" .. tostring(snap.interestTag)
        .. " custodian=" .. tostring(snap.recordCustodian))
    saveNotice = view.goal
    return true
end

local function PersistCH03Engine()
    if not ch03Engine or not narrativeStore or type(narrativeStore.Set) ~= "function" then return end
    pcall(function() narrativeStore:Set("chapter.ch03.engine_snapshot", ch03Engine:Snapshot()) end)
end

local function CH03StoreProxy(base)
    return setmetatable({
        get = function(_, key)
            if key == "local.ch01.statements" then key = "local.ch03.statements" end
            return base:get(key)
        end,
        set = function(_, key, value)
            if key == "local.ch01.statements" then key = "local.ch03.statements" end
            return base:set(key, value)
        end,
    }, { __index = base })
end

TryEnterCH03 = function(resume)
    if not narrativeStore or not narrativeBus or not narrativeEvaluator then return false end
    local completedResult = narrativeStore:Get("progress.completed_chapters")
    local completed = completedResult and completedResult.ok and completedResult.value or {}
    local hasCH02, hasCH03 = false, false
    for _, chapterId in ipairs(completed) do
        if chapterId == "CH02" then hasCH02 = true end
        if chapterId == "CH03" then hasCH03 = true end
    end
    if hasCH03 and not resume then
        saveNotice = "第三章已完成：归航名单已封卷。"
        return false
    end
    if not hasCH02 and not resume then
        saveNotice = "CH02 尚未完成，归航名单尚未开启。"
        return false
    end
    local okBuild, buildErr = pcall(function()
        local inputReader = CH03InputReader.New(narrativeStore)
        inputReader:ValidateContractInputs()
        ch03Runner = CH03RunnerModule.New(narrativeStore, narrativeBus, inputReader)
        ch03Runner:Start()
        ch03Engine = Cohabitation.New({ host_id = "LIN_CHE", coresident_id = "LINXUN", bus = narrativeBus })
        ch03Engine:OpenContact(true, true)
    end)
    if not okBuild then
        saveNotice = "CH03 初始化失败：" .. tostring(buildErr)
        print("[ch03] init failed: " .. tostring(buildErr))
        return false
    end
    ch03Petitioner = "CENYAO"
    ch03Plan = nil
    ch03Limits = {}
    ch01CaseRunner = nil
    ch02CaseRunner = nil
    evidenceBoardOpen = false
    recollectionOpen = false
    compilationOpen = false
    dialogueError = nil
    local proxy = CH03StoreProxy(narrativeStore)
    dialogueRunner = DialogueRunner.new(proxy, narrativeBus, narrativeEvaluator, ch03Content)
    local okStart, startErr = pcall(function() dialogueRunner:start() end)
    if not okStart then
        saveNotice = "CH03 对话启动失败：" .. tostring(startErr)
        print("[ch03] dialogue start failed: " .. tostring(startErr))
        return false
    end
    dialogueNode = dialogueRunner:current()
    ch03Active = true
    pcall(function() narrativeStore:Set("chapter.ch03.session_active", true) end)
    print("[ch03] entered CH03_RETURN_LIST")
    return true
end

ResumeCH03IfActive = function()
    if not narrativeStore or type(narrativeStore.Get) ~= "function" then return false end
    local flag = narrativeStore:Get("chapter.ch03.session_active")
    if not (flag and flag.ok and flag.value == true) then return false end
    local snap = dialogueRunner and dialogueRunner.snapshot and dialogueRunner:snapshot() or nil
    local engineSnap = narrativeStore:Get("chapter.ch03.engine_snapshot")
    if not TryEnterCH03(true) then return false end
    pcall(function()
        if engineSnap and engineSnap.ok and type(engineSnap.value) == "table" then
            ch03Engine:Restore(engineSnap.value)
        end
        if snap then dialogueRunner:restore(snap) end
        dialogueNode = dialogueRunner:current()
    end)
    saveNotice = "已继续第三章共居会话。"
    print("[ch03] resumed session")
    return true
end

ApplyCH03Cohab = function(payload)
    if not ch03Active or not ch03Engine or type(payload) ~= "table" then return end
    local op = payload.op
    if op == "grant" and payload.permission then
        local okGrant = pcall(function() ch03Engine:GrantPermission(payload.permission) end)
        if okGrant and payload.limited then ch03Limits[payload.permission] = payload.limited end
    elseif op == "deny" and payload.permission then
        pcall(function() ch03Engine:HostRefused() end)
    elseif op == "place" then
        if payload.target == "HOST_ANCHOR" then
            pcall(function() ch03Engine:AdjustHostAnchor(4) end)
        elseif payload.target == "PRESENCE" then
            pcall(function() ch03Engine:AdjustPresence(10) end)
        elseif payload.target == "CUP" then
            pcall(function()
                ch03Engine:AdjustHostAnchor(2)
                ch03Engine:AdjustPresence(5)
            end)
        end
    elseif op == "wall" then
        if payload.mode == "EARLY" then
            pcall(function() ch03Engine:Return({ early = true }) end)
        elseif payload.mode == "FINISH" then
            pcall(function() ch03Engine:Invoke("MEMORY", { forced = true, duration = 9 }) end)
        end
    elseif op == "luo" then
        if payload.value == "COPY" then ch03Petitioner = "LUOFEI" end
        if payload.value == "PLAY" or payload.value == "COPY" then
            pcall(function() ch03Engine:Invoke("MEMORY", { duration = 6 }) end)
        end
    elseif op == "final" and payload.return_mode then
        ch03Plan = payload.return_mode
        pcall(function() ch03Engine:SetReturnMode(payload.return_mode) end)
    elseif op == "plan" and payload.plan then
        ch03Plan = payload.plan
        pcall(function() ch03Engine:SetReturnMode(payload.plan) end)
    end
    PersistCH03Engine()
end

CompleteCH03 = function()
    if not ch03Active or not ch03Runner then return end
    local planMap = {
        RESTORE = { identity = "SINGLE_IDENTITY", policy = "SEALED_ARCHIVE", authority = "WEN_XU" },
        COHABIT = { identity = "COHABITED_IDENTITY", policy = "LIMITED_COHABITATION", authority = "LIN_CHE" },
        CLOSE = { identity = "DEFERRED_IDENTITY", policy = "OPEN_CHANNEL", authority = "COLLECTIVE" },
    }
    local mapping = planMap[ch03Plan or "COHABIT"]
    local okCommit, commitErr = pcall(function()
        ch03Runner:ContactFirstPerson(ch03Petitioner)
        ch03Runner:ReviewOldTaxRecords()
        ch03Runner:RecognizeIdentity(mapping.identity)
        ch03Runner:NegotiateReturnPolicy(mapping.policy, "EXPLICIT")
        ch03Runner:AssignStopAuthority(mapping.authority)
        ch03Runner:CloseCohabitationSession()
        ch03Runner:WrapUp()
    end)
    if not okCommit then
        saveNotice = "CH03 提交失败：" .. tostring(commitErr)
        print("[ch03] commit failed: " .. tostring(commitErr))
        return
    end
    ch03Active = false
    pcall(function() narrativeStore:Set("chapter.ch03.session_active", false) end)
    local okSave = SaveSlot()
    menuActive = true
    menuIndex = 1
    menuNotice = "第三章《归航名单》已封卷。"
    saveNotice = okSave and "第三章完成：身份共居记录已写入归档。" or "第三章完成，但存档失败，请按 F5 手动保存。"
    print("[ch03] complete plan=" .. tostring(ch03Plan) .. " petitioner=" .. tostring(ch03Petitioner))
end

CH02Layout = function(state)
    return CH02Touch.layout(state, view.w, view.h)
end

HitCH02Action = function(x, y, layout)
    return CH02Touch.hit(x, y, layout)
end

ApplyCH02Action = function(action, index)
    CH02Touch.apply(ch02CaseRunner, { saveAndReturn = SaveAndReturnToMenu }, action, index)
end

local function CH02FocusItems(state)
    local items = {}
    local layout = CH02Layout(state)
    for _, rect in ipairs(layout.cards or {}) do
        items[#items + 1] = { action = rect.action, index = rect.index, kind = "card" }
    end
    for _, rect in ipairs(layout.extras or {}) do
        if rect.action ~= "saveReturn" then
            items[#items + 1] = { action = rect.action, index = rect.index, kind = "extra" }
        end
    end
    if #items == 0 then
        for _, rect in ipairs(layout.extras or {}) do
            items[#items + 1] = { action = rect.action, index = rect.index, kind = "extra" }
        end
    end
    return items, layout
end

local function MoveCH02Focus(delta)
    local state = ch02CaseRunner and ch02CaseRunner:view()
    if not state or state.blocked then return end
    local items = CH02FocusItems(state)
    if #items == 0 then return end
    if ch02FocusIndex < 1 or ch02FocusIndex > #items then ch02FocusIndex = 1 end
    ch02FocusIndex = ((ch02FocusIndex - 1 + delta) % #items) + 1
end

local function ConfirmCH02Focus()
    local state = ch02CaseRunner and ch02CaseRunner:view()
    if not state or state.blocked then return false end
    local items = CH02FocusItems(state)
    if #items == 0 then return false end
    if ch02FocusIndex < 1 or ch02FocusIndex > #items then ch02FocusIndex = 1 end
    local item = items[ch02FocusIndex]
    ApplyCH02Action(item.action, item.index)
    return true
end

DrawCH02Case = function()
    if not ch02CaseRunner then return end
    local state = ch02CaseRunner:view()
    if ch02FocusNode ~= state.node then
        ch02FocusNode = state.node
        ch02FocusIndex = 1
    end
    DrawImageBackground("dialogue", nvgRGBA(205, 220, 220, 115))
    nvgBeginPath(vg); nvgRect(vg, 0, 0, view.w, view.h); nvgFillColor(vg, nvgRGBA(3, 10, 15, 132)); nvgFill(vg)
    local layout = CH02Layout(state)
    local px, py, pw, ph = layout.px, layout.py, layout.pw, layout.ph
    nvgBeginPath(vg); nvgRoundedRect(vg, px, py, pw, ph, 8); nvgFillColor(vg, nvgRGBA(9, 18, 24, 242)); nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 160)); nvgStrokeWidth(vg, 1); nvgStroke(vg)
    Text(px + 28, py + 28, "CH02 补夜号 · " .. tostring(state.node or "LOCKED"), 18, C.paper, nil)
    Text(px + 28, py + 52, state.goal or "", 13, C.soft, nil)
    if state.lastError then Text(px + 28, py + 74, state.lastError, 12, C.accent, nil) end
    if state.restoreNotice and state.restoreNotice ~= state.lastError then Text(px + 28, py + 90, state.restoreNotice, 12, C.copper, nil) end
    local focusItems = CH02FocusItems(state)
    if ch02FocusIndex < 1 or ch02FocusIndex > #focusItems then ch02FocusIndex = 1 end
    local focused = focusItems[ch02FocusIndex]
    local function isFocused(rect)
        return focused and rect.action == focused.action and (rect.index or 0) == (focused.index or 0)
    end
    local function card(rect, title, body, selected, active)
        local focusedCard = isFocused(rect)
        nvgBeginPath(vg); nvgRoundedRect(vg, rect.x, rect.y, rect.w, rect.h, 5)
        nvgFillColor(vg, nvgRGBA(16, 31, 38, active == false and 140 or 235)); nvgFill(vg)
        nvgStrokeColor(vg, Color((selected or focusedCard) and C.accent or C.copper, (selected or focusedCard) and 230 or 180))
        nvgStrokeWidth(vg, (selected or focusedCard) and 2 or 1); nvgStroke(vg)
        Text(rect.x + 12, rect.y + 16, (focusedCard and "› " or "") .. title, 13, (selected or focusedCard) and C.accent or C.paper, nil)
        DrawWrappedText(rect.x + 12, rect.y + 36, rect.w - 22, body or "", 11, C.soft, 14, 4)
    end
    local function DrawFocusButton(rect, label, active, hint)
        if not rect then return end
        DrawButton(rect.x, rect.y, rect.w, rect.h, label, active, hint, isFocused(rect))
    end
    if state.blocked then
        Text(px + 28, py + 108, "CH01 尚未完成，不能进入补夜号。", 18, C.accent, nil)
        DrawSaveNotice(); return
    end
    local inherited = state.inherited or {}
    if state.node == "T00" then
        local extra = inherited.freightRecordRetained and "货运单已保留，将服务后续劳工历史，不是本夜门槛。"
            or (inherited.cluePaper and "帆幕上可较早确认林珣笔迹。"
            or (inherited.clueBell and "铜铃只作为后续余述附加节拍，不是名单门槛。"
            or "本夜没有额外继承线索，前厅仍可进入。"))
        DrawWrappedText(px + 28, py + 118, pw - 56, extra, 14, C.paper, 22, 4)
        DrawFocusButton(layout.extras[1], "开始验票", true, "Enter / Space")
    elseif state.node == "T01" then
        for i, item in ipairs(state.entryMasks) do
            card(layout.cards[i], tostring(i) .. " · " .. item.title, "林澈：" .. item.line, false, true)
        end
        Text(px + 28, layout.buttonY + 12, "1 买家  2 监察员  3 运送者。三种身份只改语气，不锁主线。", 12, C.soft, nil)
    elseif state.node == "T01_FEEDBACK" then
        local item = state.selectedEntry or {}
        card(layout.cards[1], "已选 · " .. tostring(item.title), "林澈：" .. tostring(item.line) .. "  验票人：" .. tostring(item.reply), true, true)
        DrawFocusButton(layout.extras[1], "进入拍卖前厅", true, "Enter / Space")
    elseif state.node == "T02" then
        Text(px + 28, py + 88, "中央白帆 · 无梦十七分钟 · 苏枕迎宾。1–7 调查。可选线索不是门槛。", 12, C.copper, nil)
        for i, item in ipairs(state.foyerPoints) do
            card(layout.cards[i], tostring(item.key) .. " · " .. item.title .. (item.done and "  · 已见" or ""), item.body, item.done, true)
        end
        DrawFocusButton(layout.extras[1], "保存并返回主菜单 [M]", true, "M")
    elseif state.node == "T02_CEN" then
        DrawWrappedText(px + 28, py + 88, pw - 56, "岑遥：今晚我只是拍卖品的包装。我想让陌生人别再醒来以后，叫我父亲的名字。", 13, C.paper, 18, 2)
        for i, item in ipairs(state.cenChoices) do
            card(layout.cards[i], tostring(i) .. " · " .. item.title, item.reply, false, true)
        end
    elseif state.node == "T02_READY" then
        local item = state.selectedCen or {}
        DrawWrappedText(px + 28, py + 118, pw - 56, "已选：" .. tostring(item.title) .. "  岑遥：" .. tostring(item.reply) .. "  无正确答案，均可推进。", 14, C.paper, 22, 4)
        DrawFocusButton(layout.extras[1], "进入下舱拍卖厅", true, "Enter / Space")
    elseif state.node == "T03" then
        local beatIndex = math.min(#state.auctionBeats, (state.auctionBeat or 0) + 1)
        local beat = state.auctionBeats[beatIndex] or state.auctionBeats[1]
        DrawWrappedText(px + 28, py + 118, pw - 56, beat, 15, C.paper, 24, 6)
        Text(px + 28, py + 280, "开拍 " .. tostring(beatIndex) .. " / 3。确认后才继续，不能自动略过。", 12, C.soft, nil)
        DrawFocusButton(layout.extras[1], "确认这句竞价", true, "Enter / Space")
    elseif state.node == "T04" then
        for i, item in ipairs(state.claims) do
            card(layout.cards[i], tostring(i) .. " · " .. item.title .. (item.heard and "  · 已听见" or ""), item.line, item.heard, true)
        end
        local tang = state.claims[2] or {}
        local cen = state.claims[3] or {}
        DrawFocusButton(layout.extras[1],
            tang.followupOpen and (tang.followupDone and "已追问生产性休整物" or "4 追问生产性休整物") or "账册未发现，追问关闭",
            tang.followupOpen == true)
        DrawFocusButton(layout.extras[2],
            cen.followupOpen and (cen.followupDone and "已问：数到十七" or "5 数到十七，别怕睡着") or "先听见岑遥",
            cen.followupOpen == true)
        if state.allClaimsHeard then
            DrawFocusButton(layout.extras[3], "触碰睡眠钟", true, "Enter / Space")
            DrawFocusButton(layout.extras[4], "保存并返回主菜单 [M]", true, "M")
        else
            Text(px + 28, layout.buttonY - 18, "节拍尚在争执中。请先亲自听见三方第一主张。", 12, C.accent, nil)
            DrawFocusButton(layout.extras[3], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "T05" then
        DrawWrappedText(px + 28, py + 118, pw - 56,
            "工人：阿佃，灯别关。  岑遥：不要叫他。  洛斐：停顿里有语音编码。  贺枝：你看见的越舒服，越可能不想回来。\n多出一拍不属于原曲的停顿。",
            14, C.paper, 22, 6)
        DrawFocusButton(layout.extras[1], "触碰睡眠钟，进入余述", true, "Enter / Space")
        DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
    elseif state.node == "D0" then
        local catalog = state.sampleCatalog or {}
        local p1, p2, p3, p4 = catalog.P1 or {}, catalog.P2 or {}, catalog.P3 or {}, catalog.P4 or {}
        card(layout.cards[1], "1 · P1 救生圈" .. (state.hasP1 and "  · 已封存" or ""),
            (p1.names or "名单 1–8") .. "。" .. (p1.voice or "魏长坤不是掉海里。"), state.hasP1, true)
        card(layout.cards[2], "2 · P2 工牌盒" .. (state.hasP2 and "  · 已封存" or ""),
            (p2.names or "名单 9–16") .. "。" .. (p2.voice or "别把他们叫意外。"), state.hasP2, true)
        card(layout.cards[3], "3 · P3 信号旗" .. (state.hasP3 and "  · 已封存" or ""),
            (p3.names or "名单 17–24") .. "。" .. (p3.voice or "第十七个是我。别把我算在外面。") .. " 岑佃亦为制度受害者。", state.hasP3, true)
        card(layout.cards[4], "4 · P4 地图筒" .. (state.hasP4 and "  · 已封存" or ""),
            (p4.names or "名单 25–31") .. "。" .. (p4.voice or "名单不能只被记作死亡。要记他们每个人怎么活过。")
                .. (state.clueBeat and "  CLUE_BEAT 已由你写入。" or "  仅成功封存后写入本章 CLUE_BEAT。"),
            state.hasP4, true)
        local phase = state.samplePhase or "靠近"
        local reviewing = phase == "SEALED"
        DrawFocusButton(layout.extras[1],
            reviewing and "回看已封存采样" or ("确认采样 · " .. tostring(phase)), state.sampleTarget ~= nil)
        DrawFocusButton(layout.extras[2],
            reviewing and "已封存，不可重复写入" or "无障碍：确认采样", state.sampleTarget ~= nil and not reviewing)
        if state.hasAllSamples then
            DrawFocusButton(layout.extras[3], "进入双视角", true, "V")
            DrawFocusButton(layout.extras[4], "打开航线预览", true, "P")
            DrawFocusButton(layout.extras[5], "保存并返回主菜单 [M]", true, "M")
        elseif state.hasP1 and state.hasP2 then
            DrawFocusButton(layout.extras[3], "打开航线预览", true, "P")
            DrawFocusButton(layout.extras[4], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[3], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "C6" then
        Text(px + 28, py + 88,
            state.dualViewComplete and "双视角已叠合。三条航线仍可回看；进入裁定台后，选择与确认分两步。" or "只读预览。双视角未叠合前不会写入裁定、删节或保管者。",
            13, state.dualViewComplete and C.copper or C.accent, nil)
        for i, item in ipairs(state.routes) do
            local selected = state.previewRoute == item.id
            card(layout.cards[i], tostring(i) .. " · " .. item.title .. (selected and "  · 仅展开" or ""),
                selected and ("承认：" .. item.keep .. "  代价：" .. item.cost .. "  关系：" .. tostring(item.relationship)) or item.keep,
                selected, true)
        end
        if state.dualViewComplete then
            DrawFocusButton(layout.extras[1], "进入无梦十七分钟裁定台", true, "Enter")
            DrawFocusButton(layout.extras[2], "返回余述", true, "Backspace")
            DrawFocusButton(layout.extras[3], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[1], "返回余述", true, "Backspace")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "T08" then
        Text(px + 28, py + 88, "裁定不会自动写入。先选择一条航线，再明确确认。", 13, C.copper, nil)
        for i, item in ipairs(state.routes) do
            local selected = state.decreeChoice == item.id
            card(layout.cards[i], tostring(i) .. " · " .. item.title .. (selected and "  · 已选待确认" or ""),
                "保留：" .. item.keep .. "  代价：" .. item.cost .. "  关系走向：" .. tostring(item.relationship), selected, not state.decreeConfirmed)
        end
        if state.decreeConfirmed then
            DrawWrappedText(px + 28, py + 300, pw - 56,
                "裁定已确认：" .. tostring(state.decree) .. "。潮息标签：" .. tostring(state.interestTag)
                    .. "。下一步：选择录音保管者。确认前不写入保管者、章节完成或 CH03。",
                13, C.paper, 18, 3)
            DrawFocusButton(layout.extras[1], "进入录音去处", true, "Enter")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        elseif state.decreeChoice then
            local chosen = nil
            for _, item in ipairs(state.routes) do if item.id == state.decreeChoice then chosen = item end end
            DrawWrappedText(px + 28, py + 300, pw - 56,
                "影响预览：" .. tostring(chosen and chosen.keep) .. "  关系：" .. tostring(chosen and chosen.relationship)
                    .. "。确认后才写入裁定与潮息标签。",
                13, C.paper, 18, 3)
            DrawFocusButton(layout.extras[1], "确认此裁定", true, "Enter / Space")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[1], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "T09" then
        Text(px + 28, py + 88, "录音去处。选择洛斐、岑遥或盛鹭；确认前保管者不写入。", 13, C.copper, nil)
        for i, item in ipairs(state.custodians or {}) do
            local selected = state.custodianChoice == item.id
            card(layout.cards[i], tostring(i) .. " · " .. item.title .. (selected and (state.custodianConfirmed and "  · 已确认" or "  · 已选待确认") or ""),
                (item.summary or item.body) .. "  " .. tostring(item.hint), selected, not state.custodianConfirmed or selected)
        end
        if state.custodianConfirmed then
            DrawWrappedText(px + 28, py + 300, pw - 56, tostring(state.deliverySummary) .. "  可进入归航名单。", 13, C.paper, 18, 3)
            DrawFocusButton(layout.extras[1], "进入归航名单", true, "Enter")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        elseif state.custodianChoice then
            DrawWrappedText(px + 28, py + 300, pw - 56, "交付摘要：" .. tostring(state.deliverySummary) .. "  确认后才写入保管者。", 13, C.paper, 18, 3)
            DrawFocusButton(layout.extras[1], "确认此保管者", true, "Enter / Space")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[1], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "T10" then
        Text(px + 28, py + 88, "归航名单。确认后才会写入关系姿态、章节完成与 CH03 解锁。", 13, C.copper, nil)
        local names = table.concat(state.returnList or {}, "  ·  ")
        DrawWrappedText(px + 28, py + 118, pw - 56, names, 12, C.paper, 16, 8)
        if state.chapterComplete then
            local hint = state.ch03EntryHint or {}
            DrawWrappedText(px + 28, py + 270, pw - 56,
                "CH02 已完成。CH03 已解锁：" .. tostring(hint.destination)
                    .. "。接触方式：" .. tostring(hint.first_contact)
                    .. "。不会自动进入 CH03，也不写 chapter.ch03.*。",
                13, C.paper, 18, 3)
            DrawFocusButton(layout.extras[1], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[1], "确认归航名单", true, "Enter / Space")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        end
    elseif state.node == "T07" then
        local yao = (state.dualViews and state.dualViews[1]) or {}
        local dian = (state.dualViews and state.dualViews[2]) or {}
        card(layout.cards[1], "1 · 岑遥位置" .. (state.viewedYao and "  · 已看" or ""),
            (yao.line or "十七下以后，什么都不用怕。") .. "  她只听见父亲哼拍，无梦是她真实的安全经验。",
            state.viewedYao, true)
        card(layout.cards[2], "2 · 岑佃位置" .. (state.viewedDian and "  · 已看" or ""),
            (dian.line or "十七下以后，你要记得怕。怕到还愿意醒来。") .. "  他把工牌名单藏进拍子。",
            state.viewedDian, true)
        DrawWrappedText(px + 28, py + 278, pw - 56,
            state.dualViewComplete
                and "林澈：同一句话，被他说给两个人听。  洛斐：他把一句话拆成两句，让一个人能睡着，让另一个人能把名字带出去。"
                or "两句必须分别查看。叠合不会自动完成，也不进入裁定。",
            13, C.paper, 18, 3)
        if state.dualViewComplete then
            DrawFocusButton(layout.extras[1], "进入无梦十七分钟裁定台", true, "Enter")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        elseif state.bothViewsSeen then
            DrawFocusButton(layout.extras[1],
                "叠合两句", true, "Enter / Space")
            DrawFocusButton(layout.extras[2], "保存并返回主菜单 [M]", true, "M")
        else
            DrawFocusButton(layout.extras[1], "保存并返回主菜单 [M]", true, "M")
        end
    end
    local snap = state.diagnostic or {}
    DrawWrappedText(px + 28, py + ph - 108,
        pw - 56,
        "诊断 node=" .. tostring(snap.node)
            .. " mask=" .. tostring(snap.entryMask)
            .. " q=" .. tostring(snap.qMask)
            .. " sample=" .. tostring(snap.sampleMask)
            .. " dual=" .. tostring(snap.dualViewComplete)
            .. " beat=" .. tostring(snap.clueBeat)
            .. " decree=" .. tostring(snap.decree)
            .. " interest=" .. tostring(snap.interestTag)
            .. " custodian=" .. tostring(snap.recordCustodian),
        11, C.soft, 16, 4)
    DrawSaveNotice()
end

HandleCH02CasePointerClick = function(x, y)
    if not ch02CaseRunner then return false end
    local state = ch02CaseRunner:view()
    if state.blocked then return false end
    local hit = HitCH02Action(x, y, CH02Layout(state))
    if hit then ApplyCH02Action(hit.action, hit.index); return true end
    return false
end

HandleCH02CaseKey = function(key)
    if not ch02CaseRunner then return false end
    if key == KEY_F5 then SaveSlot(); return true end
    if key == KEY_M then SaveAndReturnToMenu(); return true end
    local state = ch02CaseRunner:view()
    if state.blocked then return true end
    if key == KEY_UP then MoveCH02Focus(-1); return true end
    if key == KEY_DOWN then MoveCH02Focus(1); return true end
    local confirm = key == KEY_RETURN or key == KEY_SPACE
    if confirm then
        ConfirmCH02Focus()
        return true
    end
    if state.node == "T00" and confirm then ApplyCH02Action("ticket")
    elseif state.node == "T01" and key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("entry", key - KEY_1 + 1)
    elseif state.node == "T01_FEEDBACK" and confirm then ApplyCH02Action("foyer")
    elseif state.node == "T02" and key >= KEY_1 and key <= KEY_7 then ApplyCH02Action("foyerPoint", key - KEY_1 + 1)
    elseif state.node == "T02_CEN" and key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("cen", key - KEY_1 + 1)
    elseif state.node == "T02_READY" and confirm then ApplyCH02Action("auction")
    elseif state.node == "T03" and confirm then ApplyCH02Action("auctionBeat")
    elseif state.node == "T04" then
        if key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("claim", key - KEY_1 + 1)
        elseif key == KEY_4 then ApplyCH02Action("tangFollow")
        elseif key == KEY_5 then ApplyCH02Action("cenFollow")
        elseif confirm then ApplyCH02Action("clock") end
    elseif state.node == "T05" and confirm then ApplyCH02Action("clock")
    elseif state.node == "D0" then
        if key == KEY_1 then ApplyCH02Action("sample", 1)
        elseif key == KEY_2 then ApplyCH02Action("sample", 2)
        elseif key == KEY_3 then ApplyCH02Action("sample", 3)
        elseif key == KEY_4 then ApplyCH02Action("sample", 4)
        elseif key == KEY_A then ApplyCH02Action("sampleAuto")
        elseif key == KEY_V and state.hasAllSamples then ApplyCH02Action("dual")
        elseif key == KEY_P and state.hasP1 and state.hasP2 then ApplyCH02Action("preview")
        elseif confirm then
            if state.hasAllSamples and not state.sampleTarget then ApplyCH02Action("dual")
            else ApplyCH02Action("sampleAdvance") end
        end
    elseif state.node == "C6" then
        if key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("route", key - KEY_1 + 1)
        elseif key == KEY_BACKSPACE then ApplyCH02Action("leavePreview")
        elseif confirm and state.dualViewComplete then ApplyCH02Action("decree")
        end
    elseif state.node == "T08" then
        if key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("decreeChoice", key - KEY_1 + 1)
        elseif confirm and state.decreeConfirmed then ApplyCH02Action("custodian")
        elseif confirm and state.decreeChoice and not state.decreeConfirmed then ApplyCH02Action("decreeConfirm")
        end
    elseif state.node == "T09" then
        if key >= KEY_1 and key <= KEY_3 then ApplyCH02Action("custodianChoice", key - KEY_1 + 1)
        elseif confirm and state.custodianConfirmed then ApplyCH02Action("returnList")
        elseif confirm and state.custodianChoice and not state.custodianConfirmed then ApplyCH02Action("custodianConfirm")
        end
    elseif state.node == "T10" then
        if confirm and not state.chapterComplete then ApplyCH02Action("returnConfirm")
        end
    elseif state.node == "T07" then
        if key == KEY_1 then ApplyCH02Action("viewDual", 1)
        elseif key == KEY_2 then ApplyCH02Action("viewDual", 2)
        elseif confirm then
            if state.dualViewComplete then ApplyCH02Action("decree") else ApplyCH02Action("overlap") end
        end
    end
    return true
end

local function DrawCH03HUD()
    if not ch03Active or not ch03Engine then return end
    local snap = ch03Engine:Snapshot()
    local hx, hy = view.w - 296, 92
    nvgBeginPath(vg)
    nvgRoundedRect(vg, hx, hy, 268, 150, 6)
    nvgFillColor(vg, nvgRGBA(9, 18, 24, 225))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 170))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(hx + 14, hy + 18, "身份共居 · 张力监控", 12, C.accent, nil)
    local band = Cohabitation.TensionBand(snap.tension)
    Text(hx + 14, hy + 40, string.format("张力 %d/100 · %s", snap.tension, band), 11, C.paper, nil)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, hx + 14, hy + 52, 240, 8, 3)
    nvgFillColor(vg, nvgRGBA(30, 44, 52, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, hx + 14, hy + 52, math.max(2, 240 * snap.tension / 100), 8, 3)
    if snap.tension >= 90 then
        nvgFillColor(vg, Color(C.accent))
    elseif snap.tension >= 50 then
        nvgFillColor(vg, nvgRGBA(214, 158, 70, 255))
    else
        nvgFillColor(vg, nvgRGBA(96, 170, 130, 255))
    end
    nvgFill(vg)
    local permParts = {}
    for _, kind in ipairs({ "VOICE", "ACTION", "MEMORY" }) do
        local mark = (snap.consent[kind] and "[开]" or "[锁]") .. kind
        if ch03Limits[kind] then mark = mark .. "·限" end
        permParts[#permParts + 1] = mark
    end
    Text(hx + 14, hy + 78, table.concat(permParts, " "), 11, C.soft, nil)
    Text(hx + 14, hy + 100, string.format("锚定 %d · 在场 %d · 债务 %d · 信任 %d",
        snap.host_anchor, snap.presence, snap.debt, snap.trust), 11, C.soft, nil)
    local breachMark = snap.breached and " · 已越界" or ""
    Text(hx + 14, hy + 122, string.format("归还模式 %s · 强制 %d%s",
        tostring(snap.return_mode or "未定"), snap.forced_use_count, breachMark),
        11, snap.breached and C.accent or C.soft, nil)
end

local function DrawDialogue()
    if not dialogueNode then return end
    DrawImageBackground("dialogue", nvgRGBA(205, 220, 220, 115))
    -- FR-14：cine 运镜节点专属 UI（不画 speaker / question / choice）——顶部进度条 + 居中标题/副文案 + 右下角跳过按钮
    if dialogueNode.type == "cine" then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, view.w, view.h)
        nvgFillColor(vg, nvgRGBA(2, 6, 10, 168))
        nvgFill(vg)
        -- 顶部进度条
        local pad = 28
        local barX, barY, barW, barH = pad, 24, view.w - pad * 2, 4
        nvgBeginPath(vg)
        nvgRoundedRect(vg, barX, barY, barW, barH, 2)
        nvgFillColor(vg, nvgRGBA(120, 140, 150, 80))
        nvgFill(vg)
        local progress = 0
        if cinePlaying_ then
            progress = math.max(0, math.min(1, (time - cinePlaying_.start) / math.max(0.0001, cinePlaying_.dur)))
        end
        nvgBeginPath(vg)
        nvgRoundedRect(vg, barX, barY, barW * progress, barH, 2)
        nvgFillColor(vg, Color(C.tide, 230))
        nvgFill(vg)
        local title = cinePlaying_ and cinePlaying_.title or "运镜片段"
        local caption = cinePlaying_ and cinePlaying_.caption
        TextCenter(view.w / 2, view.h / 2 - 10, title, 20, C.paper, nil)
        if caption then TextCenter(view.w / 2, view.h / 2 + 24, caption, 13, C.soft, nil) end
        Text(barX, barY + barH + 10, "相机运镜中（FR-14 · 仅接入节点类型，机位 rig 序列由内容节点补充后生效）", 11, C.soft, nil)
        Text(barX + barW - 140, barY + barH + 10, string.format("%02d / %02ds", math.ceil(progress * (cinePlaying_ and cinePlaying_.dur or 0)), cinePlaying_ and cinePlaying_.dur or 0), 11, C.tide, nil)
        -- 右下跳过按钮：点按 = AdvanceDialogue(KEY_1)，与自然结束完全同路径（NFR-13 零状态差）
        local skipW, skipH = 120, 36
        local skipX, skipY = view.w - skipW - pad, view.h - skipH - pad
        -- 记录按钮热区供点击检测（单对话一帧一次即可）
        _cineSkipBtn_ = { x = skipX, y = skipY, w = skipW, h = skipH }
        nvgBeginPath(vg)
        nvgRoundedRect(vg, skipX, skipY, skipW, skipH, 6)
        nvgFillColor(vg, nvgRGBA(9, 18, 24, 225))
        nvgFill(vg)
        nvgStrokeColor(vg, Color(C.tide, 200))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
        TextCenter(skipX + skipW / 2, skipY + skipH / 2 - 1, "跳过 (Enter)", 13, C.accent, nil)
        return
    end
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillColor(vg, nvgRGBA(3, 10, 15, 118))
    nvgFill(vg)
    local panelX, panelY = 28, view.h - 196
    local panelW, panelH = view.w - 56, 168
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX, panelY, panelW, panelH, 8)
    nvgFillColor(vg, nvgRGBA(9, 18, 24, 235))
    nvgFill(vg)
    nvgStrokeColor(vg, Color(C.tide, 180))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(panelX + 18, panelY + 22, dialogueNode.speaker or "林澈", 16, C.accent, nil)
    Text(panelX + 18, panelY + 52, dialogueNode.text or dialogueNode.ask or "", 15, C.paper, nil)
    if dialogueNode.type == "question" then
        Text(panelX + 18, panelY + 92, "选择一份卷宗交叉问询", 12, C.soft, nil)
        local choices = dialogueRunner:questionChoices()
        for index, choice in ipairs(choices) do
            local bx = panelX + 18 + (index - 1) * ((panelW - 54) / 4)
            local bw = (panelW - 66) / 4
            local label = tostring(index) .. " · " .. choice.speaker
            if not choice.available then label = label .. "（线索不足）" end
            DrawButton(bx, panelY + 106, bw, 46, label, choice.available, choice.available and "询问" or "锁定")
            Text(bx + 14, panelY + 146, choice.text, 10, choice.available and C.soft or C.accent, nil)
        end
    elseif dialogueNode.type == "choice" then
        DrawButton(panelX + 18, panelY + 106, panelW - 36, 40, "确认这条陈述", true, "点击")
    elseif dialogueRunner:isFinished() then
        Text(panelX + 18, panelY + 112, "对话已完成", 13, C.tide, nil)
    else
        Text(panelX + 18, panelY + 112, "按 1–4 继续", 13, C.soft, nil)
    end
    if dialogueError then Text(panelX + 18, panelY + 140, "契约校验：" .. dialogueError, 11, C.accent, nil) end
    if ch03Active then DrawCH03HUD() end
end

function Start()
    SampleStart()
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true
    Refresh()
    vg = nvgCreate(1)
    if not vg then print("ERROR: NanoVG unavailable") return end
    fontId = nvgCreateFont(vg, "notosans", "Fonts/NotoSansSC-Black.ttf")
    -- 注入 NanoVG 上下文给 explorer3d（点按热区文字测量用）
    if Explorer3D.SetNvgContext then Explorer3D.SetNvgContext(vg) end
    for key, path in pairs(backgroundAssets) do
        local image = nvgCreateImage(vg, path, 0)
        imageHandles[key] = image
        if not image or image <= 0 then
            print("WARN: background asset unavailable: " .. path)
        end
    end
    if fontId == -1 then print("WARN: font not loaded") end
    RestoreGraphicsMode()
    ParallaxBG.Ensure(vg)
    ParallaxBG.SetEnabled(ParallaxActive())
    Panorama.SetEnabled(ParallaxActive())
    Explorer3D.SetEnabled(ParallaxActive())
    Recollection3D.SetEnabled(ParallaxActive())
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("KeyUp", "HandleKeyUp")
    SubscribeToEvent("MouseButtonDown", "HandleMouseButtonDown")
    SubscribeToEvent("MouseMove", "HandleMouseMove")
    SubscribeToEvent("TouchBegin", "HandleTouchBegin")
    SubscribeToEvent("TouchMove", "HandleTouchMove")
    SubscribeToEvent("ScreenMode", "HandleScreenMode")
    print("《遗忘税》入口启动：1–4 对话，Tab 证据板，R 进入余述")
    print("[parallax] 桌面端：鼠标移动 / 方向键按住 → 视差；手机端：双指滑动 → 视差")
end

function Stop()
    panoramaOpen = false
    Panorama.Leave()
    ParallaxBG.Shutdown(vg)
    for key, image in pairs(imageHandles) do
        if image and image > 0 then nvgDeleteImage(vg, image) end
        imageHandles[key] = nil
    end
    if Explorer3D.SetNvgContext then Explorer3D.SetNvgContext(nil) end
    if vg then nvgDelete(vg) vg = nil end
end

function HandleScreenMode() Refresh() end

function HandleMouseMove(eventType, data)
    local x = data["X"]:GetInt() / view.dpr
    local y = data["Y"]:GetInt() / view.dpr
    ParallaxBG.UpdatePointer(view, x, y)
end

function HandleMouseButtonDown(eventType, data)
    if data["Button"]:GetInt() ~= MOUSEB_LEFT then return end
    local x = data["X"]:GetInt() / view.dpr
    local y = data["Y"]:GetInt() / view.dpr
    HandlePointerClick(x, y)
end

function HandleTouchBegin(eventType, data)
    local tid = data["TouchID"]:GetInt()
    local x = data["X"]:GetInt() / view.dpr
    local y = data["Y"]:GetInt() / view.dpr
    touchPointers[tid] = { x = x, y = y }
    -- 单指视为点击推进
    local n = 0
    for _ in pairs(touchPointers) do n = n + 1 end
    if n <= 1 then HandlePointerClick(x, y) end
end

function HandleTouchMove(eventType, data)
    local tid = data["TouchID"]:GetInt()
    local x = data["X"]:GetInt() / view.dpr
    local y = data["Y"]:GetInt() / view.dpr
    touchPointers[tid] = { x = x, y = y }
    -- 单指：当指针视差驱动
    local ids = {}
    for k in pairs(touchPointers) do ids[#ids + 1] = k end
    if #ids == 1 then
        ParallaxBG.UpdatePointer(view, x, y)
    end
end

function HandleKeyUp(eventType, data)
    local key = data["Key"]:GetInt()
    -- FR-15 视差方向键模拟：松开停止倾斜
    if key == KEY_LEFT  then keyTilt.l = false end
    if key == KEY_RIGHT then keyTilt.r = false end
    if key == KEY_UP    then keyTilt.u = false end
    if key == KEY_DOWN  then keyTilt.d = false end
end

function HandleUpdate(eventType, data)
    local dt = data["TimeStep"]:GetFloat()
    time = time + dt
    -- FR-15 add-on：驱动对话背景视差
    -- 优先级：1) 设备真实陀螺仪/加速度计（手机真机）
    --         2) 触摸双指分离偏移（手机无陀螺仪时）
    --         3) 键盘方向键按住（桌面 PC 无传感器）
    --         4) 鼠标/单指指针（兜底，既有 PRD 行为）
    if ParallaxActive() then
        local tiltX, tiltY = 0, 0
        local got = false

        -- ===== 1) 设备传感器：UrhoX input acceleration / gyroscope =====
        if (not got) and input then
            pcall(function()
                local a = input:GetAcceleration()
                if a and type(a.x) == "number" then
                    tiltX = a.x; tiltY = a.y; got = true
                end
            end)
        end
        if (not got) and input then
            pcall(function()
                local a = input.acceleration
                if a and type(a.x) == "number" then
                    tiltX = a.x; tiltY = a.y; got = true
                end
            end)
        end
        if (not got) and input then
            pcall(function()
                local g = input:GetGyroscope()
                if g and type(g.x) == "number" then
                    local gx = g.x; local gy = g.y
                    if gy >  1 then gy =  1 elseif gy < -1 then gy = -1 end
                    if gx >  1 then gx =  1 elseif gx < -1 then gx = -1 end
                    tiltX = gy * 0.5; tiltY = -gx * 0.5; got = true
                end
            end)
        end

        -- ===== 2) 触摸双指模拟（手机端）：两指中心差 / 半屏宽 归一化到 -1..1 =====
        if not got then
            local ids = {}
            for k in pairs(touchPointers) do ids[#ids + 1] = k end
            if #ids >= 2 then
                local p1 = touchPointers[ids[1]]
                local p2 = touchPointers[ids[2]]
                local cx = (p1.x + p2.x) * 0.5
                local cy = (p1.y + p2.y) * 0.5
                if view.w > 0 then tiltX = (cx / view.w - 0.5) * 2 end
                if view.h > 0 then tiltY = (cy / view.h - 0.5) * 2 end
                got = true
            end
        end

        -- ===== 3) 键盘方向键按住（PC 桌面无传感器）：持续按 = 持续倾斜到边界 =====
        if not got then
            local kx = 0; local ky = 0
            if keyTilt.l then kx = kx - 1 end
            if keyTilt.r then kx = kx + 1 end
            if keyTilt.u then ky = ky - 1 end
            if keyTilt.d then ky = ky + 1 end
            if kx ~= 0 or ky ~= 0 then
                tiltX = kx; tiltY = ky; got = true
            end
        end

        if got and (math.abs(tiltX) > 0.01 or math.abs(tiltY) > 0.01) then
            ParallaxBG.UpdateMotion(view, tiltX, tiltY)
        end
    end
    ParallaxBG.Step(dt)
    -- FR-12 video transition：帧更新 + 兜底超时
    if videoTransitionOpen and VideoTransition.IsOpen() then
        VideoTransition.Step(dt)
    end
    if panoramaOpen then Panorama.Step(dt) end
    if Explorer3D.IsActiveNow() then
        Explorer3D.Update(dt)
        local pInt = Explorer3D.TakePendingInteraction()
        if pInt and pInt.type == "npc" then
            EnterHubNPCDialogue(pInt.id)
        elseif pInt and pInt.type == "task" then
            saveNotice = "（T2 原型）到达任务点，后续接入 FR-19"
        end
    end
    if Recollection3D.IsActiveNow() then
        Recollection3D.SetStability(72)
        Recollection3D.Update(dt)
    end
    -- FR-14 脚本运镜：若当前对话节点是 cine，则启动/推进播放；时间到则自动 advance（与用户点"跳过"同一 advance 路径，NFR-13 零状态差）
    if dialogueRunner and dialogueNode and dialogueNode.type == "cine" then
        local expectedId = dialogueRunner.nodeId  -- runner.nodeId 是当前停留节点（advance() 还没调）
        if not cinePlaying_ or cinePlaying_.nodeId ~= expectedId then
            local dur = math.max(0, math.min(20, tonumber(dialogueNode.totalSeconds) or 0))
            if dur <= 0 then dur = 6 end -- 总 PRD：没写默认 6s
            -- 累计单章 90s：超了只 print 警告（不卡剧情，不改变叙事）
            if cineAccum_ + dur > 90 then
                print("[cine] WARN current chapter total cine seconds exceed 90s; UI keeps showing but content review is recommended.")
            end
            cinePlaying_ = {
                nodeId = expectedId,
                start  = time,
                dur    = dur,
                seq    = dialogueNode.sequence,   -- rig 列表；当前 T3 无 rig 实际播放时仅展示进度条 + 文案
                title  = dialogueNode.title or dialogueNode.text or "运镜片段",
                caption= dialogueNode.caption,
            }
            cineAccum_ = cineAccum_ + dur
            print("[cine] start node=" .. tostring(expectedId) .. " dur=" .. dur .. "s")
        else
            local elapsed = time - cinePlaying_.start
            if elapsed >= cinePlaying_.dur then
                -- 运镜自然结束 → 调用 AdvanceDialogue 推进到下一个节点
                cinePlaying_ = nil
                AdvanceDialogue(KEY_1)
            end
        end
    else
        -- 离开 cine 节点或对话结束，清空播放状态
        cinePlaying_ = nil
    end
end

function HandleKeyDown(eventType, data)
    local isRepeat = false
    local okRepeat, repeatValue = pcall(function() return data:GetBool("Repeat") end)
    if okRepeat then
        isRepeat = repeatValue == true
    else
        local field = data["Repeat"]
        if field and field.GetBool then isRepeat = field:GetBool() == true end
    end
    if isRepeat then return end
    local key = data["Key"]:GetInt()

    -- T2 FR-18 枢纽对话优先接管线：对话进行中 → 直接走 AdvanceDialogue 分支
    if hubDialogueActive then
        if dialogueRunner and dialogueRunner:isFinished() then
            -- 对话自然结束 → 还原旧 runner + 回到枢纽探索
            ExitHubDialogueBackToExplorer()
            return
        end
        if key == KEY_ESCAPE then
            ExitHubDialogueBackToExplorer()
            return
        end
        if key == KEY_1 or key == KEY_2 or key == KEY_3 or key == KEY_4 or key == KEY_RETURN or key == KEY_SPACE then
            -- question/choice 必须按 1-4；line 按 1/Enter/Space 推进
            if dialogueNode and dialogueNode.type == "line" then
                AdvanceDialogue(KEY_1)
            elseif dialogueNode and dialogueNode.type == "question" and key >= KEY_1 and key <= KEY_4 then
                AdvanceDialogue(key)
            elseif dialogueNode and dialogueNode.type == "choice" and (key == KEY_RETURN or key == KEY_SPACE or key == KEY_1) then
                AdvanceDialogue(KEY_1)
            end
            -- 前进后若 finished 立即回枢纽
            if dialogueRunner and dialogueRunner:isFinished() then ExitHubDialogueBackToExplorer() end
            return
        end
        return
    end

    -- T2 枢纽探索优先接管：ESC 返回主菜单，Enter 对 NPC 直接进入 FR-18 对话
    if Explorer3D.IsActiveNow() then
        if key == KEY_ESCAPE then
            Explorer3D.Leave()
            menuActive = true
            menuIndex = 1
        elseif key == KEY_RETURN or key == KEY_SPACE then
            local target, ttype = Explorer3D.FindNearbyInteractable()
            if target then
                if ttype == "npc" then
                    -- FR-18 正式接入：进入 NPC 对话栈
                    EnterHubNPCDialogue(target.id)
                else
                    saveNotice = "（T2 原型）到达任务点：" .. target.label
                        .. "，任务逻辑按 PRD FR-19 后续接入"
                end
            else
                saveNotice = "（T2 原型）附近没有可交互目标，先走近 NPC 名牌或★任务点"
            end
        end
        return
    end

    -- FR-12 video transition：ESC / 回车 / 空格 跳过，跳过后由 onFinish 回调把 videoTransitionOpen 置 false
    if videoTransitionOpen and VideoTransition.IsOpen() then
        if key == KEY_ESCAPE or key == KEY_RETURN or key == KEY_SPACE then
            VideoTransition.Skip()
            videoTransitionOpen = false
        end
        return
    end

    if panoramaOpen and Panorama.IsOpen() then
        local nodes = Panorama.ProjectNodes(view.dpr)
        if key == KEY_ESCAPE or key == KEY_RETURN or key == KEY_SPACE then
            Panorama.Leave()
            panoramaOpen = false
        elseif key == KEY_LEFT or key == KEY_RIGHT then
            local delta = key == KEY_LEFT and -1 or 1
            local current = 0
            for _, node in ipairs(nodes) do
                if node.selected then current = node.index end
            end
            if #nodes > 0 then
                Panorama.SelectChapter(nodes[((current - 1 + delta) % #nodes) + 1])
            end
        end
        return
    end
    if menuActive then
        if key == KEY_UP then MoveMenu(-1)
        elseif key == KEY_DOWN then MoveMenu(1)
        elseif key == KEY_RETURN or key == KEY_SPACE then MenuOpenSession(menuIndex)
        elseif key == KEY_ESCAPE then engine:Exit() end
        return
    end
    if key == KEY_F5 then
        SaveSlot()
        return
    end
    if key == KEY_F9 then
        ContinueRecord()
        return
    end
    if key == KEY_ESCAPE and ch02CaseRunner and ch02CaseRunner:view().started and not menuActive then
        return
    end
    if key == KEY_ESCAPE and ch01CaseRunner and not menuActive then
        return
    end
    if key == KEY_ESCAPE and not menuActive and not compilationOpen and not recollectionOpen and not evidenceBoardOpen then
        menuActive = true
        menuIndex = 1
        menuNotice = nil
        return
    end
    if key == KEY_ESCAPE and saveNotice then
        saveNotice = nil
        return
    end
    if ch02CaseRunner and ch02CaseRunner:view().started and HandleCH02CaseKey(key) then return end
    if ch01CaseRunner and HandleCH01CaseKey(key) then return end
    if compilationOpen then
        if key == KEY_1 or key == KEY_2 or key == KEY_3 then SelectCompilationFramework(key - KEY_1 + 1)
        elseif key == KEY_LEFT then SelectCompilationDetail(-1)
        elseif key == KEY_RIGHT then SelectCompilationDetail(1)
        elseif key == KEY_SPACE then LockCompilationDetail()
        elseif key == KEY_RETURN then if compilationRunner:canArchive() then CommitCH01() end
        elseif key == KEY_ESCAPE then ExitCompilation() end
        return
    end
    if recollectionOpen then
        if key == KEY_Q then SwitchRecollection(-1)
        elseif key == KEY_E then SwitchRecollection(1)
        elseif key == KEY_F then ObserveRecollection()
        elseif key == KEY_ESCAPE then ExitRecollection() end
        return
    end
    if key == KEY_R then
        EnterRecollection()
        return
    end
    if key == KEY_C then
        EnterCompilation()
        return
    end
    if key == KEY_TAB then
        evidenceBoardOpen = not evidenceBoardOpen
        evidenceNotice = nil
        return
    end
    if evidenceBoardOpen then
        if key == KEY_LEFT then MoveHotspot(-1)
        elseif key == KEY_RIGHT then MoveHotspot(1)
        elseif key == KEY_SPACE then InteractHotspot()
        elseif key == KEY_ESCAPE then evidenceBoardOpen = false; evidenceNotice = nil end
        return
    end
    if dialogueNode and dialogueNode.type == "cine" then
        -- FR-14 运镜期间：Enter/Space/1~4 都 = 跳过；与自然结束调用同一条 AdvanceDialogue(KEY_1)，NFR-13 零状态差
        if key == KEY_RETURN or key == KEY_SPACE
            or key == KEY_1 or key == KEY_2 or key == KEY_3 or key == KEY_4 then
            cinePlaying_ = nil -- 清播放态避免重复 advance
            AdvanceDialogue(KEY_1)
        end
        return
    end
    if key == KEY_1 or key == KEY_2 or key == KEY_3 or key == KEY_4 then AdvanceDialogue(key) end

    -- T2 开发快捷键：主菜单状态下 Ctrl+Shift+E → 进入「灯下栈桥」3D 枢纽原型
    -- 为了"默认完全不干扰正式游戏"，只在 menuActive（未进入章节运行时）下触发，
    -- 并且 graphicsMode=="off" 时 Explorer3D.SetEnabled=false，会被自动拒绝（见 EnterDevHub）。
    if menuActive and key == KEY_E then
        local ctrlDown = input:GetKeyDown(KEY_LCTRL) or input:GetKeyDown(KEY_RCTRL)
        local shiftDown = input:GetKeyDown(KEY_LSHIFT) or input:GetKeyDown(KEY_RSHIFT)
        if ctrlDown and shiftDown then
            local ok = Explorer3D.EnterDevHub()
            if ok then
                menuActive = false
                menuNotice = nil
                saveNotice = "（T2 原型）已进入灯下栈桥 3D 枢纽，ESC 回主菜单"
            else
                saveNotice = "无法进入 3D 枢纽：当前画质档为关闭 3D，请先在第 4 项「画质」切换到流畅/精致"
            end
            return
        end
    end

    -- ===== FR-15 视差：没被上面任何分支消费的方向键 → 登记为模拟设备倾斜 =====
    -- （只有对话/调查等"非 UI 选择态"才会走到这里）
    if key == KEY_LEFT  then keyTilt.l = true end
    if key == KEY_RIGHT then keyTilt.r = true end
    if key == KEY_UP    then keyTilt.u = true end
    if key == KEY_DOWN  then keyTilt.d = true end
end

function HandleRender(eventType, data)
    nvgBeginFrame(vg, view.w, view.h, view.dpr)
    if panoramaOpen and Panorama.IsOpen() then
        local nodes = Panorama.ProjectNodes(view.dpr)
        for _, node in ipairs(nodes) do
            if node.visible then
                local radius = node.selected and 9 or 6
                nvgBeginPath(vg)
                nvgCircle(vg, node.x, node.y, radius)
                nvgFillColor(vg, Color(node.selected and C.accent or C.paper, node.selected and 255 or 170))
                nvgFill(vg)
                nvgBeginPath(vg)
                nvgCircle(vg, node.x, node.y, radius + 5)
                nvgStrokeColor(vg, Color(C.copper, node.selected and 220 or 110))
                nvgStrokeWidth(vg, 1.2)
                nvgStroke(vg)
                Text(node.x, node.y - 24, node.title, 14, C.white, "c")
            end
        end
        local caption = Panorama.SelectedCaption()
        if caption then
            nvgBeginPath(vg)
            nvgRect(vg, view.w * 0.18, view.h - 96, view.w * 0.64, 52)
            nvgFillColor(vg, Color(C.bg, 200))
            nvgFill(vg)
            Text(view.w / 2, view.h - 70, caption, 13, C.tide, "c")
        end
        local pulse = 0.5 + 0.5 * math.sin(time * 2)
        Text(view.w / 2, 26, "未潮港 · 章节过场", 15, C.white, "c")
        Text(view.w / 2, view.h - 20, "左右键选择章节 · ESC/回车 返回", 11,
            {158, 170, 178, math.floor(90 + 80 * pulse)}, "c")
        nvgEndFrame(vg)
        return
    end
    -- T2 FR-18 枢纽 NPC 对话：对话期间渲染用 DrawDialogue（2D 对话面板叠在 3D 场景上）
    -- 3D 场景此时仍由 UrhoX renderer: viewport 0 的 Explorer3D 场景保留（对话不 Leave 3D），
    -- 所以这里先画背景遮罩 + 对话面板（nanovg 半透明覆盖，让 3D 场景做背景）。
    if hubDialogueActive then
        -- 每帧刷新 dialogueNode（与 AdvanceDialogue 保持一致，避免脚本异步时滞后）
        if dialogueRunner then
            local ok, curr = pcall(function() return dialogueRunner:current() end)
            if ok then dialogueNode = curr end
        end
        -- 半透明遮罩（3D 场景仍在背景，这里叠一层淡雨夜色，保留氛围）
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, view.w, view.h)
        nvgFillColor(vg, nvgRGBA(3, 8, 14, 145))
        nvgFill(vg)
        DrawDialogue()
        DrawSaveNotice(saveNotice)
        nvgEndFrame(vg)
        return
    end
    -- T2 枢纽探索：3D 场景由 UrhoX renderer 先渲好管线（renderer:SetViewport 已在 EnterDevHub 绑定），
    -- 这里只叠 NanoVG 名牌/HUD；不画全屏背景矩形以免覆盖 3D。
    if Explorer3D.IsActiveNow() then
        Explorer3D.DrawHUD(vg, view, time)
        if saveNotice then DrawSaveNotice(saveNotice) end
        nvgEndFrame(vg)
        return
    end
    -- 模式 B：NanoVG 坐标使用逻辑分辨率，pixelRatio 使用 DPR。
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, view.h)
    nvgFillColor(vg, Color(C.bg))
    nvgFill(vg)
    if menuActive then
        DrawMainMenu()
        nvgEndFrame(vg)
        return
    end
    if ch02CaseRunner and ch02CaseRunner:view().started then
        DrawCH02Case()
        nvgEndFrame(vg)
        return
    end
    if ch01CaseRunner then
        DrawCH01Case()
        nvgEndFrame(vg)
        return
    end
    if evidenceBoardOpen then
        DrawEvidenceBoard()
        nvgEndFrame(vg)
        return
    end
    if recollectionOpen then
        -- FR-13：精致档 S2 走 recollection3d（UrhoX 先渲 3D + 叠加 recol 骨架），关闭档回落 S0 DrawRecollection
        if Recollection3D.IsActiveNow() then
            DrawRecollection3D()
        else
            DrawRecollection()
        end
        nvgEndFrame(vg)
        return
    end
    if compilationOpen then
        DrawCompilation()
        nvgEndFrame(vg)
        return
    end

    local cx, cy = view.w / 2, view.h / 2
    DrawTide(cy - 110, 5, 60, 0.8)
    DrawTide(cy + 95, 7, 45, 0.6)
    Text(cx, cy - 40, "遗 忘 税", 64, C.white, "c")
    nvgBeginPath(vg)
    nvgRect(vg, cx - 130, cy + 8, 8, 8)
    nvgFillColor(vg, Color(C.accent))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - 118, cy + 12)
    nvgLineTo(vg, cx + 130, cy + 12)
    nvgStrokeColor(vg, Color(C.paper, 90))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    Text(cx, cy + 34, "被删去的细节，会以另一种方式回来", 15, C.soft, "c")
    DrawDialogue()
    DrawDebtEcho()
    DrawSaveNotice()
    local pulse = 0.5 + 0.5 * math.sin(time * 2)
    Text(cx, 24, ch03Active and "CH03 归航名单 · 身份共居" or "CH01 记忆黑市 · 调查与对话", 13, C.paper, "c")
    Text(cx, view.h - 12, "F5 保存 · F9 读档 · Tab 证据板 · 契约状态：线索去重，冲突仅作提示", 11,
        {158, 170, 178, math.floor(90 + 80 * pulse)}, "c")
    nvgEndFrame(vg)
end
