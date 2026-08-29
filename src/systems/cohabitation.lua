local Cohabitation = {}
Cohabitation.__index = Cohabitation

Cohabitation.RETURN_MODES = { RESTORE = true, COHABIT = true, CLOSE = true }
Cohabitation.PERMISSIONS = {
    VOICE = { base_tension = 8 },
    ACTION = { base_tension = 14 },
    MEMORY = { base_tension = 20 },
    RESONANCE = { base_tension = 16 }
}

local MISSING_CONSENT_RISK = 12
local FORCED_USE_RISK = 18
local CONFIRM_BENEFIT = 6
local DURATION_STEP_RISK = 4
local DURATION_STEP_SECONDS = 5
local DEFAULT_DURATION_CAP = 5
local EARLY_RETURN_BENEFIT = 5
local RETURN_RECOVERY_BASE = 10
local RETURN_RECOVERY_EXTRA = 6
local BOUNDARY_REPAIR_REDUCTION = 8
local ANCHOR_FORCED_LOSS = 5
local ANCHOR_REPAIR_GAIN = 4
local PRESENCE_PER_GRANT = 10
local TRUST_MIN = -2
local TRUST_MAX = 2
local DEBT_MAX = 3

function Cohabitation.TensionBand(tension)
    if tension >= 100 then return "BREACH" end
    if tension >= 90 then return "BREACH_WARNING" end
    if tension >= 75 then return "CRITICAL_OVERLAP" end
    if tension >= 50 then return "BODY_GRAB" end
    if tension >= 25 then return "SENSORY_OVERLAP" end
    return "STABLE"
end

function Cohabitation.New(cfg)
    cfg = cfg or {}
    local self = setmetatable({}, Cohabitation)
    self.host_id = cfg.host_id or "HOST"
    self.coresident_id = cfg.coresident_id or "CORESIDENT"
    self.bus = cfg.bus
    self._state = "INDEPENDENT"
    self._host_anchor = 100
    self._presence = 0
    self._consent = { VOICE = false, ACTION = false, MEMORY = false }
    self._tension = 0
    self._debt = 0
    self._trust = 0
    self._return_mode = nil
    self._forced_use_count = 0
    self._breached = false
    self._recovery_locked = false
    self._withdrawn_active = false
    self._session_log = {}
    return self
end

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = deepCopy(v) end
    return out
end

function Cohabitation:_err(msg)
    error(msg, 2)
end

function Cohabitation:_publish(event_id, payload)
    if not self.bus then return end
    local ok = pcall(function() self.bus:Publish(event_id, payload) end)
    if not ok then return end
end

function Cohabitation:_grantCount()
    local n = 0
    for _, kind in ipairs({ "VOICE", "ACTION", "MEMORY" }) do
        if self._consent[kind] then n = n + 1 end
    end
    return n
end

