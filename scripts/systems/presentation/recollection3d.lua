-- T3 FR-13 余述重建 S2（固定机位 3D）首版
-- 模块范式同 Panorama / ParallaxBG / Explorer3D：SetEnabled / Enter / Leave / Update / DrawHUD
-- NFR-09 合规：纯表现层消费者，不写 narrativeStore、不发 narrativeBus 事件；一切切换/完成意图经 recollectionRunner 的既有接口。
--
-- 首版（T3 验收 FR-13）：
--   1. CH01 记忆黑市（南栈火灾）白盒：一间小型公寓 + 楼梯口 + 储物间，面数 ≤ 2000（S2 预算 20000 内保守水位）
--   2. 三机位 camera_rig：P1(厨房闻絮)/P2(楼道周原)/P3(储物间闻雨)，每个机位对应 scene 内固定锚点相机 + 300ms 黑场过渡
--   3. 稳定度三层反馈（右上 DrawHUD 读 external stability value，稳定度由 recollectionRunner 保持，3D 层只做表现不写）
--        · ≥75%：画面清晰、镜头静止
--        · 40–74%：轻度雨幕 + 镜头微漂
--        · <40%：雨幕浓密 + 镜头剧漂 + 画面水痕
--   4. Q/E 切换机位：SwitchTo(viewpointId)，外部传入；支持 300ms 黑场 transition_
--   5. 关闭档回落：recollection3d 不渲染，交给 DrawRecollection 原 S0 界面（由 main.lua 判定 graphicsMode 决定调用哪一侧）

local Recollection3D = {}

-- ============================================================
-- 模块级状态
-- ============================================================
local active_ = true            -- SetEnabled 控制
local scene_ = nil              -- Scene | nil
local cameraNode_ = nil         -- 机位相机节点（切换时直接跳到 viewpoint camera position）
local cameraComp_ = nil
local viewport_ = nil
local cameraRig_ = {}           -- { P1 = {pos=Vector3, target=Vector3, fov=number}, ... }

-- 过渡状态
local transition_ = nil         -- { kind = 'fade'|'hold', from = t0, dur = 0.3 }
local currentVP_ = nil          -- "P1"|"P2"|"P3"
local nextVP_ = nil             -- 当 fade out 时的目标机位
local fadeState_ = 'none'       -- 'out' | 'in' | 'none'

-- 稳定度（外部通过 SetStability() 喂给，不读状态）
local stability_ = 72

-- 场景根
local envRoot_ = nil

-- 工具（复用 Explorer3D 相同范式）
local function FlatMaterial(color, metallic, roughness, emissive)
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(color))
    mat:SetShaderParameter("MatSpecColor", Variant(Color(0.35, 0.35, 0.35, 1.0)))
    mat:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    mat:SetShaderParameter("Roughness", Variant(roughness or 0.85))
    if emissive then
        mat:SetShaderParameter("MatEmissiveColor", Variant(emissive))
    end
    return mat
end

local function AddBox(parent, name, position, sx, sy, sz, mat)
    local node = parent:CreateChild(name)
    node.position = position
    local m = node:CreateComponent("StaticModel")
    m:SetModel(BoxGeometry(sx, sy, sz):ToModel())
    m:SetMaterial(mat)
    return node
end

-- ============================================================
-- 模块公共开关（与 FR-11 联动画质档）
-- ============================================================
function Recollection3D.SetEnabled(value)
    active_ = (value == true)
    if not active_ and scene_ ~= nil then
        Recollection3D.Leave()
    end
end
function Recollection3D.IsEnabled() return active_ end
function Recollection3D.IsOpen() return scene_ ~= nil end
function Recollection3D.IsActiveNow() return scene_ ~= nil end

-- ============================================================
-- 外部：稳定度喂值（由 main.lua DrawRecollection 路径提供；
--   稳定度仍是 recollectionRunner 的字段，3D 层只读不改）
-- ============================================================
function Recollection3D.SetStability(value)
    stability_ = math.max(0, math.min(100, tonumber(value) or 0))
end

