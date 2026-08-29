-- FR-12 add-on：章节间过场视频播放（WASM 视频优先，失败逐级回落）
--
-- 设计（遵循 engine-docs/recipes/video.md 权威约束）：
--   ✅ 能力检查：urhox-libs/Video 的 Video.isSupported（检查全局 VideoPlayer 绑定类，
--      仅 WASM 平台可用）+ JS 桥探测，全程零引擎错误日志。
--   ✅ 播放方式：官方 Video.VideoPlayer Widget（挂在 UI 系统上渲染），禁止
--      CreateComponent("VideoPlayer") 组件盲试，也禁止 NanoVG 裸搓。
--   回落链：Widget → Plan D（HTML5 <video> overlay，JS 桥）→ 返回 false 由外部回落 3D 全景。
--
-- 修复记录（2026-08-27，TapTap 错误报告 unknown component type）：旧实现用
--   pcall(CreateComponent(name)) 盲试 6 个不存在的视频组件名 + 探测失败后仍执行
--   CreateComponent(nil)，每次都会被引擎记为 ERROR："Could not create unknown component
--   type XXXXXXXX"（6 个哈希对应 VideoPlayer/MediaPlayer/BinkPlayer/MoviePlayer/
--   TheoraPlayer/WebMoviePlayer；00000000 对应空类型）。本版彻底移除这两条路径。

local M = {}

-- ============================================================
-- 状态
-- ============================================================
local playing_ = false
local path_ = nil          ---@type string|nil
local onFinish_ = nil      ---@type fun()|nil
local elapsed_ = 0
local duration_ = 0

-- Widget 模式状态（官方 Video.VideoPlayer）
local vpWidget_ = nil      ---@type VideoPlayerWidget|nil
local uiRoot_ = nil        ---@type Widget|nil
local widgetFailed_ = false    -- onLoadError / 构建失败的异步标记，由 Step 处理回落
local endedFlag_ = false       -- onEnded 后置位，下一帧 Step 统一收尾（避免在渲染回调中拆树）

-- Plan D（HTML5 <video> overlay）状态
local jsMode_ = false
local jsVidId_ = "ft_vt_vid_" .. tostring(math.floor(100000 + math.random() * 900000))

-- ============================================================
-- 依赖探测（require 一次；Video.isSupported 仅在 WASM 上为 true）
-- ============================================================
local okUI, UIMod = pcall(require, "urhox-libs/UI")
local okVideo, VideoMod = pcall(require, "urhox-libs/Video")

local function WasmVideoAvailable()
    if not (okVideo and type(VideoMod) == "table") then return false end
    return VideoMod.isSupported == true or type(VideoPlayer) ~= "nil"
end

local uiInitialized_ = false

-- 本项目 assets/Fonts 只打包了 NotoSansSC-Black.ttf；内置 default-dark 主题声明的
-- Regular/Bold 字体在本项目缺失，会触发 nvgCreateFont 的 ERROR 日志。
-- 这里继承 default-dark 并把字体覆盖为项目实际存在的文件。
local VIDEO_UI_FONT_PATH = "Fonts/NotoSansSC-Black.ttf"

---@return string|table themeArg
local function BuildVideoUITheme()
    local okTheme, ThemeCore = pcall(require, "urhox-libs/UI/Core/Theme")
    if not (okTheme and type(ThemeCore) == "table") then return "default-dark" end
    local okGet, darkTheme = pcall(function() return ThemeCore.GetRegisteredTheme("default-dark") end)
    if not (okGet and type(darkTheme) == "table") then return "default-dark" end
    local merged = {}
    for k, v in pairs(darkTheme) do merged[k] = v end
    merged.fonts = {
        { family = "sans", weights = { normal = VIDEO_UI_FONT_PATH, bold = VIDEO_UI_FONT_PATH } },
    }
    return merged
end

---@return boolean
local function EnsureUI()
    if uiInitialized_ then return true end
    if not okUI or not WasmVideoAvailable() then return false end
    local okInit, initErr = pcall(function()
        UIMod.Init({
            theme = BuildVideoUITheme(),
            scale = UIMod.Scale.DEFAULT,
        })
    end)
    if not okInit then
        print("[video-transition] UI.Init failed: " .. tostring(initErr))
        return false
    end
    uiInitialized_ = true
    return true
end

