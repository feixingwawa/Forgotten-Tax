-- 将只读正典 YAML 同步到运行时资源目录；内容必须逐字节一致。
local FILES = {
    "Achievement_Registry.yaml",
    "CH00_CH04_State_Contracts.yaml",
    "CH05_FIN_State_Contracts.yaml",
    "Event_Catalog.yaml",
    "Global_State_Registry_Draft.yaml",
}

local function readAll(path)
    local file = assert(File(path, FILE_READ), "Cannot open " .. path)
    assert(file:IsOpen(), "Cannot open " .. path)
    local content = file:ReadString()
    file:Close()
    return content
end

local function writeAll(path, content)
    local file = assert(File(path, FILE_WRITE), "Cannot write " .. path)
    assert(file:IsOpen(), "Cannot write " .. path)
    file:WriteString(content)
    file:Close()
end

function Start()
    local ok, err = pcall(function()
        for _, name in ipairs(FILES) do
            local source = "/workspace/docs/00_治理与正典/state/" .. name
            local target = "/workspace/assets/Data/state/" .. name
            local content = readAll(source)
            writeAll(target, content)
            assert(readAll(target) == content, "Drift after sync: " .. name)
            print("[contracts-sync] " .. name)
        end
    end)
    if not ok then
        print("[contracts-sync] ERROR: " .. tostring(err))
    end
    engine:Exit()
end