-- ============================================================
-- 初始化：场景 + 机位 + 环境几何（白盒 ≤2000 tris）
-- ============================================================
local function BuildCH01RainScene(envRoot)
    -- 材质：火灾现场 80年代公寓冷暖对比（米白墙 / 冷蓝地板 / 铜橙烟雾暗示 / 铜绿门框）
    local M = {
        floor = FlatMaterial(Color(0.10, 0.16, 0.20, 1.0), 0.0, 0.92),
        wall  = FlatMaterial(Color(0.62, 0.57, 0.48, 1.0), 0.0, 0.95),
        trim  = FlatMaterial(Color(0.22, 0.34, 0.30, 1.0), 0.0, 0.85), -- 铜绿
        door  = FlatMaterial(Color(0.35, 0.26, 0.20, 1.0), 0.0, 0.90),
        smoke = FlatMaterial(Color(0.62, 0.36, 0.18, 0.35), 0.0, 1.0, Color(0.32, 0.16, 0.08, 0.40)), -- copper smoke
        lamp  = FlatMaterial(Color(0.96, 0.78, 0.45, 0.6), 0.0, 0.3,  Color(1.00, 0.78, 0.42, 0.8)), -- 米黄灯泡
    }
    -- 地板：一块大矩形（16×16×0.1）
    AddBox(envRoot, "floor", Vector3(0, -0.05, 0), 16, 0.1, 16, M.floor)
    -- 外墙：左/右/后三面（不做前墙避免挡镜头）
    AddBox(envRoot, "wallLeft",  Vector3(-8, 2.2, 0),  0.2, 4.4, 16, M.wall)
    AddBox(envRoot, "wallRight", Vector3( 8, 2.2, 0),  0.2, 4.4, 16, M.wall)
    AddBox(envRoot, "wallBack",  Vector3(0, 2.2, -8),  16, 4.4, 0.2, M.wall)
    -- 内部隔墙：厨房 / 楼道 / 储物间
    --   走廊（中部分墙，沿 X 分隔厨房+储物间，楼道在背面靠近后墙 3m 区域）
    AddBox(envRoot, "divK",   Vector3(-4, 2.0, 0.5), 0.1, 4.0, 13.0, M.wall) -- 厨房右墙（X=-4，Z=-6..+7）
    AddBox(envRoot, "divS",   Vector3( 4, 2.0, 0.5), 0.1, 4.0, 13.0, M.wall) -- 储物间左墙（X=+4）
    AddBox(envRoot, "divB",   Vector3( 0, 2.0, 7.0), 9.0, 4.0, 0.1, M.wall) -- 厨房/储物间后墙（Z=+7，X∈-4..+4）
    -- 门洞（不做真的 Mesh 挖洞，放门框铜绿 + 门棕）示意
    AddBox(envRoot, "frame1", Vector3(-4, 2.0, -4.0), 0.15, 4.0, 1.4, M.trim) -- 厨房门框
    AddBox(envRoot, "door1",  Vector3(-3.88,1.7,-4.0),0.06,3.2, 1.1, M.door)
    AddBox(envRoot, "frame2", Vector3( 4, 2.0, -4.0), 0.15, 4.0, 1.4, M.trim) -- 储物间门框
    AddBox(envRoot, "door2",  Vector3( 3.88,1.7,-4.0),0.06,3.2, 1.1, M.door)
    -- 厨房设备（白盒 小灶台/水池 柜）
    AddBox(envRoot, "kStove",  Vector3(-6.2, 0.5, 2.2), 2.6, 1.0, 1.2, M.wall)
    AddBox(envRoot, "kSink",   Vector3(-6.2, 0.9, 5.4), 2.0, 1.8, 1.2, M.wall)
    AddBox(envRoot, "kTable",  Vector3(-2.0, 0.75,5.0), 1.4, 1.5, 1.4, M.wall)
    AddBox(envRoot, "kPot",    Vector3(-6.0, 1.15,2.2), 0.7, 0.3, 0.7, M.trim)
    -- 储物间货架（3 层搁板）
    for i = 1, 3 do
        AddBox(envRoot, "shlf"..i, Vector3(6.1, 0.6 + (i-1)*0.7, 4.5), 3.4, 0.08, 1.0, M.trim)
    end
    AddBox(envRoot, "shBox",   Vector3(6.5, 0.25, 1.0), 1.6, 0.5, 1.0, M.trim)
    AddBox(envRoot, "shBroom", Vector3(5.5, 1.1, 0.5), 0.15, 2.2, 0.15, M.wall)
    -- 楼道（后墙 Z∈-6..-8 间）：防火门 + 灯泡吊灯 + 铜橙烟雾
    AddBox(envRoot, "fdFrame", Vector3( 0, 2.0, -7.75), 2.0, 4.0, 0.18, M.trim)
    AddBox(envRoot, "fdDoor",  Vector3( 0, 1.7, -7.65), 1.6, 3.2, 0.08, M.door)
    -- 天花板吊灯三个
    local lamp1 = AddBox(envRoot, "lamp1", Vector3(-6, 4.0, 2.0), 0.3, 0.3, 0.3, M.lamp)
    local lamp2 = AddBox(envRoot, "lamp2", Vector3( 0, 4.0, 2.0), 0.3, 0.3, 0.3, M.lamp)
    local lamp3 = AddBox(envRoot, "lamp3", Vector3( 6, 4.0, 2.0), 0.3, 0.3, 0.3, M.lamp)
    -- 铜橙烟雾薄块（近门处，靠 emissive 制造火灾氛围）
    AddBox(envRoot, "smoke1", Vector3( 0.0, 2.5, -6.8), 5.0, 1.0, 1.6, M.smoke)
    AddBox(envRoot, "smoke2", Vector3(-5.5, 2.8,  3.0), 3.2, 0.8, 1.6, M.smoke)