-- ============================================================
-- Plan D：JS 桥 + HTML5 <video> 全屏覆盖层（Web 端通用后备）
-- ============================================================
local function TryExecJS(jsCode)
    -- 枚举常见 UrhoX/Urho3D JS 执行入口
    local apis = {
        function() return engine:ExecuteJS(jsCode) end,
        function() return engine:ExecuteJavaScript(jsCode) end,
        function()
            -- 自由函数形式 ExecuteJS(code)：可选绑定，经 _G 动态查找
            local gFn = rawget(_G, "ExecuteJS")
            if type(gFn) ~= "function" then error("global ExecuteJS missing") end
            return gFn(jsCode)
        end,
        function()
            -- 命名空间形式 JavaScript.Exec(code)：可选绑定，经 _G 动态查找
            local jsApi = rawget(_G, "JavaScript")
            if type(jsApi) ~= "table" or type(jsApi.Exec) ~= "function" then error("JavaScript.Exec missing") end
            return jsApi.Exec(jsCode)
        end,
        function()
            if type(ui) == "table" and ui.root and type(ui.root.EvalJS) == "function" then return ui.root:EvalJS(jsCode) end
            error("ui.root.EvalJS missing")
        end,
    }
    local lastErr = ""
    for i = 1, #apis do
        local ok, val = pcall(apis[i])
        if ok then return true, val end
        lastErr = tostring(val)
    end
    return false, lastErr
end

local function JsPathCandidate(rawPath)
    -- UrhoX assets 在远程构建后会映射到 CDN/缓存 URL，多形态枚举
    return {
        rawPath,
        "assets/" .. rawPath,
        "./assets/" .. rawPath,
        "file:///assets/" .. rawPath,
    }
end

---JSON 字符串安全转义（仅用于注入 <script> 片段内的路径字面量）
local function JsonEscape(s)
    s = tostring(s)
    s = s:gsub("\\", "\\\\")
    s = s:gsub("\"", "\\\"")
    s = s:gsub("\n", "\\n")
    s = s:gsub("\r", "\\r")
    s = s:gsub("\t", "\\t")
    return "\"" .. s .. "\""
end

---@param videoPath string
---@return boolean
local function TryPlanDOverlay(videoPath)
    local okProbe = TryExecJS("(function(){return true;})()")
    if not okProbe then
        print("[video-transition] Plan D unavailable: no JS bridge on this platform")
        return false
    end

    for _, p in ipairs(JsPathCandidate(videoPath)) do
        -- 创建并显示全屏 <video> overlay：
        --  - z-index 顶置、object-fit:cover、muted 自动播放政策要求、playsinline 内嵌播放
        --  - 结束/出错时移除 DOM；点击快进到临近结尾
        --  - 暴露 window.__ftVT 给 Lua Step 轮询
        local js = ([[
(function(){
  try {
    var old = document.getElementById('%s');
    if (old) { old.parentNode.removeChild(old); }
    var v = document.createElement('video');
    v.id = '%s';
    v.src = %s;
    v.muted = true;
    v.playsInline = true;
    v.setAttribute('playsinline', '');
    v.setAttribute('webkit-playsinline', '');
    v.preload = 'auto';
    v.style.cssText = 'position:fixed;left:0;top:0;width:100vw;height:100vh;z-index:2147483646;background:#000;object-fit:cover;display:block;outline:none;border:0;cursor:pointer;';
    document.body.appendChild(v);
    var ended = false;
    var cleanup = function() {
      if (ended) return;
      ended = true;
      try { v.pause(); } catch(e) {}
      if (v.parentNode) v.parentNode.removeChild(v);
    };
    v.addEventListener('ended', cleanup, { once:true });
    v.addEventListener('error', function(){ cleanup(); window.__vtLastErr = 'error-event'; }, { once:true });
    v.addEventListener('click', function(){ v.currentTime = Math.max(0, (v.duration||0) - 0.05); });
    window.__ftVT = { id:'%s', cleanup:cleanup };
    var pr = v.play();
    if (pr && typeof pr.catch === 'function') {
      pr.catch(function(e){
        cleanup();
        window.__vtLastErr = 'play-promise: ' + (e && e.message || e);
      });
    }
    return 'OK';
  } catch(e) {
    return 'EXCEPTION: ' + (e && e.message || e);
  }
})();
        ]]):format(jsVidId_, jsVidId_, JsonEscape(p), jsVidId_)

        local execOk, execVal = TryExecJS(js)
        if execOk and tostring(execVal) == "OK" then
            print("[video-transition] Plan D: HTML5 <video> overlay started (path=" .. p .. ")")
            return true
        end
        print("[video-transition] Plan D attempt failed (path=" .. p .. ") execOk="
            .. tostring(execOk) .. " val=" .. tostring(execVal))
    end
    return false
end

