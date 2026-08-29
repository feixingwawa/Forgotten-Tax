-- FR-12 章节间城市过场 3D 环视（S2）：未潮港夜景全景 V4（剪影画版）
-- 设计原则：85% 留白（重雾夜空+朦胧海），15% 三束光叙事（灯塔扫光+班轮暖带+栈桥柱灯）；
-- 砍掉全部方盒堆砌：剪影塔=4 片薄板高低错落，班轮=两条剪影+横向发光带，灯塔=一根锥台，取消门吊；
-- 重雾拉满：远景实体只有顶部露出雾线，几何埋在雾里，靠灯光撑记忆点，完全摆脱"方块堆砌"。
-- 纯表现层消费者（NFR-09）：禁止 Set/Publish/Eval，一切状态读写经既有运行时接口
-- 「关闭 3D」档由 main.lua 控制：不调用 Enter，改绘静态回落版（§07 回落映射）

local SkyUtils = require("urhox-libs.Rendering.SkyUtils")

local M = {}

local active = true
local scene_ = nil
local cameraNode_ = nil
local cameraComp = nil
local driftDeg = 0
local paused = false
local selectedChapter = nil
local rig = nil
local chapters = {}
local worldAnchors = {}
local beamNode_ = nil
local sweepRad_ = 0
local sweepConeMat_ = nil
local timeAcc_ = 0
local bobbers_ = {}

local function Seeded(seed)
    local state = seed % 2147483647
    if state <= 0 then state = state + 2147483646 end
    return function()
        state = (state * 16807) % 2147483647
        return (state - 1) / 2147483646
    end
end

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

-- 自发光材质：漫射压黑、仅靠 emissive 出光，用于月亮/光晕/倒影/光锥/航空灯
local function GlowMaterial(emissive)
    return FlatMaterial(Color(0.008, 0.010, 0.012, 1.0), 0.0, 1.0, emissive)
end

local function AddPrimitive(parent, name, geometry, position, mat)
    local node = parent:CreateChild(name)
    node.position = position
    local model = node:CreateComponent("StaticModel")
    model:SetModel(geometry:ToModel())
    model:SetMaterial(mat)
    model.castShadows = false
    return node
end

local function AddBox(parent, name, position, sx, sy, sz, mat)
    return AddPrimitive(parent, name, BoxGeometry(sx, sy, sz), position, mat)
end

function M.SetEnabled(value)
    active = value and true or false
    if not active then M.Leave() end
end

function M.IsEnabled()
    return active
end

function M.IsOpen()
    return scene_ ~= nil
end

-- V4：剪影画天际线——4-5 片极薄竖板（厚度≤1.2，不像方盒），高度错落，只有顶部露出雾线
-- 没有"建筑"的体积感，只有剪影画的轮廓感；偶尔顶部一粒红灯
local function BuildThinSilhouettes(parent, angles, heights, radius, mat, beaconMat, rand)
    for i, a in ipairs(angles) do
        local h = heights[i]
        -- 每一片是一个极薄的竖板（宽>厚，像板画剪影），宽度随机 6-14
        local w = 6.0 + rand() * 8.0
        local thk = 0.6 + rand() * 0.7  -- 厚度，避免任何"方盒"感
        local root = parent:CreateChild("Sky" .. i)
        root.position = Vector3(math.cos(a) * (radius + rand() * 8), 0, math.sin(a) * (radius + rand() * 8))
        root.rotation = Quaternion(0, math.deg(-a) + 90, 0)  -- 薄板面朝相机，让我们看的是薄边
        -- 主体：一片竖板（埋在雾里，只露顶部 30%-50%）
        AddBox(root, "plate", Vector3(0, h * 0.5, 0), w, h, thk, mat)
        -- 偶尔顶部做一个小台阶（不是方盒，是一块更小的薄板）
        if rand() > 0.45 then
            local subW = w * (0.35 + rand() * 0.3)
            local subH = h * (0.18 + rand() * 0.18)
            local offX = rand() * w * 0.4 - w * 0.2
            AddBox(root, "spire",
                Vector3(offX, h + subH * 0.5, 0), subW, subH, thk * 0.9, mat)
            h = h + subH
        end
        -- 30% 概率塔顶一粒红灯
        if rand() > 0.7 then
            AddBox(root, "s_beacon", Vector3(0, h + 0.25, 0), 0.20, 0.20, 0.20, beaconMat)
        end
    end
