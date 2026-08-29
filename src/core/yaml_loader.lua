local YamlLoader = {}
local EngineYaml = require("core.yaml")

local function readText(path)
    if cache and cache.GetFile then
        local file = cache:GetFile(path)
        if file and file:IsOpen() then
            local text = file:ReadString()
            file:Close()
            return text
        end
    end
    if io and io.open then
        local ok, file = pcall(io.open, path, "r")
        if ok and file then
            local text = file:read("*a")
            file:close()
            return text
        end
    end
    return nil
end

function YamlLoader.Load(path)
    local text = readText(path)
    if not text then return { ok = false, err = "file not found: " .. tostring(path) } end
    local ok, data = pcall(EngineYaml.parse, text)
    if not ok then return { ok = false, err = tostring(data) } end
    return { ok = true, data = data }
end

return YamlLoader