function Cohabitation:_log(action, detail)
    detail.action = action
    detail.round = #self._session_log + 1
    self._session_log[#self._session_log + 1] = detail
end

function Cohabitation:_shiftTrust(delta)
    self._trust = clamp(self._trust + delta, TRUST_MIN, TRUST_MAX)
end

function Cohabitation:OpenContact(host_agrees, coresident_agrees)
    if host_agrees ~= true or coresident_agrees ~= true then
        self:_err("COHABITATION_CONTACT_REFUSED")
    end
    if self._state ~= "INDEPENDENT" and self._state ~= "SEPARATED" then
        self:_err("COHABITATION_CONTACT_INVALID_STATE")
    end
    self._state = "CONTACT"
end

function Cohabitation:GrantPermission(kind)
    if not Cohabitation.PERMISSIONS[kind] or kind == "RESONANCE" then
        self:_err("COHABITATION_UNKNOWN_PERMISSION")
    end
    if self._state ~= "CONTACT" and self._state ~= "COHABITED" and self._state ~= "OVERLAP" then
        self:_err("COHABITATION_GRANT_INVALID_STATE")
    end
    if self._breached then self:_err("COHABITATION_BREACHED") end
    if self._consent[kind] then return end
    self._consent[kind] = true
    self._presence = clamp(self._presence + PRESENCE_PER_GRANT, 0, 100)
    if self._state == "CONTACT" then self._state = "COHABITED" end
    self:_publish("Cohabitation.PermissionGranted", { permission = kind })
end

function Cohabitation:RevokePermission(kind)
    if not Cohabitation.PERMISSIONS[kind] or kind == "RESONANCE" then
        self:_err("COHABITATION_UNKNOWN_PERMISSION")
    end
    if not self._consent[kind] then self:_err("COHABITATION_PERMISSION_NOT_GRANTED") end
    self._consent[kind] = false
    self._presence = clamp(self._presence - PRESENCE_PER_GRANT, 0, 100)
    self._withdrawn_active = true
    self:_publish("Cohabitation.PermissionWithdrawn", { permission = kind, permanent = false })
end

function Cohabitation:Invoke(kind, opts)
    opts = opts or {}
    if not Cohabitation.PERMISSIONS[kind] then
        self:_err("COHABITATION_UNKNOWN_PERMISSION")
    end
    if self._state == "BREACH" then self:_err("COHABITATION_BREACHED") end
    if self._state ~= "COHABITED" and self._state ~= "OVERLAP" then
        self:_err("COHABITATION_INVOKE_NOT_COHABITED")
    end
    if self._tension >= 90 and opts.forced then
        for _, perm in ipairs({ "VOICE", "ACTION", "MEMORY" }) do
            if self._consent[perm] then
                self._consent[perm] = false
                self._presence = clamp(self._presence - PRESENCE_PER_GRANT, 0, 100)
                self:_publish("Cohabitation.PermissionWithdrawn", { permission = perm, permanent = true })
                break
            end
        end
    end
    local meta = Cohabitation.PERMISSIONS[kind]
    local risk = meta.base_tension
    if not self._consent[kind] then risk = risk + MISSING_CONSENT_RISK end
    if opts.forced then risk = risk + FORCED_USE_RISK end
    if opts.conditions_confirmed then risk = risk - CONFIRM_BENEFIT end
    local cap = opts.duration_cap or DEFAULT_DURATION_CAP
    local over = (opts.duration or 0) - cap
    if over > 0 then risk = risk + math.floor(over / DURATION_STEP_SECONDS) * DURATION_STEP_RISK end
    self._tension = clamp(self._tension + risk, 0, 100)
    self._state = "OVERLAP"
    if opts.forced then
        self._forced_use_count = self._forced_use_count + 1
        self._debt = clamp(self._debt + 1, 0, DEBT_MAX)
        self._host_anchor = clamp(self._host_anchor - ANCHOR_FORCED_LOSS, 0, 100)
        self:_shiftTrust(-1)
        if self._recovery_locked == false and self._refused_once then self._recovery_locked = true end
    end
    self:_log("INVOKE", { permission = kind, forced = opts.forced == true, tension = self._tension })
    if self._tension >= 100 then self:_applyBreach() end
end

function Cohabitation:_applyBreach()
    self._breached = true
    self._state = "BREACH"
    for _, perm in ipairs({ "VOICE", "ACTION", "MEMORY" }) do
        if self._consent[perm] then
            self._consent[perm] = false
            self:_publish("Cohabitation.PermissionWithdrawn", { permission = perm, permanent = true })
        end
    end
    self._presence = 0
    self._host_anchor = clamp(self._host_anchor - 10, 0, 100)
    self._trust = TRUST_MIN
    self:_log("BREACH", { tension = self._tension })
end

function Cohabitation:HostRefused()
    self._refused_once = true
    self._recovery_locked = true
end

function Cohabitation:RepairBoundary(boundary_ban_id)
    if self._state == "BREACH" then self:_err("COHABITATION_BREACHED") end
    self._recovery_locked = false
    self._refused_once = false
    self:_shiftTrust(1)
    self._host_anchor = clamp(self._host_anchor + ANCHOR_REPAIR_GAIN, 0, 100)
    self._tension = clamp(self._tension - BOUNDARY_REPAIR_REDUCTION, 0, 100)
    self:_log("REPAIR", { boundary_ban = boundary_ban_id, tension = self._tension })
end

function Cohabitation:Return(opts)
    opts = opts or {}
    if self._state ~= "COHABITED" and self._state ~= "OVERLAP" and self._state ~= "CONTACT" then
        self:_err("COHABITATION_RETURN_INVALID_STATE")
    end
    local recovery = RETURN_RECOVERY_BASE
    if opts.conditions_met then recovery = recovery + RETURN_RECOVERY_EXTRA end
    if opts.early then recovery = recovery + EARLY_RETURN_BENEFIT end
    if self._recovery_locked then recovery = 0 end
    self._tension = clamp(self._tension - recovery, 0, 100)
    if opts.early or opts.conditions_met then self:_shiftTrust(1) end
    self._state = "SEPARATED"
    local immediate_after_withdrawal = self._withdrawn_active
    self._withdrawn_active = false
    if immediate_after_withdrawal then
        self:_publish("Cohabitation.ReturnedImmediatelyAfterWithdrawal", {})
    else
        self:_publish("Cohabitation.ReturnedOnTerm", {})
    end
    self:_log("RETURN", { recovery = recovery, early = opts.early == true, tension = self._tension })
end

function Cohabitation:SetReturnMode(mode)
    if not Cohabitation.RETURN_MODES[mode] then self:_err("COHABITATION_UNKNOWN_RETURN_MODE") end
    self._return_mode = mode
end

function Cohabitation:AdjustHostAnchor(delta)
    self._host_anchor = clamp(self._host_anchor + delta, 0, 100)
end

function Cohabitation:AdjustPresence(delta)
    self._presence = clamp(self._presence + delta, 0, 100)
end

function Cohabitation:Snapshot()
    return {
        state = self._state,
        host_anchor = self._host_anchor,
        presence = self._presence,
        consent = deepCopy(self._consent),
        tension = self._tension,
        debt = self._debt,
        trust = self._trust,
        return_mode = self._return_mode,
        forced_use_count = self._forced_use_count,
        breached = self._breached,
        recovery_locked = self._recovery_locked,
        refused_once = self._refused_once,
        session_log = deepCopy(self._session_log)
    }
end

function Cohabitation:Restore(snapshot)
    self._state = snapshot.state
    self._host_anchor = snapshot.host_anchor
    self._presence = snapshot.presence
    self._consent = deepCopy(snapshot.consent)
    self._tension = snapshot.tension
    self._debt = snapshot.debt
    self._trust = snapshot.trust
    self._return_mode = snapshot.return_mode
    self._forced_use_count = snapshot.forced_use_count
    self._breached = snapshot.breached
    self._recovery_locked = snapshot.recovery_locked
    self._refused_once = snapshot.refused_once
    self._session_log = deepCopy(snapshot.session_log or {})
end

function Cohabitation:State()
    return {
        state = self._state,
        host_anchor = self._host_anchor,
        co_resident_presence = self._presence,
        consent = deepCopy(self._consent),
        consent_count = self:_grantCount(),
        tension = self._tension,
        tension_band = Cohabitation.TensionBand(self._tension),
        debt = self._debt,
        echo_trust = self._trust,
        return_mode = self._return_mode,
        forced_use_count = self._forced_use_count,
        breached = self._breached,
        recovery_locked = self._recovery_locked,
        session_log = deepCopy(self._session_log)
    }
end

return Cohabitation
