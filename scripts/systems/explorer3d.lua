-- FR-17/FR-18/T2 探索系统骨架：可控角色的章节枢纽（灯下栈桥）首版
-- 遵循 Panorama / Parallax 同一模块范式（SetEnabled / Enter / Leave / Update / DrawHUD）
-- 纯表现层消费者（NFR-09）：禁止 Set/Publish/Eval 叙事状态；一切与剧情运行时的交互（进入 NPC 对话）
-- 只通过 main.lua 暴露的既有运行时接口完成（FR-18 落地时再补）。
--
-- 首轮实现（T2 验收第 1 小步）：
--   1. 「灯下栈桥」首版 walkable：多段矩形含接 + 出界投影贴边滑动（NFR-13 边缘贴边）
--   2. 角色移动：WASD/方向键 → 单位化输入 → 固定 3 m/s（无加速；反向≥120°立即翻转朝向）
--   3. 跟随镜头：固定俯角 55° 平滑跟随（PRD 章节枢纽固定机位，不做自由旋转）
--   4. 占位角色几何：CustomGeometry 圆柱身体+半球头（≤800 tris）
--   5. 枢纽环境首版：栈桥木板路 + 两排栏杆柱 + 两端 NPC 伞棚（≤1000 tris，S3 预算内）
--   6. NPC/任务锚位注册表：RegisterNPC / RegisterTask，HUD 名牌高亮 + 屏幕投影
--   7. 开发激活：Ctrl+Shift+E（主菜单）→ EnterDevHub()；默认不触发，正式流程零影响
--   8. FR-11 关闭档：SetEnabled(false) 立即 Leave，回到 2D
--
-- 下一小步（FR-18 NPC 交互）：锚半径内 Enter 键 → 触发对应 dialogueEntry 分支

local Explorer3D = {}

-- ============================================================
-- 模块级状态
-- ============================================================
local active_ = true          -- SetEnabled 控制；FR-11 关闭档为 false
local scene_ = nil            -- Scene | nil；nil 表示未进入
local cameraNode_ = nil       -- Node | nil
local cameraComp_ = nil       -- Camera | nil
local viewport_ = nil         -- Viewport | nil
local characterNode_ = nil    -- Node | nil
local characterFacing_ = 0    -- rad，世界 -Z 方向为 0；正为绕 Y 左转
local walkables_ = {}         -- 矩形 walkable：{ {min=Vector2(xmin,zmin), max=Vector2(xmax,zmax)} }
local npcs_ = {}              -- NPC 锚位
local tasks_ = {}             -- 任务锚位
local spawnPos_ = Vector3(0, 0, 0)
local cameraLag_ = 0.12       -- 0-1，越大越跟手
local WALK_SPEED = 3.0        -- m/s；PRD 固定步行，无加速
local INTERACT_RADIUS = 2.5   -- m；锚内显示"可交互"高亮
local pendingInteraction_ = nil  -- {id,type} 点击交互请求，由外部轮询取出

-- main.lua 持有真实 NanoVG 上下文；经 SetNvgContext 注入（未注入时 pcall 兜底）
---@type NVGContextWrapper|nil
local vg = nil

-- 点在矩形内判定（与 main.lua 同名辅助保持一致行为；本文件内点击热区使用）
local function PointInRect(px, py, rx, ry, rw, rh)
    return px >= rx and px <= rx + rw and py >= ry and py <= ry + rh
end

-- ============================================================
-- 公共开关（FR-11 联动）
-- ============================================================
function Explorer3D.SetEnabled(value)
    active_ = (value == true)
    if not active_ and scene_ ~= nil then
        Explorer3D.Leave()
    end
end

function Explorer3D.IsEnabled()
    return active_
end

---注入 main.lua 创建的 NanoVG 上下文（点按热区文字测量用）；传 nil 表示运行时已销毁
function Explorer3D.SetNvgContext(ctx)
    vg = ctx
end