end

-- 机位：P1(厨房) / P2(楼道) / P3(储物间) — PRD 标注对应承载者位置
local function BuildCameraRig()
    cameraRig_ = {
        P1 = { -- 厨房闻絮：站在厨房门外斜向内，看到闻絮带两个孩子
            pos    = Vector3(-2.4, 1.8, -5.8),
            target = Vector3(-5.5, 1.2,  2.0),
            fov    = 56,
        },
        P2 = { -- 楼道周原：站在防火门前内侧，面朝门体
            pos    = Vector3( 0.0, 1.7, -5.6),
            target = Vector3( 0.0, 1.7, -7.8),
            fov    = 50,
        },
        P3 = { -- 储物间闻雨痕迹：靠近货架低位，视线朝鞋尖（货架底部）
            pos    = Vector3( 2.4, 1.2, -5.8),
            target = Vector3( 5.8, 0.4,  1.0),
            fov    = 52,
        },
    }
end

local function InitScene()
    scene_ = Scene:new()
    scene_:CreateComponent("Octree")
    -- 夜间火灾氛围：不装 Daytime（太亮），装两个补光：弱环境 + 铜橙点光
    local zone = scene_:CreateComponent("Zone")
    zone.ambientColor = Color(0.05, 0.06, 0.08, 1.0)
    zone.fogColor = Color(0.08, 0.10, 0.12, 1.0)
    zone.fogStart = 6
    zone.fogEnd = 18
    -- 铜橙点光（吊灯泡 + 烟雾）
    local p = scene_:CreateChild("warmLight")
    p.position = Vector3(0, 3.5, -1.5)
    local pl = p:CreateComponent("Light")
    pl.lightType = 2 -- POINT
    pl.color = Color(0.95, 0.62, 0.35, 1.0)
    pl.range = 14
    pl.brightness = 1.2
    -- 冷蓝补光（从后墙方向，模拟夜景月光 + 消防灯）
    local q = scene_:CreateChild("coolLight")
    q.position = Vector3(0, 3.5, -7.8)
    local ql = q:CreateComponent("Light")
    ql.lightType = 2
    ql.color = Color(0.35, 0.55, 0.75, 1.0)
    ql.range = 8
    ql.brightness = 0.6
    -- 摄像机
    cameraNode_ = scene_:CreateChild("RecCam")
    cameraComp_ = cameraNode_:CreateComponent("Camera")
    cameraComp_.nearClip = 0.05
    cameraComp_.farClip = 80.0
    viewport_ = Viewport:new(scene_, cameraComp_)
    renderer:SetViewport(0, viewport_)
    renderer.hdrRendering = true
    -- 环境 + 机位
    envRoot_ = scene_:CreateChild("Env")
    BuildCH01RainScene(envRoot_)
    BuildCameraRig()
    currentVP_ = nil
    transition_ = nil
    fadeState_ = 'none'
    print("[recollection3d] CH01 rain scene built, S2 fixed-rig viewpoints=3")
end

-- 立即切到指定机位（无过渡，内部使用）
local function HardJump(vpId)
    if not cameraRig_[vpId] then return false end
    local rig = cameraRig_[vpId]
    cameraNode_.position = rig.pos:Clone()
    cameraNode_:LookAt(rig.target)
    cameraComp_.fov = rig.fov
    currentVP_ = vpId
    return true
end

-- ============================================================
-- 生命周期：Enter / Leave / SwitchTo / Update / DrawHUD
-- ============================================================
function Recollection3D.Enter(defaultVP)
    if not active_ then
        print("[recollection3d] disabled, ignored Enter")
        return false
    end
    if scene_ == nil then InitScene() end
    -- 首帧直接跳切，不做过渡（避免开场黑一下）
    HardJump(defaultVP or "P1")
    fadeState_ = 'none'
    transition_ = nil
    return true
end

function Recollection3D.Leave()
    if scene_ ~= nil then scene_:Remove(); scene_ = nil end
    cameraNode_ = nil; cameraComp_ = nil; viewport_ = nil; envRoot_ = nil
    currentVP_ = nil; nextVP_ = nil; fadeState_ = 'none'; transition_ = nil
    cameraRig_ = {}
    -- renderer viewport 0 交给其他模块（Panorama/Explorer3D），main.lua 的 HandleRender 短路顺序保证
    print("[recollection3d] scene left")
end

function Recollection3D.CurrentViewpoint()
    return currentVP_
end

