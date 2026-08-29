-- FR-12 全景实机验收 fixture（隔离测试入口，不进入正式构建路径）
-- 用途：跳过游戏流程，直接 Panorama.Enter 渲染 V2 夜港全景，供截图验收
-- 按键：ESC/回车/空格 离开全景（静态回落页）· 左右键切换章节 · R 重新进入
-- 验收后必须把构建入口恢复为 main.lua

require "LuaScripts/Utilities/Sample"
local Panorama = require("systems.presentation.transition_panorama")
local chapterTransitionsData = require("content.chapter_transitions")

local vg = nil
local fontId = -1
local view = {
    w = 0, h = 0, dpr = 1,
    physicalW = 0, physicalH = 0,
    aspect = 1, portrait = false, compact = false, fontScale = 1,
}
local time = 0
local panoramaOpen = false
local enterError = nil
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

Color = function(c, a) return nvgRGBA(c[1], c[2], c[3], a or c[4] or 255) end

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

local function EnterPanorama()
    local entered, err = Panorama.Enter(chapterTransitionsData)
    panoramaOpen = entered == true
    enterError = entered and nil or tostring(err)
    print("[fixture] panorama enter=" .. tostring(entered) .. " err=" .. tostring(err))
end

function Start()
    SampleStart()
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true
    Refresh()
    vg = nvgCreate(1)
    if not vg then print("ERROR: NanoVG unavailable") return end
    fontId = nvgCreateFont(vg, "notosans", "Fonts/NotoSansSC-Black.ttf")
    if fontId == -1 then print("WARN: font not loaded") end
    Panorama.SetEnabled(true)
    EnterPanorama()
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("ScreenMode", "HandleScreenMode")
    print("[fixture] panorama preview entry started")
end

function Stop()
    Panorama.Leave()
    if vg then nvgDelete(vg) vg = nil end
end

function HandleScreenMode() Refresh() end

function HandleUpdate(eventType, data)
    local dt = data["TimeStep"]:GetFloat()
    time = time + dt
    if panoramaOpen then Panorama.Step(dt) end
end

function HandleKeyDown(eventType, data)
    local key = data["Key"]:GetInt()
    if panoramaOpen and Panorama.IsOpen() then
        local nodes = Panorama.ProjectNodes(view.dpr)
        if key == KEY_ESCAPE or key == KEY_RETURN or key == KEY_SPACE then
            Panorama.Leave()
            panoramaOpen = false
            print("[fixture] panorama left -> static fallback")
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
    if key == KEY_R then
        print("[fixture] re-enter panorama")
        EnterPanorama()
    end
end

function HandleRender(eventType, data)
    nvgBeginFrame(vg, view.w, view.h, view.dpr)
    if panoramaOpen and Panorama.IsOpen() then
        -- 全景模式：UrhoX 先画 3D 场景，这里只叠 NanoVG HUD。
        -- 不要先画全屏矩形，否则会把整个 3D 场景盖住！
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
    Text(view.w / 2, view.h * 0.30, "静态过场回落（3D 已关闭）", 20, C.paper, "c")
    Text(view.w / 2, view.h * 0.42, chapterTransitionsData.chapters[2].caption, 13, C.tide, "c")
    Text(view.w / 2, view.h * 0.58, "按 R 重新进入全景", 12, C.soft, "c")
    if enterError then
        Text(view.w / 2, view.h * 0.70, "Enter 失败：" .. enterError, 12, C.accent, "c")
    end
    nvgEndFrame(vg)
end
