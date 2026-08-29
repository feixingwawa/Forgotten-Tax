local SaveMigration = {}

local DEFAULTS = {
    ["meta.schema_version"] = "1.1.0",
    ["meta.canon_revision"] = "R1",
    ["progress.completed_chapters"] = {},
    ["progress.current_checkpoint"] = { chapter_id = "CH00", checkpoint_id = "CH00_START" },
    ["world.city_order"] = "STABLE",
    ["memory.anchors"] = {},
    ["memory.narrative_privileges"] = 0,
    ["memory.echo_tokens"] = 0,
    ["memory.amnesty_seals"] = 0,
    ["memory.debts"] = {},
    ["chapter.ch03.session_history"] = {},
}

local LEGACY_KEYS = {
    CH02_DECREE = "chapter.ch02.decree",
    RECORD_CUSTODIAN = "chapter.ch02.record_custodian",
    SLEEP_DEBT = "memory.debts",
}

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}; if seen[value] then return seen[value] end
    local copy = {}; seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

function SaveMigration.Migrate(input)
    if type(input) ~= "table" then return { ok = false, err = { code = "INVALID_SAVE" } } end
    local version = input.schema_version or (input.meta and input.meta.schema_version)
    if version ~= "1.0.0" and version ~= "1.1.0" then
        return { ok = false, err = { code = "UNSUPPORTED_SAVE_SCHEMA", version = version } }
    end
    local states = clone(input.states or input.runtime and input.runtime.states or {})
    for oldKey, newKey in pairs(LEGACY_KEYS) do
        if states[newKey] == nil and input.states and input.states[oldKey] ~= nil then
            if oldKey == "SLEEP_DEBT" then
                states[newKey] = { { debt_id = "migrated_sleep_debt", intensity = input.states[oldKey], detail_id = "SLEEP_DEBT" } }
            else
                states[newKey] = input.states[oldKey]
            end
        end
    end
    for key, defaultValue in pairs(DEFAULTS) do
        if states[key] == nil then states[key] = clone(defaultValue) end
    end
    return {
        ok = true,
        save = {
            meta = { schema_version = "1.1.0", canon_revision = "R1" },
            states = states,
            event_log = clone(input.event_log or {}),
        },
    }
end

return SaveMigration