function Explorer3D.IsOpen()
    return scene_ ~= nil
end

function Explorer3D.IsActiveNow()
    return scene_ ~= nil
end

-- ============================================================
-- 工具：FlatMaterial / GlowMaterial（复用全景范式，避免外部依赖）
-- ============================================================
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
    m.castShadows = true
    return node
end

-- ============================================================
-- 工具：创建简易角色几何体（CustomGeometry + 圆柱分段 16 × 半球 12）
-- ============================================================
local function BuildCharacterPlaceholder(parent)
    local matBody = FlatMaterial(Color(0.11, 0.18, 0.34, 1.0), 0.05, 0.65)  -- 靛蓝制服
    local matHead = FlatMaterial(Color(0.90, 0.83, 0.74, 1.0), 0.0, 0.80)     -- 肤色占位
    local matShoe = FlatMaterial(Color(0.08, 0.08, 0.10, 1.0), 0.1, 0.75)     -- 皮鞋

    -- 身体：16 段圆柱 h=1.15 r=0.26，底部在 y=0.05
    local body = parent:CreateChild("Body")
    body.position = Vector3(0, 0.625, 0)
    local bodyModel = body:CreateComponent("CustomGeometry")
    bodyModel:SetNumGeometries(1)
    local SEG = 16
    bodyModel:BeginGeometry(0, TRIANGLE_LIST)
    for i = 1, SEG do
        local a0 = (i - 1) / SEG * math.pi * 2
        local a1 = (i % SEG) / SEG * math.pi * 2
        local c0, s0 = math.cos(a0), math.sin(a0)
        local c1, s1 = math.cos(a1), math.sin(a1)
        local r = 0.26
        local hh = 0.575
        -- 侧面两三角
        bodyModel:DefineVertex(Vector3(c0 * r, -hh, s0 * r))
        bodyModel:DefineVertex(Vector3(c1 * r, -hh, s1 * r))
        bodyModel:DefineVertex(Vector3(c0 * r,  hh, s0 * r))
        bodyModel:DefineVertex(Vector3(c1 * r, -hh, s1 * r))
        bodyModel:DefineVertex(Vector3(c1 * r,  hh, s1 * r))
        bodyModel:DefineVertex(Vector3(c0 * r,  hh, s0 * r))
    end
    bodyModel:EndGeometry()
    bodyModel:UpdateBoundingBox()
    bodyModel:SetMaterial(0, matBody) -- CustomGeometry 按 geometry 索引赋材质（不存在 MaterialList 类）
    bodyModel.castShadows = true

    -- 鞋子：两小方块
    AddBox(parent, "ShoeL", Vector3(-0.12, 0.04, 0.16), 0.16, 0.08, 0.26, matShoe)
    AddBox(parent, "ShoeR", Vector3( 0.12, 0.04, 0.16), 0.16, 0.08, 0.26, matShoe)

    -- 头：半球（上半 12 段），y=1.2+
    local headRoot = parent:CreateChild("Head")
    headRoot.position = Vector3(0, 1.35, 0)
    local head = headRoot:CreateChild("HeadDome")
    local headModel = head:CreateComponent("CustomGeometry")
    headModel:SetNumGeometries(1)
    headModel:BeginGeometry(0, TRIANGLE_LIST)
    local R = 0.20
    local LAT = 6
    for lat = 0, LAT - 1 do
        local t0 = lat / LAT
        local t1 = (lat + 1) / LAT
        local y0 = math.cos(math.pi * 0.5 * t0) * R
        local y1 = math.cos(math.pi * 0.5 * t1) * R
        local r0 = math.sin(math.pi * 0.5 * t0) * R
        local r1 = math.sin(math.pi * 0.5 * t1) * R
        for i = 1, SEG do
            local a0 = (i - 1) / SEG * math.pi * 2
            local a1 = (i % SEG) / SEG * math.pi * 2
            local c0, s0 = math.cos(a0), math.sin(a0)
            local c1, s1 = math.cos(a1), math.sin(a1)
            -- 下四边形（两三角）
            headModel:DefineVertex(Vector3(c0 * r0, y0, s0 * r0))
            headModel:DefineVertex(Vector3(c1 * r0, y0, s1 * r0))
            headModel:DefineVertex(Vector3(c0 * r1, y1, s0 * r1))
            headModel:DefineVertex(Vector3(c1 * r0, y0, s1 * r0))
            headModel:DefineVertex(Vector3(c1 * r1, y1, s1 * r1))
            headModel:DefineVertex(Vector3(c0 * r1, y1, s0 * r1))
        end
    end
    headModel:EndGeometry()
    headModel:UpdateBoundingBox()
    headModel:SetMaterial(0, matHead)
    headModel.castShadows = true
