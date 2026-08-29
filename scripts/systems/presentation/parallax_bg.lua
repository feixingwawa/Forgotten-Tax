local M = {}

local LAYERS = {
    { key = "far", path = "image/ft_parallax_skyline_far_20260825155517.png", amp = 0.005, alpha = 255 },
    { key = "mid", path = "image/ft_parallax_city_mid_20260825155517.png", amp = 0.012, alpha = 250 },
    { key = "near", path = "image/ft_parallax_foreground_near_20260825155517.png", amp = 0.025, alpha = 255 },
}

local SOURCE_ASPECT = 16 / 9
local PARTICLE_COUNT = 26
local EASE_RATE = 6.0

-- 运动/倾斜感知（FR-15 add-on）：陀螺仪/加速度计驱动，幅度略大于指针，更自然
local MOTION_AMP_X = 1.4   -- 设备倾斜到视差偏移的倍率（比指针 1.0 大一点更有体感）
local MOTION_AMP_Y = 1.1
local MOTION_DEADZONE = 0.06   -- 小于这个值当作静止防抖
local MOTION_MAX = 1.0   -- 归一化后 clamp 边界

local enabled = true
local loaded = false
local handles = {}
local pointer = { x = 0, y = 0, fresh = false }      -- 指针/触摸目标
local motion  = { x = 0, y = 0, fresh = false }      -- 陀螺仪目标
local target = { x = 0, y = 0 }                       -- 混合后最终目标
local current = { x = 0, y = 0 }

local function Wrap01(value)
    return value - math.floor(value)
end

local function ClampAxis(value)
    if value > 1 then return 1 elseif value < -1 then return -1 end
    return value
end

local function Deadzone(v, dz)
    if math.abs(v) < dz then return 0 end
    local sign = v > 0 and 1 or -1
    return sign * (math.abs(v) - dz) / (1 - dz)
end

local function CoverRect(view, marginX, marginY, shiftX, shiftY)
    local drawW = view.w + marginX * 2
    local drawH = view.h + marginY * 2
    local offsetX = -marginX
    local offsetY = -marginY
    local rectAspect = drawW / drawH
    if rectAspect > SOURCE_ASPECT then
        local h = drawW / SOURCE_ASPECT
        offsetY = offsetY + (drawH - h) * 0.5
        drawH = h
    else
        local w = drawH * SOURCE_ASPECT
        offsetX = offsetX + (drawW - w) * 0.5
        drawW = w
    end
    return offsetX + shiftX, offsetY + shiftY, drawW, drawH
end

function M.SetEnabled(value)
    enabled = value and true or false
end

function M.IsEnabled()
    return enabled
end

function M.Ensure(vgContext)
    if loaded or not vgContext then return loaded end
    for index = 1, #LAYERS do
        local layer = LAYERS[index]
        handles[layer.key] = nvgCreateImage(vgContext, layer.path, 0)
    end
    loaded = true
    return true
end

function M.Shutdown(vgContext)
    if not vgContext then return end
    for key, handle in pairs(handles) do
        if handle and handle > 0 then nvgDeleteImage(vgContext, handle) end
    end
    for key in pairs(handles) do handles[key] = nil end
    loaded = false
end

-- 指针驱动（桌面鼠标 + 手机单点触控）
function M.UpdatePointer(view, px, py)
    local nx, ny = 0, 0
    if view.w > 0 then nx = (px / view.w - 0.5) * 2 end
    if view.h > 0 then ny = (py / view.h - 0.5) * 2 end
    pointer.x = ClampAxis(nx)
    pointer.y = ClampAxis(ny)
    pointer.fresh = true
end

-- 陀螺仪/加速度计驱动（手机体感，tiltX/tiltY 建议已归一化到 -1..1）
-- 典型来源：input.acceleration (x/z 方向 g 值) 或 input.gyroscope 积分
function M.UpdateMotion(view, tiltX, tiltY)
    local nx = ClampAxis(Deadzone(tiltX, MOTION_DEADZONE)) * MOTION_AMP_X
    local ny = ClampAxis(Deadzone(tiltY, MOTION_DEADZONE)) * MOTION_AMP_Y
    nx = ClampAxis(nx); ny = ClampAxis(ny)
    if math.abs(nx) > MOTION_MAX then nx = MOTION_MAX * (nx > 0 and 1 or -1) end
    if math.abs(ny) > MOTION_MAX then ny = MOTION_MAX * (ny > 0 and 1 or -1) end
    motion.x = nx
    motion.y = ny
    motion.fresh = true
end

-- 每帧：若 motion 有数据优先用 motion（手机体感更沉浸），否则用 pointer；
-- 两者都没有就 target 保持零，避免上一帧的 old motion 卡着偏移
function M.Step(dt)
    if not dt or dt <= 0 then return end
    if motion.fresh then
        target.x = motion.x
        target.y = motion.y
    elseif pointer.fresh then
        target.x = pointer.x
        target.y = pointer.y
    else
        target.x = target.x * (1 - math.exp(-3.0 * dt))  -- 无输入时缓慢回中
        target.y = target.y * (1 - math.exp(-3.0 * dt))
    end
    motion.fresh = false
    pointer.fresh = false
    local k = 1 - math.exp(-EASE_RATE * dt)
    current.x = current.x + (target.x - current.x) * k
    current.y = current.y + (target.y - current.y) * k
end

local function DrawParticles(vgContext, view, time)
    for index = 1, PARTICLE_COUNT do
        local fx = ((index * 73) % 97) / 97
        local fy = ((index * 137) % 89) / 89
        local speed = 0.018 + (((index * 29) % 13) / 13) * 0.028
        local x = Wrap01(fx + time * speed)
        local y = Wrap01(fy - time * speed * 0.55)
        local twinkle = 0.35 + 0.65 * math.abs(math.sin(time * (0.7 + (index % 5)) + index))
        nvgBeginPath(vgContext)
        nvgCircle(vgContext, x * view.w, y * view.h, 1.1 + (index % 3) * 0.6)
        nvgFillColor(vgContext, nvgRGBA(212, 182, 138, math.floor(64 * twinkle)))
        nvgFill(vgContext)
    end
end

function M.Draw(vgContext, view, time)
    if not enabled or not loaded or not vgContext then return false end
    if view.w <= 0 or view.h <= 0 then return false end
    local available = 0
    for index = 1, #LAYERS do
        local handle = handles[LAYERS[index].key]
        if handle and handle > 0 then available = available + 1 end
    end
    if available == 0 then return false end
    for index = 1, #LAYERS do
        local layer = LAYERS[index]
        local handle = handles[layer.key]
        if handle and handle > 0 then
            local shiftX = -current.x * layer.amp * view.w
            local shiftY = -current.y * layer.amp * view.h * 0.6
            local marginX = layer.amp * view.w + 2
            local marginY = layer.amp * view.h + 2
            local x, y, w, h = CoverRect(view, marginX, marginY, shiftX, shiftY)
            nvgBeginPath(vgContext)
            nvgRect(vgContext, x, y, w, h)
            nvgFillPaint(vgContext, nvgImagePatternTinted(vgContext, x, y, w, h, 0, handle, nvgRGBA(255, 255, 255, layer.alpha)))
            nvgFill(vgContext)
        end
    end
    DrawParticles(vgContext, view, time)
    return true
end

return M
