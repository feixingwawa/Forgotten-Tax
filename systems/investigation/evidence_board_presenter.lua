-- P3 证据板表现层：只监听 Evidence.*，只读板面，不写状态、不发事件、不做条件求值。
local ArtTokens = require("systems.investigation.art_tokens")
local Presenter = {}
Presenter.__index = Presenter

function Presenter.New(deps)
    local self = setmetatable({ bus = deps.bus, evidence_store = deps.evidence_store, ui = deps.ui, tokens = ArtTokens, board = nil }, Presenter)
    local function refresh() self.board = self.evidence_store:GetBoard() end
    self.bus:Subscribe("Evidence.CarriedOut", refresh)
    if self.bus.contract.events["Evidence.ContradictionMarked"] then self.bus:Subscribe("Evidence.ContradictionMarked", refresh) end
    return self
end

function Presenter:Render()
    local board = self.board or self.evidence_store:GetBoard()
    if self.ui and self.ui.SetEvidenceBoard then self.ui:SetEvidenceBoard(board, self.tokens) end
    return { board = board, tokens = self.tokens }
end

return Presenter