end

-- ============================================================
-- 导航网格：walkable 含接 + 出界贴边滑动
-- ============================================================
local function InitWalkables()
    -- 灯下栈桥首版：主通路 24m × 4m（X 轴长，Z 轴窄）+ 左右各一个小停靠区
    walkables_ = {
        { min = Vector2(-12.0, -2.0), max = Vector2(12.0, 2.0) },   -- 主通路
        { min = Vector2(-12.5, -3.5), max = Vector2(-8.5, -1.8) },  -- 西伞棚停靠
        { min = Vector2(  8.5, -3.5), max = Vector2(12.5, -1.8) },  -- 东伞棚停靠
        { min = Vector2( -2.0,  1.8), max = Vector2( 2.0,  5.5) },  -- 中央向南码头
    }
    spawnPos_ = Vector3(0, 0.05, 0)
end

-- 找最近的 walkable 并投影；返回 (Vector2 xz, bool 命中)；含接失败返回 spawnPos.xz
local function ClampToWalkable(x, z)
    local best = nil
    local bestDist = math.huge
    for _, w in ipairs(walkables_) do
        local cx = math.max(w.min.x_, math.min(x, w.max.x_))
        local cz = math.max(w.min.y_, math.min(z, w.max.y_))
        local dx = x - cx
        local dz = z - cz
        local d2 = dx * dx + dz * dz
        if d2 < bestDist then
            bestDist = d2
            best = { x = cx, z = cz }
        end
    end
    if best then return best.x, best.z end
    return spawnPos_.x_, spawnPos_.z_
end

-- ============================================================
-- 锚位注册（FR-18 NPC / FR-19 任务点 结构预留）
-- ============================================================
function Explorer3D.RegisterNPC(id, worldPos, radius, title, dialogueEntryId)
    npcs_[id] = {
        id = id, pos = worldPos:Clone(), radius = radius or 1.0,
        title = title or ("NPC:" .. tostring(id)),
        dialogueEntryId = dialogueEntryId,
        visual = nil,   -- FR-18 时填
    }
end

function Explorer3D.RegisterTaskPoint(id, worldPos, questId, label)
    tasks_[id] = {
        id = id, pos = worldPos:Clone(),
        questId = questId, label = label or ("任务点:" .. tostring(id)),
    }
end

-- 找最近交互目标（返回类型和 id 或 nil）
function Explorer3D.FindNearbyInteractable()
    if not characterNode_ then return nil end
    local cp = characterNode_.position
    local best, bestType, bestDist = nil, nil, INTERACT_RADIUS * INTERACT_RADIUS
    for _, n in pairs(npcs_) do
        local d = (cp.x_ - n.pos.x_) ^ 2 + (cp.z_ - n.pos.z_) ^ 2
        if d < bestDist then bestDist = d; best = n; bestType = "npc" end
    end
    for _, t in pairs(tasks_) do
        local d = (cp.x_ - t.pos.x_) ^ 2 + (cp.z_ - t.pos.z_) ^ 2
        if d < bestDist then bestDist = d; best = t; bestType = "task" end
    end
    return best, bestType