end

-- V4：回港班轮极简剪影——两条几何体（船体+上层建筑），窗户是 3 条横向暖光带
-- 不是一个个方盒窗，是整片的横向发光薄板，像远处看船的真实感觉
local function BuildLinerSilhouette(parent, angle, dist, length, hullMat, cabinMat, stripeMat, mastLampMat, portRedMat, starGreenMat)
    local root = parent:CreateChild("Liner")
    root.position = Vector3(math.cos(angle) * dist, 0.10, math.sin(angle) * dist)
    local yaw = math.deg(angle) + 90
    root.rotation = Quaternion(0, yaw, 0)

    -- 船体：一块极薄的长竖板（不是方盒），只给剪影轮廓
    AddBox(root, "hull",
        Vector3(0, 0.85, 0), length * 1.0, 1.7, length * 0.05, hullMat)
    -- 船艏微微上翘（一块三角形近似的小薄板）
    AddBox(root, "bow_up",
        Vector3(length * 0.46, 1.25, 0), length * 0.10, 0.9, length * 0.05, hullMat)

    -- 上层建筑：只有一层的薄剪影，不要"三层退台"堆砌
    AddBox(root, "cabin",
        Vector3(-length * 0.06, 2.1, 0), length * 0.52, 1.1, length * 0.05, cabinMat)

    -- 窗户：3 条横向暖黄光带（不是一个个小方盒）——整片 emissive 薄板
    -- 主船体灯带
    AddBox(root, "win_hull",
        Vector3(-length * 0.05, 1.00, length * 0.03), length * 0.78, 0.14, 0.01, stripeMat)
    -- 上层建筑灯带
    AddBox(root, "win_cabin",
        Vector3(-length * 0.06, 2.25, length * 0.03), length * 0.40, 0.12, 0.01, stripeMat)
    -- 上沿细灯条（航海灯效果）
    AddBox(root, "win_topline",
        Vector3(-length * 0.02, 2.78, length * 0.03), length * 0.56, 0.04, 0.01, stripeMat)

    -- 桅杆 + 桅顶灯（简洁，一根）
    AddBox(root, "mast", Vector3(-length * 0.08, 4.2, 0), 0.06, 1.6, 0.06, cabinMat)
    AddBox(root, "mastLamp", Vector3(-length * 0.08, 5.15, 0), 0.20, 0.20, 0.20, mastLampMat)

    -- 船舷灯：左红右绿（保留真实航海语义）
    AddBox(root, "portRed", Vector3(length * 0.45, 1.25, -length * 0.03), 0.12, 0.12, 0.12, portRedMat)
    AddBox(root, "starGreen", Vector3(length * 0.45, 1.25, length * 0.03), 0.12, 0.12, 0.12, starGreenMat)
    return { node = root, phase = (angle * 1.7) % (math.pi * 2), yaw = yaw }
end

-- V4：栈桥简化——桥面+3 盏吊灯，去掉 8 根桩柱（雾里看不见，留着像牙签），做一块薄板
local function BuildPierMinimal(parent, pier, pierMat, globeMat)
    -- 桥面：一块薄石板（埋一半在雾里）
    AddPrimitive(parent, "PierDeck", BoxGeometry(pier.length, 0.35, pier.width),
        Vector3(pier.x, 1.55, pier.z), pierMat)
    -- 三盏灯：细灯柱 + 球形暖光（保留，是"三束光"之一）
    for li = -1, 1 do
        local gx = pier.x + li * pier.length * 0.3
        AddPrimitive(parent, "PierPost" .. li, CylinderGeometry(0.04, 0.06, 1.3, 6),
            Vector3(gx, 2.25, pier.z), pierMat)
        AddPrimitive(parent, "PierGlobe" .. li, SphereGeometry(0.25, 8, 6),
            Vector3(gx, 3.0, pier.z), globeMat)
    end