local function StopPlanDOverlay()
    TryExecJS([[
(function(){
  try {
    var h = window.__ftVT;
    if (h && typeof h.cleanup === 'function') h.cleanup();
    window.__ftVT = null;
    return 'OK';
  } catch(e) { return 'ERR: ' + (e && e.message || e); }
})();
    ]])
end

local function PollPlanDOverlay(finishedOut)
    -- finishedOut 为表 {value=bool}，供 Lua 端读写
    local pollJs = ([[
(function(){
  try {
    var v = document.getElementById('%s');
    if (!v) return 'NO-DOM';
    var ended = v.ended ? 1 : 0;
    var dur = isFinite(v.duration) ? (+v.duration) : 0;
    var cur = isFinite(v.currentTime) ? (+v.currentTime) : 0;
    var err = (window.__vtLastErr || '');
    window.__vtLastErr = null;
    return 'OK|' + ended + '|' + dur + '|' + cur + '|' + err;
  } catch(e) { return 'EX:' + (e&&e.message||e); }
})();
    ]]):format(jsVidId_)
    local pok, pval = TryExecJS(pollJs)
    if not pok then return end
    local s = tostring(pval or "")
    if s == "NO-DOM" then
        -- DOM 已被用户点掉/移除 → 视为已结束
        finishedOut.value = true
        return
    end
    local parts = {}
    for seg in string.gmatch(s, "([^|]+)") do parts[#parts + 1] = seg end
    if parts[1] == "OK" then
        local ended = parts[2] == "1"
        local dur = tonumber(parts[3]) or 0
        local cur = tonumber(parts[4]) or 0
        local err = parts[5] or ""
        if ended and elapsed_ > 0.6 then finishedOut.value = true end
        if #err > 0 then
            print("[video-transition] JS mode video error: " .. err)
            -- 出错但不立刻 finished，兜底超时会接管
        end
        if dur > 0 and cur >= dur - 0.05 then finishedOut.value = true end
    end
end

-- ============================================================
-- Widget 模式：构建全屏根 + VideoPlayer，成功返回 true
-- ============================================================
---@param videoPath string
---@return boolean
local function StartWidgetPlayback(videoPath)
    if not EnsureUI() then return false end

    local okBuild, widgetOrErr = pcall(function()
        local player = VideoMod.VideoPlayer {
            id = "ft_video_transition",
            src = videoPath,
            width = "100%",
            height = "100%",
            autoPlay = true,
            loop = false,
            muted = true,
            objectFit = "cover",
            backgroundColor = { 0, 0, 0, 255 },
            onEnded = function(self)
                endedFlag_ = true
            end,
            onLoadError = function(self, errorCode, errorName)
                print("[video-transition] widget load error " .. tostring(errorCode)
                    .. ": " .. tostring(errorName))
                widgetFailed_ = true
            end,
        }
        return player
    end)

    ---@type VideoPlayerWidget|nil
    local widget = nil
    if okBuild then widget = widgetOrErr end
    if widget == nil then
        print("[video-transition] failed to build Video.VideoPlayer widget: "
            .. tostring(widgetOrErr))
        return false
    end

    -- 全屏透明覆盖层：拦截点击并直接跳过（VideoPlayer 自带点击是暂停切换，不符合过场语义）
    local skipOverlay = UIMod.Panel {
        id = "ft_video_skip_overlay",
        position = "absolute", left = 0, top = 0, right = 0, bottom = 0,
        pointerEvents = "auto",
        onClick = function(w, ev)
            M.Skip()
        end,

        UIMod.Label {
            text = "点击跳过",
            fontSize = 14,
            fontColor = { 225, 215, 195, 160 },
            position = "absolute",
            right = 24, bottom = 20,
            pointerEvents = "none",
        },
    }

    local okRoot, rootOrErr = pcall(function()
        return UIMod.Panel {
            id = "ft_video_root",
            width = "100%", height = "100%",
            backgroundColor = { 0, 0, 0, 255 },
            pointerEvents = "box-none",
            widget,
            skipOverlay,
        }
    end)
    ---@type Widget|nil
    local root = nil
    if okRoot then root = rootOrErr end
    if root == nil then
        print("[video-transition] failed to build video root panel: " .. tostring(rootOrErr))
        pcall(function() widget:Destroy() end)
        return false
    end

    vpWidget_ = widget
    uiRoot_ = root
    pcall(function()
        UIMod.SetRoot(root)
    end)
    return true
end

---销毁 widget 与根容器（幂等；顺序：停播 → 销毁子树 → 清空 root 引用）
local function DestroyWidgetRoot()
    if not (okUI and uiInitialized_) then
        vpWidget_ = nil
        uiRoot_ = nil
        return
    end
    pcall(function()
        if uiRoot_ then
            -- 先从 UI 系统摘除引用，避免后续帧继续遍历已销毁树
            UIMod.SetRoot(nil)
        end
        if vpWidget_ then
            vpWidget_:Destroy()   -- 内部 Stop + 释放 NanoVG 句柄/C++ 播放器，幂等
        end
        if uiRoot_ and uiRoot_.Destroy then
            uiRoot_:Destroy()
        end
    end)
    vpWidget_ = nil
    uiRoot_ = nil
end

-- ============================================================
-- 公共开关
-- ============================================================
function M.IsSupported()
    -- 官方能力检查：WASM VideoPlayer 绑定或 JS 桥二选一即可；
    -- 全程零 CreateComponent 盲试，不产生任何引擎错误日志。
    return WasmVideoAvailable() or TryExecJS("(function(){return 1;})()")
end

---进入章节过场视频
---@param videoPath string 资源相对路径，如 "video/xxx.mp4"（assets/ 为资源根，不加前缀）
---@param onFinish fun() 结束/跳过后回调（外部用它退出过场态）
---@param options? table {durationSec?: number}
---@return boolean, string?
function M.Enter(videoPath, onFinish, options)
    if not videoPath then return false, "no video path" end
    M.Leave()

    options = options or {}
    duration_ = tonumber(options.durationSec) or 0
    path_ = videoPath
    onFinish_ = onFinish
    elapsed_ = 0
    widgetFailed_ = false
    endedFlag_ = false
    jsMode_ = false

    -- 第一优先：官方 Video.VideoPlayer Widget（WASM）
    if StartWidgetPlayback(videoPath) then
        playing_ = true
        print("[video-transition] playing via Video.VideoPlayer widget: " .. videoPath)
        return true
    end

    -- 第二优先：HTML5 <video> overlay（Web 平台通用后备）
    if TryPlanDOverlay(videoPath) then
        jsMode_ = true
        playing_ = true
        elapsed_ = 0
        return true
    end

    local errMsg = "video playback unavailable on this runtime (no WASM VideoPlayer, no JS bridge)"
    print("[video-transition] init failed: " .. errMsg)
    M.Leave()
    return false, errMsg
end

function M.IsOpen()
    return playing_ == true
end

---立即结束并触发 onFinish 回调
function M.Skip()
    if not playing_ then return end
    playing_ = false
    local cb = onFinish_
    onFinish_ = nil
    M.Leave()
    if cb then
        local okCb, cbErr = pcall(cb)
        if not okCb then print("[video-transition] onFinish callback error: " .. tostring(cbErr)) end
    end
end

function M.Leave()
    if jsMode_ then
        StopPlanDOverlay()
        jsMode_ = false
    end
    DestroyWidgetRoot()
    playing_ = false
    path_ = nil
    onFinish_ = nil
    elapsed_ = 0
    widgetFailed_ = false
    endedFlag_ = false
end

---每帧驱动；负责 onEnded 收尾、加载失败回落 Plan D、兜底超时
function M.Step(dt)
    if not playing_ then return end
    elapsed_ = elapsed_ + (dt or 0)

    -- Widget 异步加载失败 → 尝试切 Plan D；无法兜底则结束过场（外部回落 3D 全景等表现）
    if widgetFailed_ and not jsMode_ then
        widgetFailed_ = false
        DestroyWidgetRoot()
        if TryPlanDOverlay(path_) then
            jsMode_ = true
            elapsed_ = 0
            print("[video-transition] switched to HTML5 overlay after widget failure")
            return
        end
        print("[video-transition] all plans exhausted after load failure; ending transition")
        M.Skip()
        return
    end

    local finished = false
    local finishedBox = { value = false }

    if endedFlag_ and elapsed_ > 0.3 then
        finished = true
    elseif jsMode_ then
        PollPlanDOverlay(finishedBox)
        finished = finishedBox.value
    elseif vpWidget_ ~= nil then
        -- 播放中状态丢失且超过自动播就绪窗口（首次 AsyncLoad 就绪需要时间，放宽到 2s）
        local isPlaying = false
        pcall(function() isPlaying = vpWidget_:IsPlaying() end)
        if (not isPlaying) and elapsed_ > 2.0 then finished = true end
    end

    -- 兜底超时（所有模式通用）
    if (not finished) and duration_ > 0 and elapsed_ >= duration_ + 0.4 then
        finished = true
    end

    if finished then
        print("[video-transition] finished after " .. string.format("%.1fs", elapsed_)
            .. " (jsMode=" .. tostring(jsMode_) .. ")")
        M.Skip()
    end
end

return M
