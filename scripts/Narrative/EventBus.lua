local EventBus = {}
EventBus.__index = EventBus

local function clone(value, seen)
    if type(value) ~= "table" then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do
        copy[clone(key, seen)] = clone(item, seen)
    end
    return copy
end

function EventBus.New(catalog)
    assert(type(catalog) == "table", "EventBus requires an event catalog")
    local self = setmetatable({}, EventBus)
    self:init(catalog)
    return self
end

function EventBus:init(catalog)
    self.catalog = catalog
    self.log = {}
    self.idempotencyKeys = {}
    self.listeners = {}
end

function EventBus:Subscribe(eventId, listener)
    assert(self.catalog[eventId], "Unknown event id: " .. tostring(eventId))
    assert(type(listener) == "function", "Event listener must be a function")
    self.listeners[eventId] = self.listeners[eventId] or {}
    table.insert(self.listeners[eventId], listener)
end

function EventBus:Dispatch(event, silent)
    assert(type(event) == "table", "Event must be a table")
    assert(type(event.eventId) == "string" and self.catalog[event.eventId],
        "Unknown event id: " .. tostring(event.eventId))
    assert(type(event.idempotencyKey) == "string" and event.idempotencyKey ~= "",
        "Event requires idempotencyKey")

    if self.idempotencyKeys[event.idempotencyKey] then
        return false
    end

    local stored = clone(event)
    self.idempotencyKeys[stored.idempotencyKey] = true
    table.insert(self.log, stored)
    if not silent then
        self:Notify(stored)
    end
    return true
end

function EventBus:Notify(event)
    assert(type(event) == "table" and self.catalog[event.eventId], "Unknown event id")
    for _, listener in ipairs(self.listeners[event.eventId] or {}) do
        listener(clone(event))
    end
end

function EventBus:GetListeners(eventId)
    assert(self.catalog[eventId], "Unknown event id: " .. tostring(eventId))
    return self.listeners[eventId] or {}
end

function EventBus:GetLog()
    return clone(self.log)
end

function EventBus:Clone()
    local copy = EventBus.New(self.catalog)
    copy.log = clone(self.log)
    copy.idempotencyKeys = clone(self.idempotencyKeys)
    return copy
end

function EventBus:ReplaceFrom(candidate)
    assert(getmetatable(candidate) == EventBus, "Candidate must be an EventBus")
    self.log = clone(candidate.log)
    self.idempotencyKeys = clone(candidate.idempotencyKeys)
end

return EventBus
