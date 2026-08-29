local UI = require("urhox-libs/UI")

---@type Scene
local scene_ = nil
local ui_root_ = nil

local core_placeholders = {
    "src/core/yaml_loader.lua",
    "src/core/contract_loader.lua",
    "src/core/state_store.lua",
    "src/core/event_bus.lua",
    "src/core/condition_evaluator.lua",
    "src/core/result_committer.lua",
}

local contract_sources = {
    "docs/00_治理与正典/state/Global_State_Registry_Draft.yaml",
    "docs/00_治理与正典/state/CH00_CH04_State_Contracts.yaml",
    "docs/00_治理与正典/state/CH05_FIN_State_Contracts.yaml",
    "docs/00_治理与正典/state/Event_Catalog.yaml",
    "docs/00_治理与正典/state/Achievement_Registry.yaml",
}

local function create_welcome_hud()
    local tokens = {
        bg = "#0A0E14",
        structural = "#A8E6C8",
        body_text = "#F0E6D2",
        contradiction = "#E8A87C",
    }
    UI.Init({ theme = "default-dark", scale = UI.Scale.DEFAULT })
    ui_root_ = UI.Panel {
        width = "100%", height = "100%", flexDirection = "column",
        justifyContent = "center", alignItems = "center",
        backgroundColor = tokens.bg,
        children = {
            UI.Label { text = "《遗忘税》", fontSize = 34, fontColor = { 240, 230, 210, 255 } },
            UI.Label { text = "Canon R1 · Schema 1.1.0", fontSize = 16, fontColor = { 168, 230, 200, 255 } },
            UI.Label { text = "P0 骨架已就绪，P1 核心运行时待 TDD 实现", fontSize = 14, fontColor = { 232, 168, 124, 255 } },
        },
    }
    UI.SetRoot(ui_root_)
end

function Start()
    scene_ = Scene()
    scene_:CreateComponent("Octree")
    print("《遗忘税》P0 Start：Canon R1 / Schema 1.1.0")
    for _, path in ipairs(core_placeholders) do print("待 P1 TDD 实现：" .. path) end
    for _, path in ipairs(contract_sources) do print("契约真源：" .. path) end
    create_welcome_hud()
end

function Stop()
    UI.Shutdown()
    ui_root_ = nil
    scene_ = nil
end
