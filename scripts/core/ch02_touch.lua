local CH02Touch = {}

local function add(list, x, y, w, h, action, index)
    list[#list + 1] = { x = x, y = y, w = w, h = h, action = action, index = index }
end

local function compact(viewW, viewH)
    return (viewW or 0) < 1000 or (viewH or 0) < 520
end

function CH02Touch.casePanelRect(viewW, viewH)
    local panelW = math.min((viewW or 0) - 80, 1000)
    local panelH = math.min((viewH or 0) - 90, 570)
    if compact(viewW, viewH) then
        panelW = math.max(520, (viewW or 0) - 24)
        panelH = math.max(300, (viewH or 0) - 16)
    end
    return ((viewW or 0) - panelW) * 0.5, ((viewH or 0) - panelH) * 0.5, panelW, panelH
end

function CH02Touch.layout(state, viewW, viewH)
    local px, py, pw, ph = CH02Touch.casePanelRect(viewW, viewH)
    local tight = compact(viewW, viewH)
    local buttonH = tight and 28 or 40
    local buttonY = py + ph - (tight and 36 or 58)
    local contentTop = py + (tight and 62 or 108)
    local cards, extras = {}, {}
    local node = state and state.node
    if node == "T01" then
        for i = 1, 3 do
            add(cards, px + 24, contentTop + (i - 1) * (tight and 62 or 92), pw - 48, tight and 54 or 82, "entry", i)
        end
    elseif node == "T01_FEEDBACK" then
        add(cards, px + 24, contentTop, pw - 48, tight and 80 or 110, "entry", 0)
        add(extras, px + 28, buttonY, pw - 56, buttonH, "foyer", 0)
    elseif node == "T02" then
        local colW = (pw - 70) / 2
        for i = 1, 7 do
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            add(cards, px + 24 + col * (colW + 22), contentTop + row * (tight and 48 or 72), colW, tight and 42 or 64, "foyerPoint", i)
        end
        add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
    elseif node == "T02_CEN" then
        for i = 1, 3 do
            add(cards, px + 24, contentTop + (i - 1) * (tight and 62 or 92), pw - 48, tight and 54 or 82, "cen", i)
        end
    elseif node == "T02_READY" then
        add(extras, px + 28, buttonY, pw - 56, buttonH, "auction", 0)
    elseif node == "T00" then
        add(extras, px + 28, buttonY, pw - 56, buttonH, "ticket", 0)
    elseif node == "T03" then
        add(extras, px + 28, buttonY, pw - 56, buttonH, "auctionBeat", 0)
    elseif node == "T04" then
        local colW = (pw - 70) / 3
        for i = 1, 3 do
            add(cards, px + 24 + (i - 1) * (colW + 11), contentTop, colW, tight and 96 or 168, "claim", i)
        end
        add(extras, px + 24, contentTop + (tight and 108 or 184), (pw - 70) / 2, tight and 28 or 36, "tangFollow", 0)
        add(extras, px + 24 + (pw - 70) / 2 + 22, contentTop + (tight and 108 or 184), (pw - 70) / 2, tight and 28 or 36, "cenFollow", 0)
        if state.allClaimsHeard then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "clock", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    elseif node == "T05" then
        add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "clock", 0)
        add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
    elseif node == "D0" then
        local colW = (pw - 70) / 2
        local cardH = tight and 52 or 88
        local gap = tight and 8 or 12
        add(cards, px + 24, contentTop, colW, cardH, "sample", 1)
        add(cards, px + 24 + colW + 22, contentTop, colW, cardH, "sample", 2)
        add(cards, px + 24, contentTop + cardH + gap, colW, cardH, "sample", 3)
        add(cards, px + 24 + colW + 22, contentTop + cardH + gap, colW, cardH, "sample", 4)
        local confirmY = contentTop + (cardH + gap) * 2 + 4
        if confirmY + (tight and 28 or 36) > buttonY - 4 then
            confirmY = buttonY - (tight and 64 or 88)
        end
        add(extras, px + 28, confirmY, (pw - 80) / 2, tight and 28 or 36, "sampleAdvance", 0)
        add(extras, px + 28 + (pw - 80) / 2 + 24, confirmY, (pw - 80) / 2, tight and 28 or 36, "sampleAuto", 0)
        if state.hasAllSamples then
            add(extras, px + 28, buttonY, (pw - 96) / 3, buttonH, "dual", 0)
            add(extras, px + 28 + (pw - 96) / 3 + 20, buttonY, (pw - 96) / 3, buttonH, "preview", 0)
            add(extras, px + 28 + ((pw - 96) / 3 + 20) * 2, buttonY, (pw - 96) / 3, buttonH, "saveReturn", 0)
        elseif state.hasP1 and state.hasP2 then
            add(extras, px + 28, buttonY, (pw - 80) / 2, buttonH, "preview", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY, (pw - 80) / 2, buttonH, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    elseif node == "C6" then
        for i = 1, 3 do
            add(cards, px + 24, contentTop + (i - 1) * (tight and 62 or 92), pw - 48, tight and 54 or 82, "route", i)
        end
        if state.dualViewComplete then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "decree", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "leavePreview", 0)
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, (pw - 80) / 2, buttonH, "leavePreview", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY, (pw - 80) / 2, buttonH, "saveReturn", 0)
        end
    elseif node == "T08" then
        for i = 1, 3 do
            add(cards, px + 24, contentTop + (i - 1) * (tight and 62 or 92), pw - 48, tight and 54 or 82, "decreeChoice", i)
        end
        if state.decreeConfirmed then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "custodian", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        elseif state.decreeChoice then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "decreeConfirm", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    elseif node == "T09" then
        for i = 1, 3 do
            add(cards, px + 24, contentTop + (i - 1) * (tight and 62 or 92), pw - 48, tight and 54 or 82, "custodianChoice", i)
        end
        if state.custodianConfirmed then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "returnList", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        elseif state.custodianChoice then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "custodianConfirm", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    elseif node == "T10" then
        add(cards, px + 24, contentTop, pw - 48, tight and 120 or 168, "returnList", 0)
        if not state.chapterComplete then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "returnConfirm", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    elseif node == "T07" then
        local colW = (pw - 70) / 2
        add(cards, px + 24, contentTop, colW, tight and 96 or 150, "viewDual", 1)
        add(cards, px + 24 + colW + 22, contentTop, colW, tight and 96 or 150, "viewDual", 2)
        if state.dualViewComplete then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "decree", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        elseif state.bothViewsSeen then
            add(extras, px + 28, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "overlap", 0)
            add(extras, px + 28 + (pw - 80) / 2 + 24, buttonY - (tight and 34 or 46), (pw - 80) / 2, tight and 28 or 36, "saveReturn", 0)
        else
            add(extras, px + 28, buttonY, pw - 56, buttonH, "saveReturn", 0)
        end
    end
    return { px = px, py = py, pw = pw, ph = ph, buttonY = buttonY, cards = cards, extras = extras, compact = tight }