end

-- 水面倒影光带：沿径向拉长的自发光薄板
local function AddReflection(parent, name, angle, startRadius, length, width, mat)
    local mid = startRadius + length * 0.5
    local node = AddBox(parent, name,
        Vector3(math.cos(angle) * mid, 0.05, math.sin(angle) * mid), width, 0.03, length, mat)
    node.rotation = Quaternion(0, 90 - math.deg(angle), 0)
    return node
end

-- 方位角计算：兼容无 math.atan2 的 Lua 版本
local function AngleOf(x, z)
    if math.abs(x) < 1e-6 then return (z > 0) and (math.pi / 2) or -(math.pi / 2) end
    local a = math.atan(z / x)
    if x < 0 then a = a + math.pi end
    return a
end

function M.Enter(data)
    if not active then return false, "graphics mode disabled" end
    if scene_ ~= nil then return true end
    if not data then return false, "no transition data" end

    rig = data.camera_rig
    chapters = data.chapters or {}

    local okScene, sceneErr = pcall(function()
        scene_ = Scene()
        scene_:CreateComponent("Octree")

        -- 夜港环境：重雾！远景只露顶部剪影线，几何埋雾里；曝光保住灯光对比度
        local lightGroupFile = cache:GetResource("XMLFile", "LightGroup/Night.xml")
        local lightGroupNode = scene_:CreateChild("LightGroup")
        lightGroupNode:LoadXML(lightGroupFile:GetRoot())
        local zone = lightGroupNode:GetComponent("Zone", true)
        if zone then
            zone.fogColor = Color(0.030, 0.062, 0.082)
            zone.fogStart = 14     -- V4：起雾线拉到近处
            zone.fogEnd = 92       -- V4：90m 外全白（雾），远景方盒感被彻底吃掉
            zone.boundingBox = BoundingBox(Vector3(-1000, -1000, -1000), Vector3(1000, 1000, 1000))
            zone.autoExposureEnabled = false
            zone.vignetteEnabled = true
            zone.vignetteIntensity = 1.25
            pcall(function() zone.ambientColor = Color(0.062, 0.078, 0.096) end)
        end

        -- 夜空：深蓝黑天顶，地平线一线青绿港光
        SkyUtils.CreateGradientSky(scene_, {
            zenith = Color(0.010, 0.018, 0.042),
            horizon = Color(0.055, 0.105, 0.125),
            ground = Color(0.020, 0.030, 0.038),
            skyExp = 0.42,
        })

        -- 朦胧月 + 光晕盘：全自发光，交由雾化柔化轮廓
        AddPrimitive(scene_, "Moon", SphereGeometry(3.0, 16, 12),
            Vector3(-40, 34, -60), GlowMaterial(Color(0.86, 0.88, 0.84)))
        AddPrimitive(scene_, "MoonHalo", SphereGeometry(5.2, 12, 8),
            Vector3(-40, 34, -60.5), GlowMaterial(Color(0.085, 0.105, 0.120)))

        -- 海面：金属暗青面，承接灯火
        local seaMat = FlatMaterial(Color(0.018, 0.044, 0.058, 1.0), 0.72, 0.20)
        AddPrimitive(scene_, "Sea", CylinderGeometry(rig.radius + 34, rig.radius + 34, 0.4, 56),
            Vector3(0, -0.2, 0), seaMat)

        local rand = Seeded(20260827)
        local cfg = data.skyline

        -- 材质表：V4 剪影画极简调色盘
        local silhouetteMat = FlatMaterial(Color(0.020, 0.034, 0.048, 1.0), 0.0, 0.96)  -- 剪影板：近乎全黑蓝
        local beaconRedMat = GlowMaterial(Color(1.22, 0.14, 0.10))
        local hullMat = FlatMaterial(Color(0.028, 0.040, 0.052, 1.0), 0.0, 0.92)
        local cabinMat = FlatMaterial(Color(0.038, 0.052, 0.066, 1.0), 0.0, 0.92)
        -- V4 班轮窗户：横向暖光带（不是方盒），暖黄稍微偏橙，真实夜间航船感
        local winStripeMat = FlatMaterial(Color(0.18, 0.12, 0.06, 1.0), 0.0, 1.0, Color(1.10, 0.76, 0.38))
        local linerMastLamp = GlowMaterial(Color(0.96, 0.80, 0.44))
        local portRedMat = GlowMaterial(Color(1.08, 0.12, 0.10))
        local starGreenMat = GlowMaterial(Color(0.10, 0.86, 0.36))
        -- V4：砍掉门吊（steelMat/craneLampMat 已删除，不用）
        local pierMat = FlatMaterial(Color(0.076, 0.080, 0.078, 1.0), 0.0, 0.96)
        local pierGlobeMat = FlatMaterial(Color(0.20, 0.16, 0.10, 1.0), 0.0, 0.58, Color(1.05, 0.80, 0.46))

        -- ===== V4 场景：85% 留白重雾，3 个记忆点（灯塔扫光/班轮光带/栈桥三灯）=====
        -- 1. 剪影画天际线：4 片极薄竖板（不是方盒！），只分布在对岸 150° 弧线，高度故意做高——
        --    因为 fogEnd=92m，这些薄板的下半截会完全被雾吃掉，只剩头顶一条起伏的轮廓线
        --    这才是剪影画，不是"几栋楼"
        local skyAngles = {
            math.rad(200), math.rad(232), math.rad(266), math.rad(304),
        }
        local skyHeights = { 18, 26, 22, 16 }  -- 故意拔高，让下半截埋进雾
        BuildThinSilhouettes(scene_, skyAngles, skyHeights, cfg.outer_radius,
            silhouetteMat, beaconRedMat, rand)

        -- 2. 灯塔（V4：一根整锥台，去掉 trim 腰线和分段，让塔身是整体剪影；灯室+扫光保留）
        local lm = data.landmarks
        local lx, lz = lm.lighthouse.x, lm.lighthouse.z
        local towerH = lm.lighthouse.height
        -- 塔身：一根整锥台，不再分 Base/Mid/Top；避免拼接方盒感
        local towerMat = FlatMaterial(Color(0.096, 0.106, 0.112, 1.0), 0.0, 0.94)
        AddPrimitive(scene_, "TowerMono", CylinderGeometry(1.10, 2.40, towerH, 16),
            Vector3(lx, towerH * 0.5, lz), towerMat)
        -- 回廊（只做一条薄平台，不是方盒段）
        AddPrimitive(scene_, "Gallery", CylinderGeometry(1.58, 1.58, 0.18, 14),
            Vector3(lx, towerH - 0.04, lz), towerMat)
        -- 灯室：暖玻璃 + 尖顶帽
        local lampC = lm.lighthouse.color or { 0.86, 0.62, 0.30 }
        local lampMat = FlatMaterial(Color(0.22, 0.18, 0.12, 1.0), 0.0, 0.52,
            Color(lampC[1] * 1.45, lampC[2] * 1.45, lampC[3] * 1.15))
        AddPrimitive(scene_, "LampRoom", CylinderGeometry(0.92, 0.92, 1.55, 10),
            Vector3(lx, towerH + 0.72, lz), lampMat)
        AddPrimitive(scene_, "LampCap", CylinderGeometry(0.14, 1.06, 0.95, 10),
            Vector3(lx, towerH + 1.95, lz), towerMat)
        AddPrimitive(scene_, "LampTip", SphereGeometry(0.16, 8, 6),
            Vector3(lx, towerH + 2.55, lz), GlowMaterial(Color(1.18, 0.90, 0.60)))

        local beaconPos = Vector3(lx, towerH + 0.72, lz)
        local beacon = scene_:CreateChild("Beacon")
        beacon.position = beaconPos
        local beaconLight = beacon:CreateComponent("Light")
        beaconLight.lightType = LIGHT_POINT
        beaconLight.color = Color(0.98, 0.86, 0.66)
        beaconLight.brightness = 5.0
        beaconLight.range = 32
        beaconLight.castShadows = false

        -- 扫海光锥 + 冷白点光（V3 已验证正常，保留）
        beamNode_ = scene_:CreateChild("SweepBeam")
        beamNode_.position = beaconPos
        sweepRad_ = 0
        sweepConeMat_ = FlatMaterial(Color(0.02, 0.03, 0.04, 0.28), 0.0, 1.0, Color(0.28, 0.34, 0.40))
        local sweepPod = beamNode_:CreateChild("SweepPod")
        sweepPod.position = Vector3(11, 0, 0)
        local cone = AddPrimitive(sweepPod, "SweepCone",
            CylinderGeometry(0.22, 3.2, 26, 10),
            Vector3(0, -12.0, 0), sweepConeMat_)
        cone:Roll(38)
        local sweepLight = sweepPod:CreateComponent("Light")
        sweepLight.lightType = LIGHT_POINT
        sweepLight.color = Color(0.82, 0.90, 1.0)
        sweepLight.brightness = 3.0
        sweepLight.range = 20
        sweepLight.castShadows = false

        -- 3. 栈桥（V4 极简：桥面薄板 + 三盏暖灯，去掉 8 根桩柱）
        local pier = lm.pier
        BuildPierMinimal(scene_, pier, pierMat, pierGlobeMat)

        -- 4. 远景回港班轮（V4：剪影薄板 + 三条横向暖光带，没有方盒窗堆砌）
        --    距离拉到 fogEnd 附近，让船体 70% 埋进雾，只剩灯条清晰可见
        local linerAngle = math.rad(108)
        local linerDist = rig.radius + 32   -- 拉远到雾里
        local liner = BuildLinerSilhouette(scene_, linerAngle, linerDist, 24,
            hullMat, cabinMat, winStripeMat, linerMastLamp, portRedMat, starGreenMat)

        -- 5. V4：砍掉门吊（之前 V3 的 crane 已删，少就是多）

        -- 小船 bobbers：只有班轮一艘，随波轻晃
        bobbers_ = {}
        bobbers_[#bobbers_ + 1] = liner

        -- 倒影：V4 做得更少更细——3 条主光带（灯塔暖 / 栈桥黄 / 班轮窗带）+ 两条残月形月影
        local reflTide = GlowMaterial(Color(0.12, 0.088, 0.050))
        local reflPier = GlowMaterial(Color(0.11, 0.082, 0.046))
        local reflLiner = GlowMaterial(Color(0.092, 0.068, 0.040))
        local reflMoon = GlowMaterial(Color(0.044, 0.054, 0.064))
        AddReflection(scene_, "ReflLighthouse", AngleOf(lx, lz), rig.radius + 3, 28, 2.8, reflTide)
        AddReflection(scene_, "ReflPier", AngleOf(pier.x, pier.z), rig.radius + 3, 22, 2.2, reflPier)
        AddReflection(scene_, "ReflLiner", linerAngle, rig.radius + 16, 34, 1.8, reflLiner)
        AddReflection(scene_, "ReflMoonA", math.rad(-58), rig.radius + 4, 30, 1.6, reflMoon)
        AddReflection(scene_, "ReflMoonB", math.rad(-52), rig.radius + 4, 22, 1.1, reflMoon)

        cameraNode_ = scene_:CreateChild("PanoramaCamera")
        cameraNode_.position = Vector3(rig.radius, rig.height, 0)
        cameraComp = cameraNode_:CreateComponent("Camera")
        cameraComp.nearClip = 0.1
        cameraComp.farClip = 300
        cameraComp.fov = rig.fov

        renderer.hdrRendering = true
        renderer:SetNumViewports(1)
        renderer:SetViewport(0, Viewport:new(scene_, cameraComp))

        worldAnchors = {}
        for index, chapter in ipairs(chapters) do
            worldAnchors[index] = {
                id = chapter.id,
                title = chapter.title,
                caption = chapter.caption,
                position = Vector3((chapter.node.u - 0.5) * 56, 2.2, (chapter.node.v - 0.5) * 44),
            }
        end
    end)

    if not okScene then
        scene_ = nil
        cameraNode_ = nil
        cameraComp = nil
        beamNode_ = nil
        bobbers_ = {}
        return false, tostring(sceneErr)
    end
    driftDeg = 0
    paused = false
    selectedChapter = nil
    print("[panorama] entered V4, silhouette-painting night harbor: heavy fog + 4 thin silhouette plates (top only visible) + monolithic lighthouse sweep + 3 pier lamps + liner 3 warm light stripes (no blocky geometry) (budget ~4500 tris)")
    return true
end

function M.Leave()
    if scene_ == nil then return end
    pcall(function()
        renderer:SetNumViewports(0)
        renderer.hdrRendering = false
    end)
    scene_ = nil
    cameraNode_ = nil
    cameraComp = nil
    beamNode_ = nil
    sweepConeMat_ = nil
    bobbers_ = {}
    worldAnchors = {}
    selectedChapter = nil
    paused = false
end

function M.Step(dt)
    if scene_ == nil or not rig then return end
    timeAcc_ = timeAcc_ + dt
    if not paused then
        driftDeg = driftDeg + rig.drift_deg_per_sec * dt
        if driftDeg >= 360 then driftDeg = driftDeg - 360 end
    end
    local rad = math.rad(driftDeg)
    cameraNode_.position = Vector3(
        math.cos(rad) * rig.radius,
        rig.height + math.sin(timeAcc_ * 0.35) * 0.25,
        math.sin(rad) * rig.radius)
    cameraNode_:LookAt(Vector3(0, rig.center_y, 0))
    if beamNode_ then
        sweepRad_ = (sweepRad_ + dt * 0.9) % (math.pi * 2)
        beamNode_.rotation = Quaternion(0, math.deg(sweepRad_), 0)
        if sweepConeMat_ then
            local pulse = 0.72 + 0.28 * math.abs(math.sin(timeAcc_ * 1.7))
            sweepConeMat_:SetShaderParameter("MatEmissiveColor", Variant(Color(0.30 * pulse, 0.36 * pulse, 0.42 * pulse)))
        end
    end
    for _, boat in ipairs(bobbers_) do
        local rock = math.sin(timeAcc_ * 0.8 + boat.phase)
        boat.node.position = Vector3(boat.node.position.x, 0.15 + rock * 0.10, boat.node.position.z)
        -- 基准偏航角：优先取构建时记录的 yaw；否则从 rotation 反推
        -- （UrhoX 的 Quaternion:EulerAngles() 直接返回"度"的 Vector3，不存在 ToEulerAngles 方法）
        local yaw = boat.yaw or boat.node.rotation:EulerAngles().y
        boat.node.rotation = Quaternion(rock * 2.4, yaw, math.cos(timeAcc_ * 0.66 + boat.phase) * 2.0)
    end
end

function M.ProjectNodes(dpr)
    local result = {}
    if scene_ == nil or not cameraComp or not cameraNode_ then return result end
    local camPos = cameraNode_.position
    local fwd = cameraNode_:GetDirection()
    for index, anchor in ipairs(worldAnchors) do
        local rel = anchor.position - camPos
        local visible = rel:DotProduct(fwd) > 0
        local screen = cameraComp:WorldToScreenPoint(anchor.position)
        result[index] = {
            index = index,
            id = anchor.id,
            title = anchor.title,
            caption = anchor.caption,
            x = screen.x / dpr,
            y = screen.y / dpr,
            visible = visible,
            selected = selectedChapter == index,
        }
    end
    return result
end

function M.HitTest(nodes, x, y, slop)
    slop = slop or 30
    local best, bestDist = nil, slop
    for _, node in ipairs(nodes or {}) do
        local dx, dy = node.x - x, node.y - y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist <= bestDist then best, bestDist = node, dist end
    end
    return best
end

function M.SelectChapter(node)
    if node == nil then
        selectedChapter = nil
        paused = false
        return
    end
    selectedChapter = node.index
    paused = true
end

function M.SelectedCaption()
    if selectedChapter == nil then return nil end
    local anchor = worldAnchors[selectedChapter]
    return anchor and anchor.caption or nil
end

return M