end

-- ============================================================
-- 世界→屏幕投影（HUD 名牌用，返回 {x, y, visible} 或 nil）
-- ============================================================
local function ProjectWorld(v3)
    if not cameraComp_ or not viewport_ then return nil end
    local p = cameraComp_:WorldToScreenPoint(viewport_, v3)
    if p == nil then return nil end
    -- UrhoX: WorldToScreenPoint 通常返回 0..1 或像素坐标；两种都转一下。
    -- 这里通过 viewport_ 的尺寸推导（若返回 0..1 乘上 renderer.viewports 尺寸）
    local x, y = p.x_, p.y_
    -- 若 ≤1.01，则是归一化，按实际 DPR 的逻辑 view 交给 DrawHUD 时处理即可。
    -- 为避免引擎差异，DrawHUD 处再乘 view.w / view.h 做一次安全归一（见 DrawHUD 注释）。
    return { x = x, y = y, raw_was_normalized = (x <= 1.01 and y <= 1.01) }
end

-- ============================================================
-- 场景创建：灯下栈桥首版（T2 第 1 小步验收视觉占位）
-- ============================================================
local function BuildHubGeometry(root)
    local matPlank = FlatMaterial(Color(0.38, 0.26, 0.18, 1.0), 0.0, 0.88)      -- 木板色
    local matRust  = FlatMaterial(Color(0.33, 0.16, 0.12, 1.0), 0.12, 0.75)     -- 锈红金属
    local matCanopyA = FlatMaterial(Color(0.18, 0.28, 0.52, 1.0), 0.0, 0.70)    -- 深蓝伞棚
    local matCanopyB = FlatMaterial(Color(0.55, 0.40, 0.22, 1.0), 0.0, 0.80)    -- 土黄伞棚
    local matWater = FlatMaterial(Color(0.06, 0.11, 0.18, 1.0), 0.0, 0.95)      -- 夜色水面（近栈桥区）

    -- 水面（仅作为地板视觉，不参与行走；比 walkable 略低）
    local water = AddBox(root, "Water", Vector3(0, -0.08, 0), 50.0, 0.02, 30.0, matWater)
    water.components[0].castShadows = false
    if water.components and water.components[1] then
        water.components[1].castShadows = false
    end

    -- 主栈桥路（主通路 + 三个延伸区 直接堆成几块 Box）
    AddBox(root, "Plank-Main",  Vector3( 0,   0.01,  0),    24.0, 0.04,  4.0, matPlank)
    AddBox(root, "Plank-West",  Vector3(-10.5,0.01, -2.65),  4.0, 0.04,  1.7, matPlank)
    AddBox(root, "Plank-East",  Vector3( 10.5,0.01, -2.65),  4.0, 0.04,  1.7, matPlank)
    AddBox(root, "Plank-South", Vector3( 0,   0.01,  3.65),  4.0, 0.04,  3.7, matPlank)

    -- 栏杆柱（主通路两侧，每 3m 一根）
    for x = -12, 12, 3 do
        for _, z in ipairs({ -2.0, 2.0 }) do
            local post = AddBox(root, "Post_" .. x .. "_" .. z, Vector3(x, 0.55, z), 0.08, 1.0, 0.08, matRust)
            -- 顶部帽
            AddBox(root, "Cap_" .. x .. "_" .. z, Vector3(x, 1.08, z), 0.16, 0.06, 0.16, matRust)
        end
    end
    -- 栏杆扶手：两条细条
    AddBox(root, "Rail-ZN", Vector3(0, 0.92, -2.0), 24.0, 0.04, 0.06, matRust)
    AddBox(root, "Rail-ZP", Vector3(0, 0.92,  2.0), 24.0, 0.04, 0.06, matRust)

    -- 西伞棚（梁未 / 报亭风格 NPC 点）
    AddBox(root, "West-Stand", Vector3(-10.5, 0.6, -3.3), 3.0, 1.2, 1.4, matRust)
    AddBox(root, "West-Canopy", Vector3(-10.5, 1.95, -3.1), 3.6, 0.1, 2.4, matCanopyA)
    AddBox(root, "West-Pole1", Vector3(-12.0, 1.3, -4.2), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "West-Pole2", Vector3( -9.0, 1.3, -4.2), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "West-Pole3", Vector3(-12.0, 1.3, -2.0), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "West-Pole4", Vector3( -9.0, 1.3, -2.0), 0.08, 1.4, 0.08, matRust)

    -- 东伞棚（杂货商 NPC 点）
    AddBox(root, "East-Stand", Vector3( 10.5, 0.6, -3.3), 3.0, 1.2, 1.4, matRust)
    AddBox(root, "East-Canopy", Vector3( 10.5, 1.95, -3.1), 3.6, 0.1, 2.4, matCanopyB)
    AddBox(root, "East-Pole1", Vector3(  9.0, 1.3, -4.2), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "East-Pole2", Vector3( 12.0, 1.3, -4.2), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "East-Pole3", Vector3(  9.0, 1.3, -2.0), 0.08, 1.4, 0.08, matRust)
    AddBox(root, "East-Pole4", Vector3( 12.0, 1.3, -2.0), 0.08, 1.4, 0.08, matRust)

    -- 南码头（通向未来登船口 FR-16 的视觉预告）
    for z = 2.0, 5.0, 0.8 do
        AddBox(root, "SPostL_" .. z, Vector3(-2.0, 0.55, z), 0.08, 1.0, 0.08, matRust)
        AddBox(root, "SPostR_" .. z, Vector3( 2.0, 0.55, z), 0.08, 1.0, 0.08, matRust)
    end
    AddBox(root, "SRailL", Vector3(-2.0, 0.92, 3.65), 0.06, 0.04, 3.7, matRust)
    AddBox(root, "SRailR", Vector3( 2.0, 0.92, 3.65), 0.06, 0.04, 3.7, matRust)
