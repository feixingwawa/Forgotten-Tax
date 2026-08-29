local yaml = require("core.yaml")

local ContractLoader = {}
local DEFAULT_PATH = "Data/state/"

local function copyArray(values)
    local result = {}
    for index, value in ipairs(values or {}) do
        result[index] = value
    end
    return result
end

local function appendAll(target, values)
    for _, value in ipairs(values or {}) do
        table.insert(target, value)
    end
end

local function makeSet(values)
    local result = {}
    for _, value in ipairs(values or {}) do
        result[value] = true
    end
    return result
end

local function parseAsset(name)
    local file = assert(cache:GetFile(DEFAULT_PATH .. name), "Missing runtime contract: " .. name)
    assert(file:IsOpen(), "Cannot open runtime contract: " .. name)
    local result = yaml.parseFile(file)
    file:Close()
    return result
end

local function enumValues(enum)
    assert(type(enum) == "table" and type(enum.values) == "table", "enum requires values")
    local values = {}
    if #enum.values > 0 then
        for _, value in ipairs(enum.values) do
            table.insert(values, value)
        end
    else
        for value in pairs(enum.values) do
            table.insert(values, value)
        end
        table.sort(values)
    end
    assert(#values > 0, "enum requires at least one value")
    return values
end

local function normalizeDefinition(source, enumDefinitions)
    assert(type(source.state_id) == "string", "state definition missing state_id")
    assert(source.scope == "campaign" or source.scope == "chapter" or source.scope == "session",
        "Unsupported state scope: " .. tostring(source.scope))
    local definition = {
        stateId = source.state_id,
        type = source.type,
        scope = source.scope == "campaign" and "campaign" or "local",
        sourceScope = source.scope,
        defaultValue = source.default,
        irreversible = source.irreversible == true,
        writeEvents = copyArray(source.writes),
        readSites = copyArray(source.reads),
    }
    if source.type == "enum" then
        if source.enum then
            local enum = enumDefinitions[source.enum]
            assert(enum, "enum state references unknown enum: " .. source.state_id)
            definition.enumId = source.enum
            definition.allowedValues = enumValues(enum)
        else
            assert(type(source.values) == "table" and #source.values > 0,
                "inline enum state has no allowed values: " .. source.state_id)
            definition.allowedValues = copyArray(source.values)
        end
        if definition.defaultValue ~= nil then
            assert(makeSet(definition.allowedValues)[definition.defaultValue],
                "enum default is not allowed: " .. source.state_id)
        end
    end
    return definition
end

local function addDefinitions(contracts, sources, enumDefinitions)
    for _, source in ipairs(sources or {}) do
        local definition = normalizeDefinition(source, enumDefinitions)
        if contracts.states[definition.stateId] then
            assert(source.replaces ~= nil, "Duplicate state registration: " .. definition.stateId)
        end
        contracts.states[definition.stateId] = definition
    end
end

local function addEvents(contracts, catalog)
    for _, chapter in pairs(catalog.chapters or {}) do
        for _, event in ipairs(chapter.events or {}) do
            assert(type(event.id) == "string", "event missing id in " .. tostring(chapter))
            assert(contracts.events[event.id] == nil, "Duplicate event registration: " .. event.id)
            contracts.events[event.id] = {
                eventName = event.id,
                chapterId = chapter,
                persistent = event.persistent == true,
            }
        end
    end
end

local function addLocalTemplates(contracts, templates)
    for _, template in pairs(templates or {}) do
        for _, stateId in ipairs(template.examples or {}) do
            assert(contracts.states[stateId] == nil, "Duplicate local state registration: " .. stateId)
            contracts.states[stateId] = {
                stateId = stateId,
                type = "dynamic",
                scope = "local",
                sourceScope = template.scope,
                defaultValue = nil,
                irreversible = false,
                writeEvents = {},
                readSites = {},
            }
        end
    end
end

local function addChapterContracts(contracts, patches)
    for _, patch in ipairs(patches) do
        for chapterId, chapter in pairs(patch.outcome_contracts or {}) do
            assert(contracts.chapters[chapterId] == nil, "Duplicate chapter contract: " .. chapterId)
            local writes = copyArray(chapter.writes)
            for _, stateId in ipairs(writes) do
                assert(contracts.states[stateId], "Chapter write references unregistered state: " .. stateId)
            end
            for _, stateId in ipairs((chapter.inputs or {}).required or {}) do
                assert(contracts.states[stateId], "Chapter input references unregistered state: " .. stateId)
            end
            contracts.chapters[chapterId] = {
                chapterId = chapterId,
                guarantees = copyArray(chapter.guarantees),
                campaignWrites = writes,
                requiredInputs = copyArray((chapter.inputs or {}).required),
                mustNotRead = copyArray((chapter.inputs or {}).must_not_read),
            }
        end
    end
end

function ContractLoader.fromTables(registry, patches, catalog)
    assert(type(registry) == "table" and type(registry.registry) == "table", "Invalid global registry")
    local contracts = {
        schemaVersion = registry.registry.schema_version,
        canonRevision = registry.registry.canon_revision,
        states = {},
        events = {},
        chapters = {},
    }
    local enumDefinitions = {}
    for enumId, enum in pairs(registry.enums or {}) do
        enumDefinitions[enumId] = enum
    end
    for _, patch in ipairs(patches or {}) do
        for enumId, enum in pairs(patch.enums or {}) do
            local existing = enumDefinitions[enumId]
            if existing then
                assert(existing.values and enum.values and table.concat(enumValues(existing), "\0") == table.concat(enumValues(enum), "\0"),
                    "Conflicting enum registration: " .. enumId)
            else
                enumDefinitions[enumId] = enum
            end
        end
    end
    addDefinitions(contracts, registry.states, enumDefinitions)
    addLocalTemplates(contracts, registry.chapter_local_templates)
    for _, patch in ipairs(patches or {}) do
        addDefinitions(contracts, patch.states, enumDefinitions)
    end
    addChapterContracts(contracts, patches or {})
    addEvents(contracts, catalog)

    function contracts:getDefinition(stateId)
        local definition = self.states[stateId]
        assert(definition, "Unregistered state id: " .. tostring(stateId))
        return definition
    end

    function contracts:getChapterContract(chapterId)
        local chapter = self.chapters[chapterId]
        assert(chapter, "Unknown chapter contract: " .. tostring(chapterId))
        return chapter
    end

    function contracts:isKnownEvent(eventName)
        return self.events[eventName] ~= nil
    end

    return contracts
end

function ContractLoader.load()
    local registry = parseAsset("Global_State_Registry_Draft.yaml")
    local early = parseAsset("CH00_CH04_State_Contracts.yaml")
    local late = parseAsset("CH05_FIN_State_Contracts.yaml")
    local catalog = parseAsset("Event_Catalog.yaml")
    return ContractLoader.fromTables(registry, { early, late }, catalog)
end

ContractLoader.New = function()
    return ContractLoader.load()
end

return ContractLoader
