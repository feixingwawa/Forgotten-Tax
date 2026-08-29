local EventBus = {}
EventBus.__index = EventBus

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

function EventBus.New(contract)
    return setmetatable({ contract = contract, subscribers = {}, published = {}, persistent = {} }, EventBus)
end

function EventBus:Subscribe(id, handler)
    self.subscribers[id] = self.subscribers[id] or {}
    table.insert(self.subscribers[id], handler)
end

function EventBus:Publish(id, payload)
    local definition = self.contract.events[id]
    if not definition then return { ok = false, err = { code = "UNREGISTERED_EVENT", id = id } } end
    if definition.persistent and self.published[id] then return { ok = false, err = { code = "DUPLICATE_PERSISTENT", id = id } } end
    local entry = { event_id = id, payload = clone(payload or {}), ts = os.time(), persistent = definition.persistent == true }
    self.published[id] = true
    if entry.persistent then table.insert(self.persistent, entry) end
    for _, handler in ipairs(self.subscribers[id] or {}) do handler(clone(entry.payload), { ts = entry.ts, persistent = entry.persistent }) end
    return { ok = true }
end

function EventBus:PersistentLog()
    return clone(self.persistent)
end

function EventBus:Snapshot()
    return { published = clone(self.published), persistent = clone(self.persistent) }
end

function EventBus:Restore(snapshot)
    self.published = clone(snapshot.published or {})
    self.persistent = clone(snapshot.persistent or {})
    return { ok = true }
end

function EventBus.new(contract)
    return EventBus.New(contract)
end

function EventBus:emit(id, payload, checkpoint)
    local result = self:Publish(id, payload)
    if not result.ok then error(result.err.code .. ": " .. tostring(id)) end
    return true
end

function EventBus:log()
    return self:PersistentLog()
end

function EventBus:snapshot()
    return self:Snapshot()
end

function EventBus:restore(snapshot)
    return self:Restore(snapshot)
end

return EventBus