end

local function InitScene()
    scene_ = Scene()
    scene_:CreateComponent("Octree")
    scene_:CreateComponent("DebugRenderer")

    -- 预设光照（与全景同 LightGroup/Daytime；夜间实际会偏亮？后续 T4 切到夜间预设，先保证可见）
    local lg = cache:GetResource("XMLFile", "LightGroup/Daytime.xml")
    if lg then
        local lgNode = scene_:CreateChild("LightGroup")
        lgNode:LoadXML(lg:GetRoot())
    end

    -- 摄像机
    cameraNode_ = scene_:CreateChild("HubCamera")
    cameraComp_ = cameraNode_:CreateComponent("Camera")
    cameraComp_.nearClip = 0.1
    cameraComp_.farClip = 300.0
    cameraComp_.fov = 60.0

    viewport_ = Viewport:new(scene_, cameraComp_)
    renderer:SetViewport(0, viewport_)
    renderer.hdrRendering = true

    -- walkable 定义
    InitWalkables()

    -- 环境几何
    local envRoot = scene_:CreateChild("Env")
    BuildHubGeometry(envRoot)

    -- 角色
    characterNode_ = scene_:CreateChild("Character")
    characterNode_.position = spawnPos_:Clone()
    BuildCharacterPlaceholder(characterNode_)
    characterFacing_ = 0

    -- 注册锚点（首版占位 2 NPC + 1 任务点预告，FR-18/19 再接剧情逻辑）
    Explorer3D.RegisterNPC("liangwei_shed", Vector3(-10.5, 0.05, -2.8), 1.6,
        "梁未 · 记者亭", "TBD_FR18_LIANGWEI_HUB")
    Explorer3D.RegisterNPC("grocer", Vector3(10.5, 0.05, -2.8), 1.6,
        "杂货商 · 旧货摊", "TBD_FR18_GROCER_HUB")
    Explorer3D.RegisterTaskPoint("boat_gangway", Vector3(0, 0.05, 5.0),
        "TBD_FR16_BOARDING", "补夜号登船口（建设中）")

    print("[explorer3d] T2 hub scene created (灯下栈桥首版, walkables=" .. #walkables_ .. ", NPCs=2, tasks=1)")
end

-- ============================================================
-- 生命周期：EnterDevHub / Leave
-- ============================================================
function Explorer3D.EnterDevHub()
    if not active_ then
        print("[explorer3d] disabled (graphics=off), ignore EnterDevHub")
        return false
    end
    if scene_ == nil then
        InitScene()
    end
    -- 重置角色到 spawn，镜头立即到位
    characterNode_.position = spawnPos_:Clone()
    characterFacing_ = 0
    local cp = characterNode_.position
    cameraNode_.position = Vector3(cp.x_, cp.y_ + 6.0, cp.z_ + 8.0)
    cameraNode_:LookAt(cp + Vector3(0, 1.0, 0))
    return true
end

function Explorer3D.Leave()
    if scene_ ~= nil then
        scene_:Remove()
        scene_ = nil
    end
    cameraNode_ = nil
    cameraComp_ = nil
    viewport_ = nil
    characterNode_ = nil
    walkables_ = {}
    npcs_ = {}
    tasks_ = {}
    -- 注意：renderer viewport 0 可能仍被 Panorama 或其他场景持有；
    -- 这里不清空，由 HandleRender 的短路顺序保障：只有 Explorer3D.IsActiveNow() 时才是我们接管的帧。
    print("[explorer3d] hub scene left")
end

-- ============================================================
-- 每帧：读输入 + 移动 + 贴边 + 镜头跟随
-- ============================================================
local function ReadInputVector()
    local x, z = 0, 0
    if input:GetKeyDown(KEY_W) or input:GetKeyDown(KEY_UP) then z = z - 1 end
    if input:GetKeyDown(KEY_S) or input:GetKeyDown(KEY_DOWN) then z = z + 1 end
    if input:GetKeyDown(KEY_A) or input:GetKeyDown(KEY_LEFT) then x = x - 1 end
    if input:GetKeyDown(KEY_D) or input:GetKeyDown(KEY_RIGHT) then x = x + 1 end
    local len = math.sqrt(x * x + z * z)
    if len < 1e-4 then return 0, 0, 0 end
    return x / len, z / len, 1
end

function Explorer3D.Update(timeStep)
    if not active_ or scene_ == nil or not characterNode_ then return end
    local ix, iz, moving = ReadInputVector()
    local cp = characterNode_.position

    if moving ~= 0 then
        -- 输入向量在世界坐标系下：+X=右，-Z=前（因为角色初始朝向 -Z，forward 方向）
        local nx = cp.x_ + ix * WALK_SPEED * timeStep
        local nz = cp.z_ + iz * WALK_SPEED * timeStep
        -- 贴边：Clamp 到 walkable（实现 PRD NFR-13 到达边缘贴边滑动）
        local cx, cz = ClampToWalkable(nx, nz)
        cp.x_ = cx
        cp.z_ = cz
        -- 朝向：atan2(iz=forward-component反向, ix=right)，我们直接 atan2(-ix, -iz) 更贴近 facing 定义
        -- facing=0 表示向 -Z（角色正前方），所以角色正前方向量应为 (-sin(facing), 0, -cos(facing))；
        -- 反推当 (ix, iz) 是输入方向（世界坐标位移）：需要世界 forward 与之对齐
        --   world_forward = (ix, 0, iz) 方向；转 facing：
        --     facing = atan2( -ix , -iz )    ——因为 world_forward = (-sin(facing), 0, -cos(facing))
        local targetFacing = math.atan2(-ix, -iz)
        -- 翻转判定：若目标朝向与当前朝向差 ≥ 120°，立即翻转
        local deltaRaw = (targetFacing - characterFacing_)
        -- 归一化到 (-pi, pi]
        while deltaRaw >  math.pi do deltaRaw = deltaRaw - math.pi * 2 end
        while deltaRaw < -math.pi do deltaRaw = deltaRaw + math.pi * 2 end
        if math.abs(deltaRaw) >= (math.pi * 120 / 180) then
            characterFacing_ = targetFacing
        else
            characterFacing_ = characterFacing_ + deltaRaw * math.min(1.0, timeStep * 10.0)
        end
        -- 应用到节点
        characterNode_.rotation = Quaternion(characterFacing_ * 180 / math.pi, Vector3(0, 1, 0))
    end

    -- 镜头跟随：固定俯角的第三人称
    -- 目标位置 = 角色位置 + 向上 6m + 向角色后方 (+Z 方向，因为角色朝 -Z) 8m
    local behind = Vector3(
        math.sin(characterFacing_) * 8.0,
        6.0,
        math.cos(characterFacing_) * 8.0
    )
    local targetPos = Vector3(cp.x_ + behind.x_, cp.y_ + behind.y_, cp.z_ + behind.z_)
    local cur = cameraNode_.position
    -- Lerp：cur + (target - cur) * cameraLag_
    cameraNode_.position = Vector3(
        cur.x_ + (targetPos.x_ - cur.x_) * cameraLag_,
        cur.y_ + (targetPos.y_ - cur.y_) * cameraLag_,
        cur.z_ + (targetPos.z_ - cur.z_) * cameraLag_
    )
    cameraNode_:LookAt(cp + Vector3(0, 1.0, 0))
end

-- ============================================================
-- HUD：NPC 名牌 + 提示（由 main.lua 的 HandleRender 调用，已在 explorer3d 场景后）
-- ============================================================
function Explorer3D.DrawHUD(vg, view, time)
    if scene_ == nil then return end
    local interact, itype = Explorer3D.FindNearbyInteractable()
    -- NPC / 任务名牌
    local function DrawAnchor(pos, title, highlight)
        local top = pos + Vector3(0, 2.4, 0)
        local p = ProjectWorld(top)
        if p == nil then return end
        local sx
        if p.raw_was_normalized then sx = p.x * view.w else sx = p.x end
        local sy
        if p.raw_was_normalized then sy = p.y * view.h else sy = p.y end
        -- 归一化后的点若 y > 1（屏幕外下）或 < 0 就不画
        if sy < 0 or sy > view.h or sx < -50 or sx > view.w + 50 then return end
        -- 名牌底
        nvgFontSize(vg, 12)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local tw = nvgTextBounds(vg, 0, 0, title, nil)
        local half = math.max(60, tw * 0.5 + 16)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, sx - half, sy - 16, half * 2, 28, 4)
        nvgFillColor(vg, nvgRGBA(20, 18, 22, highlight and 235 or 180))
        nvgFill(vg)
        nvgStrokeWidth(vg, highlight and 1.5 or 0.8)
        nvgStrokeColor(vg, nvgRGBA(highlight and 214 or 120, highlight and 160 or 100, highlight and 90 or 80, 255))
        nvgStroke(vg)
        -- 文字
        nvgFillColor(vg, nvgRGBA(highlight and 255 or 225, highlight and 230 or 215, highlight and 195 or 195, 255))
        nvgText(vg, sx, sy - 1, title)
    end
    for _, n in pairs(npcs_) do
        DrawAnchor(n.pos, "NPC  " .. n.title, interact and interact.id == n.id and itype == "npc")
    end
    for _, t in pairs(tasks_) do
        DrawAnchor(t.pos, "★ " .. t.label, interact and interact.id == t.id and itype == "task")
    end

    -- 顶部模式条
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, view.w, 34)
    nvgFillColor(vg, nvgRGBA(18, 20, 26, 190))
    nvgFill(vg)
    nvgFontSize(vg, 14)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(230, 220, 200, 255))
    nvgText(vg, 18, 17, "章节枢纽：灯下栈桥  ·  WASD/方向键移动  ·  ESC 返回  ·  Enter 交互")
    local pulse = 0.5 + 0.5 * math.sin(time * 3.0)
    nvgFillColor(vg, nvgRGBA(180, 140, 80, math.floor(140 + 110 * pulse)))
    nvgText(vg, view.w - 150, 17, "（T2 开发原型）")

    -- 底部交互提示
    if interact then
        local hint = itype == "npc" and ("按 Enter 对话：" .. interact.title)
                                  or ("按 Enter 检查：" .. interact.label)
        local bw = math.max(420, nvgTextBounds(vg, 0, 0, hint, nil) + 80)
        local bx = (view.w - bw) * 0.5
        local by = view.h - 88
        nvgBeginPath(vg)
        nvgRoundedRect(vg, bx, by, bw, 46, 6)
        nvgFillColor(vg, nvgRGBA(30, 22, 18, 230))
        nvgFill(vg)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(220, 170, 90, 235))
        nvgStroke(vg)
        nvgFillColor(vg, nvgRGBA(240, 220, 180, 255))
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgText(vg, view.w * 0.5, by + 23, hint)
    end
