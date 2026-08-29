-- 无头叙事内核测试入口：仅加载纯 Lua 模块，不创建渲染对象。
function Start()
    local ok, result = pcall(function()
        return require("Tests.NarrativeCoreTests")()
    end)
    if not ok then
        print("[NarrativeTests] ERROR: " .. tostring(result))
    elseif result ~= 0 then
        print("[NarrativeTests] FAILED: " .. tostring(result))
    end
    engine:Exit()
end
