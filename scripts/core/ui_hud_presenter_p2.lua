-- P2 表现层：只订阅事件、读取状态，不做条件判断或状态/事件写入。
-- NFR-08：基准 FT_REF_01_调查HUD.png 与 ch01_ui_reference_market.png。
local ArtTokens = require("systems.presentation.art_tokens")
local Presenter = {}
Presenter.__index = Presenter

function Presenter.New(deps)
    local self = setmetatable({ store = deps.store, bus = deps.bus, ui = deps.ui, tokens = ArtTokens, hud = { speaker = "", text = "", choices = {}, notice = nil } }, Presenter)
    self.bus:Subscribe("Dialogue.NodeChanged", function(payload) self.hud.speaker = payload.speaker or ""; self.hud.text = payload.text or "" end)
    self.bus:Subscribe("Dialogue.ChoicesShown", function(payload) self.hud.choices = payload.choices or {} end)
    return self
end

function Presenter:Render()
    if self.ui and self.ui.SetHud then self.ui:SetHud(self.hud, self.tokens) end
    return { hud = self.hud, tokens = self.tokens }
end

return Presenter