end

-- 探索模式下的点击：如果附近有可交互对象，点击底部提示条或名牌也可以进入交互
-- 目前实现：返回 true 表示点击已被探索模式接管，避免漏到后面的 CH01/CH02 case 分支
function Explorer3D.HandleClick(x, y, view)
    if scene_ == nil then return false end
    local interact, itype = Explorer3D.FindNearbyInteractable()
    if interact then
        -- 检测底部交互提示条的点击热区（跟 DrawHUD 里的布局一致）
        local hint = itype == "npc" and ("按 Enter 对话：" .. interact.title)
                                  or ("按 Enter 检查：" .. interact.label)
        local tw = 0
        pcall(function()
            nvgFontSize(vg, 14)
            tw = nvgTextBounds(vg, 0, 0, hint, nil)
        end)
        local bw = math.max(420, tw + 80)
        local bx = (view.w - bw) * 0.5
        local by = view.h - 88
        if PointInRect and PointInRect(x, y, bx, by, bw, 46) then
            -- 设置一个待触发标记，下一帧 Update 时由外部通过 GetPendingInteraction 取出再执行
            pendingInteraction_ = { id = interact.id, type = itype }
            return true
        end
        -- 检测 NPC / 任务名牌的点击热区
        local function ClickAnchor(pos, halfW)
            local top = pos + Vector3(0, 2.4, 0)
            local p = ProjectWorld(top)
            if p == nil then return false end
            local sx = p.raw_was_normalized and (p.x * view.w) or p.x
            local sy = p.raw_was_normalized and (p.y * view.h) or p.y
            if sy < 0 or sy > view.h or sx < -50 or sx > view.w + 50 then return false end
            local half = math.max(60, (halfW or 60) * 0.5 + 16)
            if PointInRect and PointInRect(x, y, sx - half, sy - 16, half * 2, 28) then
                return true
            end
            return false
        end
        if itype == "npc" then
            for _, n in pairs(npcs_) do
                if n.id == interact.id and ClickAnchor(n.pos) then
                    pendingInteraction_ = { id = n.id, type = "npc" }
                    return true
                end
            end
        elseif itype == "task" then
            for _, t in pairs(tasks_) do
                if t.id == interact.id and ClickAnchor(t.pos) then
                    pendingInteraction_ = { id = t.id, type = "task" }
                    return true
                end
            end
        end
    end
    -- 探索模式下的空白点击也吞掉，避免漏到后面的 case 分支
    return true
end

-- 取出并清空调起的交互请求（由 main.lua 轮询调用）
function Explorer3D.TakePendingInteraction()
    local p = pendingInteraction_
    pendingInteraction_ = nil
    return p
end

return Explorer3D
