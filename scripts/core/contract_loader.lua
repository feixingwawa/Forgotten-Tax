local ContractLoader = {}
local YamlLoader = require("core.yaml_loader")

local FILES = {
    "Global_State_Registry_Draft.yaml",
    "CH00_CH04_State_Contracts.yaml",
    "CH05_FIN_State_Contracts.yaml",
    "Event_Catalog.yaml",
    "Achievement_Registry.yaml",
}

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do copy[clone(key, seen)] = clone(item, seen) end
    return copy
end

local function push(target, value)
    target[#target + 1] = value
end

-- 对齐 core.contracts.lua 运行时语义：enum 引用展开为 allowedValues，default 映射为 defaultValue
local function expandState(state, contract)
    local expanded = clone(state)
    if expanded.type == "enum" then
        if type(expanded.enum) == "string" then
            local enum = contract.enums[expanded.enum]
            if enum and type(enum.values) == "table" then
                local values = {}
                for _, value in ipairs(enum.values) do values[#values + 1] = value end
                expanded.allowedValues = values
            end
        elseif type(expanded.values) == "table" then
            local values = {}
            for _, value in ipairs(expanded.values) do values[#values + 1] = value end
            expanded.allowedValues = values
        end
    end
    if expanded.default ~= nil then
        expanded.defaultValue = clone(expanded.default)
    end
    return expanded
end

local function mergeEnums(contract, source)
    for id, definition in pairs(source.enums or {}) do
        if contract.enums[id] then
            local previous = table.concat(contract.enums[id].values or {}, "\0")
            local current = table.concat(definition.values or {}, "\0")
            if previous ~= current then
                push(contract.errors, { kind = "conflicting_enum", id = id })
            end
        else
            contract.enums[id] = clone(definition)
        end
    end
end

local function addStates(contract, source, sourceFile)
    for _, state in pairs(source.states or {}) do
        local id = state.state_id
        if contract.states[id] then
            local previousState = contract.states[id]
            if state.replaces == nil then
                local previous = contract.state_sources[id]
                push(contract.errors, { kind = "duplicate_state", id = id, source_files = { previous, sourceFile } })
            elseif state.replaces ~= previousState.state_id and state.replaces ~= "base registry generic constitution_axis_value scheme" then
                push(contract.errors, { kind = "duplicate_state", id = id, source_files = { contract.state_sources[id], sourceFile } })
            else
                contract.states[id] = expandState(state, contract)
            end
        else
            contract.states[id] = expandState(state, contract)
            contract.state_sources[id] = sourceFile
        end
    end
end

local function addEvents(contract, source)
    for chapterId, chapter in pairs(source.chapters or {}) do
        for _, event in ipairs(chapter.events or {}) do
            local id = event.id
            if contract.events[id] then
                push(contract.errors, { kind = "duplicate_event", id = id })
            else
                contract.events[id] = {
                    event_id = id,
                    chapter_id = chapterId,
                    persistent = event.persistent == true,
                    source = "Event_Catalog.yaml",
                }
            end
        end
    end
end

local function collectEventRefs(value, output)
    if type(value) ~= "table" then return end
    for key, child in pairs(value) do
        if key == "event" and type(child) == "string" then
            output[child] = true
        elseif key == "events" and type(child) == "table" then
            for _, eventId in ipairs(child) do
                if type(eventId) == "string" then output[eventId] = true end
            end
        else
            collectEventRefs(child, output)
        end
    end
end

function ContractLoader.ValidateAchievements(achievements, contract)
    local errors = {}
    local refs = {}
    collectEventRefs(achievements.achievement_sets, refs)
    for eventId in pairs(refs) do
        if not contract.events[eventId] then
            push(errors, { kind = "unknown_event", id = eventId })
        end
    end
    return { ok = #errors == 0, errors = errors }
end

function ContractLoader.LoadAll(baseDir)
    baseDir = baseDir or "."
    local paths = {}
    for _, name in ipairs(FILES) do
        local prefix = baseDir
        if baseDir == "." then prefix = "Data/state" end
        paths[name] = prefix .. "/" .. name
    end
    local contract = {
        states = {}, events = {}, enums = {}, outcome_contracts = {}, achievements = {},
        state_sources = {}, errors = {},
    }
    local loaded = {}
    for _, name in ipairs(FILES) do
        local result = YamlLoader.Load(paths[name])
        if not result.ok then
            push(contract.errors, { kind = "load_error", file = paths[name], message = result.err })
        else
            loaded[name] = result.data
        end
    end
    if loaded["Global_State_Registry_Draft.yaml"] then
        local source = loaded["Global_State_Registry_Draft.yaml"]
        mergeEnums(contract, source)
        addStates(contract, source, paths["Global_State_Registry_Draft.yaml"])
    end
    for _, name in ipairs({ "CH00_CH04_State_Contracts.yaml", "CH05_FIN_State_Contracts.yaml" }) do
        local source = loaded[name]
        if source then
            mergeEnums(contract, source)
            addStates(contract, source, paths[name])
            for chapterId, outcome in pairs(source.outcome_contracts or {}) do
                contract.outcome_contracts[chapterId] = clone(outcome)
            end
        end
    end
    if loaded["Event_Catalog.yaml"] then addEvents(contract, loaded["Event_Catalog.yaml"]) end
    if loaded["Achievement_Registry.yaml"] then
        contract.achievements = clone(loaded["Achievement_Registry.yaml"])
        local validation = ContractLoader.ValidateAchievements(contract.achievements, contract)
        for _, err in ipairs(validation.errors) do push(contract.errors, err) end
    end
    contract.ok = #contract.errors == 0
    return { ok = contract.ok, contract = contract, errors = contract.errors }
end

return ContractLoader