function Recollection3D.SwitchTo(vpId)
    if not active_ or scene_ == nil then return false end
    if not cameraRig_[vpId] then return false end
    if vpId == currentVP_ then return false end
    if fadeState_ ~= 'none' then
        -- 同帧重复触发（Q/E 快速连按）：直接改 nextVP，不重置计时
        nextVP_ = vpId
        return true
    end
    nextVP_ = vpId
    fadeState_ = 'out'
    transition_ = { start = time:GetElapsedTime(), dur = 0.15 }
    return true
end

-- 每帧：过渡推进 + 稳定度驱动相机微漂
function Recollection3D.Update(timeStep)
    if not active_ or scene_ == nil then return end
    -- 过渡推进
    if fadeState_ ~= 'none' and transition_ then
        local now = time:GetElapsedTime()
        local t = math.min(1, (now - transition_.start) / transition_.dur)
        if fadeState_ == 'out' and t >= 1 then
            -- fade out 结束：硬切机位 → 立即进入 fade in
            HardJump(nextVP_)
            nextVP_ = nil
            fadeState_ = 'in'
            transition_ = { start = now, dur = 0.15 }
        elseif fadeState_ == 'in' and t >= 1 then
            fadeState_ = 'none'
            transition_ = nil
        end
    end
    -- 稳定度驱动相机微漂（镜头不改变 LookAt target 位置，只扰动相机节点 offset）
    -- 先把当前 VP 原始 rig 写回作为 base，再叠扰动（避免重复扰动累积）
    if currentVP_ and cameraRig_[currentVP_] then
        local rig = cameraRig_[currentVP_]
        local s = stability_
        local jitterAmp = 0
        if s < 75 then jitterAmp = jitterAmp + (s < 40 and 0.08 or 0.02) end
        if jitterAmp > 0 then
            local t = time:GetElapsedTime()
            local ox = math.sin(t * 4.1) * jitterAmp + math.sin(t * 7.3) * jitterAmp * 0.5
            local oy = math.sin(t * 3.7) * jitterAmp * 0.8
            local oz = math.cos(t * 5.2) * jitterAmp * 0.6
            cameraNode_.position = rig.pos + Vector3(ox, oy, oz)
        else
            cameraNode_.position = rig.pos:Clone()
        end
        cameraNode_:LookAt(rig.target)
    end
end

-- DrawHUD：只画黑场过渡矩形 + 稳定度雨幕叠加（NanoVG 先被 main.lua 外层 BeginFrame）
function Recollection3D.DrawHUD(vg, view, now)
    if not scene_ then return end
    -- 雨幕（NanoVG 叠加，半透明斜线；强度由稳定度决定）
    local s = stability_
    local rainAlpha = 0
    if s < 75 then rainAlpha = s < 40 and 95 or 38 end
    if rainAlpha > 0 then
        nvgSave(vg)
        local w, h = view.w, view.h
        local nLines = s < 40 and 140 or 55
        nvgStrokeColor(vg, nvgRGBA(140, 170, 185, rainAlpha))
        nvgStrokeWidth(vg, s < 40 and 1.2 or 0.8)
        nvgBeginPath(vg)
        local seed = 12345
        for i = 1, nLines do
            seed = (seed * 9301 + 49297) % 233280
            local r = seed / 233280
            local x1 = -40 + r * (w + 80)
            local y1 = (r * 1.3 - 0.15) * h
            local len = 28 + (r * 60)
            local x2 = x1 + len * 0.30
            local y2 = y1 + len
            if y2 >= 0 and y1 <= h then
                nvgMoveTo(vg, x1, y1)
                nvgLineTo(vg, x2, y2)
            end
        end
        nvgStroke(vg)
        nvgRestore(vg)
    end
    -- 水痕（稳定度<40%）
    if s < 40 then
        nvgSave(vg)
        local w, h = view.w, view.h
        nvgFillColor(vg, nvgRGBA(8, 14, 22, 120))
        nvgBeginPath(vg)
        local seed = 77889
        for i = 1, 22 do
            seed = (seed * 9301 + 49297) % 233280
            local r1 = seed / 233280
            seed = (seed * 9301 + 49297) % 233280
            local r2 = seed / 233280
            local cx, cy = r1 * w, r2 * h
            local rx, ry = 14 + r1 * 40, 40 + r2 * 90
            nvgEllipse(vg, cx, cy, rx, ry)
        end
        nvgFill(vg)
        nvgRestore(vg)
    end
    -- 黑场过渡（fade out/in）
    if fadeState_ ~= 'none' and transition_ then
        local nowT = time:GetElapsedTime()
        local t = math.min(1, (nowT - transition_.start) / transition_.dur)
        local alpha = fadeState_ == 'out' and (t * 255) or ((1 - t) * 255)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, view.w, view.h)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(alpha)))
        nvgFill(vg)
    end
end

return Recollection3D