end

function CH02Touch.pointInRect(px, py, rx, ry, rw, rh)
    return px >= rx and px <= rx + rw and py >= ry and py <= ry + rh
end

function CH02Touch.hit(x, y, layout)
    for _, rect in ipairs(layout.cards or {}) do
        if CH02Touch.pointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then return rect end
    end
    for _, rect in ipairs(layout.extras or {}) do
        if CH02Touch.pointInRect(x, y, rect.x, rect.y, rect.w, rect.h) then return rect end
    end
end

function CH02Touch.center(rect)
    return rect.x + rect.w * 0.5, rect.y + rect.h * 0.5
end

function CH02Touch.find(layout, action, index)
    for _, rect in ipairs(layout.cards or {}) do
        if rect.action == action and (index == nil or rect.index == index) then return rect end
    end
    for _, rect in ipairs(layout.extras or {}) do
        if rect.action == action and (index == nil or rect.index == index) then return rect end
    end
end

function CH02Touch.apply(runner, hooks, action, index)
    if not runner or not action then return end
    if action == "ticket" then runner:beginTicket()
    elseif action == "entry" and index and index > 0 then runner:selectEntryMask(index)
    elseif action == "foyer" then runner:enterFoyer()
    elseif action == "foyerPoint" then
        local point = runner:view().foyerPoints[index]
        if point then runner:inspectFoyer(point.id) end
    elseif action == "cen" then runner:selectCenChoice(index)
    elseif action == "auction" then runner:enterAuction()
    elseif action == "auctionBeat" then runner:continueAuction()
    elseif action == "claim" then runner:hearClaim(index)
    elseif action == "tangFollow" then runner:askTangFollowup()
    elseif action == "cenFollow" then runner:askCenSeventeen()
    elseif action == "clock" then runner:touchSleepClock()
    elseif action == "sample" then runner:beginSample(({ "P1", "P2", "P3", "P4" })[index])
    elseif action == "sampleAdvance" then runner:advanceSample(false)
    elseif action == "sampleAuto" then runner:advanceSample(true)
    elseif action == "preview" then runner:openRoutePreview()
    elseif action == "leavePreview" then runner:leavePreview()
    elseif action == "decree" then runner:openDecreeTable()
    elseif action == "decreeChoice" then runner:selectDecree(index)
    elseif action == "decreeConfirm" then runner:confirmDecree()
    elseif action == "custodian" then runner:openRecordDelivery()
    elseif action == "custodianChoice" then runner:selectCustodian(index)
    elseif action == "custodianConfirm" then runner:confirmCustodian()
    elseif action == "returnList" then runner:openReturnList()
    elseif action == "returnConfirm" then runner:confirmReturnList()
    elseif action == "dual" then runner:enterDualView()
    elseif action == "viewDual" then runner:viewDual(index == 1 and "CEN_YAO" or "CEN_DIAN")
    elseif action == "overlap" then runner:confirmOverlap()
    elseif action == "route" then runner:previewRoute(index)
    elseif action == "saveReturn" then
        if hooks and hooks.saveAndReturn then hooks.saveAndReturn() end
    end
end

function CH02Touch.tap(runner, hooks, viewW, viewH, x, y)
    if not runner then return nil end
    local state = runner:view()
    if state.blocked then return nil end
    local layout = CH02Touch.layout(state, viewW, viewH)
    local hit = CH02Touch.hit(x, y, layout)
    if hit then CH02Touch.apply(runner, hooks, hit.action, hit.index) end
    return hit
end

return CH02Touch
