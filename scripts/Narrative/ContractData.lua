-- 由正典 YAML 生成的运行时数据表。
-- docs/ 只读且不进入运行时资源包，因此运行时使用此受审计镜像。
local ContractData = {}

local registry = {
    schemaVersion = "1.1.0",
    canonRevision = "R1",
    sourceFiles = {
        "docs/00_治理与正典/state/Global_State_Registry_Draft.yaml",
        "docs/00_治理与正典/state/CH00_CH04_State_Contracts.yaml",
    },
    enums = {
        canon_revision = { "R1" },
        chapter_id = { "CH00", "CH01", "CH02", "CH03", "CH04", "CH05", "CH06", "CH07", "EP" },
        relationship_stance = { "HOSTILE", "GUARDED", "NEUTRAL", "TRUSTING", "ALLIED" },
        ch00_first_case_outcome = { "RETURNED_WITH_CONSENT", "ESCROWED_WITH_TRACE", "DECLARED_BLANK" },
        ch00_hezhi_contact_basis = { "OFFICIAL_REFERRAL", "SHARED_WITNESS", "REFUSED_SHORTCUT" },
        ch01_framework = { "RETURN_OWNER", "PUBLIC_WITNESS", "TEMPORARY_SEAL" },
        ch01_erased_detail = { "DOOR_SOUND", "PLEA", "NAME", "PROMISE", "FIRE_SOURCE", "EMBRACE" },
        ch01_carried_evidence = { "LINXUN_PAPER", "BELL", "FREIGHT_RECORD" },
        ch02_entry_mask = { "OFFICIAL", "BUYER", "HE_BRANCH" },
        memory_debt_tag = { "SILENCE", "CHILD_VOICE", "NAMELESS", "BROKEN_PROMISE", "WHITE_FIRE", "EMPTY_GESTURE" },
        permission = { "VOICE", "ACTION", "MEMORY" },
        cohabitation_return_status = { "RETURNED_EARLY", "RETURNED_ON_TERM", "OVERSTAYED", "FORCED_USE", "WITHDRAWN" },
    },
    states = {
        { id = "meta.schema_version", type = "semver", scope = "campaign", default = "1.0.0" },
        { id = "meta.canon_revision", type = "enum", enum = "canon_revision", scope = "campaign", default = "R1", irreversible = true },
        { id = "progress.completed_chapters", type = "set", itemEnum = "chapter_id", scope = "campaign", default = {} },
        { id = "progress.current_checkpoint", type = "object", scope = "campaign", default = { chapter_id = "CH00", checkpoint_id = "CH00_START" } },
        { id = "relationship.he_zhi.stance", type = "enum", enum = "relationship_stance", scope = "campaign", default = "GUARDED" },
        { id = "relationship.luo_fei.stance", type = "enum", enum = "relationship_stance", scope = "campaign", default = "TRUSTING" },
        { id = "relationship.liang_wei.stance", type = "enum", enum = "relationship_stance", scope = "campaign", default = "NEUTRAL" },
        { id = "relationship.wen_xu.stance", type = "enum", enum = "relationship_stance", scope = "campaign", default = "GUARDED" },
        { id = "relationship.zhou_yuan.stance", type = "enum", enum = "relationship_stance", scope = "campaign", default = "GUARDED" },
        { id = "memory.narrative_privileges", type = "integer", scope = "campaign", default = 0, range = { min = 0, max = 4 } },
        { id = "memory.echo_tokens", type = "integer", scope = "campaign", default = 0, range = { min = 0, max = 5 } },
        { id = "memory.amnesty_seals", type = "integer", scope = "campaign", default = 0, range = { min = 0, max = 1 } },
        { id = "memory.debts", type = "array", itemSchema = "memory_debt", scope = "campaign", default = {} },
        { id = "chapter.ch00.first_case_outcome", type = "enum", enum = "ch00_first_case_outcome", scope = "campaign", default = nil, irreversible = true },
        { id = "chapter.ch00.hezhi_contact_basis", type = "enum", enum = "ch00_hezhi_contact_basis", scope = "campaign", default = nil, irreversible = true },
        { id = "chapter.ch01.compilation.framework", type = "enum", enum = "ch01_framework", scope = "campaign", default = nil, irreversible = true },
        { id = "chapter.ch01.compilation.erased_detail", type = "enum", enum = "ch01_erased_detail", scope = "campaign", default = nil, irreversible = true },
        { id = "chapter.ch01.carried_evidence", type = "enum", enum = "ch01_carried_evidence", scope = "campaign", default = nil, irreversible = true },
        { id = "chapter.ch01.entry_mode", type = "enum", enum = "ch02_entry_mask", scope = "campaign", default = nil },
    },
}

local outcomes = {
    CH00 = {
        requiredInputs = {},
        mustNotRead = {},
        guarantees = {
            "FACT_LINXUN_LETTER_IS_BLANK_BY_DESIGN",
            "FACT_MEMORY_TAX_REQUIRES_A_HOLDER_OR_A_TRACE",
            "FACT_LIN_CHE_CAN_REFUSE_A_SHORTCUT",
            "FACT_HEZHI_KNOWS_THE_FIRST_CASE",
        },
        writes = {
            "chapter.ch00.first_case_outcome",
            "chapter.ch00.hezhi_contact_basis",
            "progress.completed_chapters",
        },
        requiredEvents = {
            "Chapter00.FirstCaseConfirmed",
            "Chapter00.HezhiContactEstablished",
        },
    },
    CH01 = {
        requiredInputs = { "chapter.ch00.first_case_outcome", "chapter.ch00.hezhi_contact_basis" },
        mustNotRead = { "local.ch00.*" },
        guarantees = {
            "FACT_FIRE_CASE_HAS_MULTIPLE_NONINTERCHANGEABLE_ACCOUNTS",
            "FACT_MEMORY_BLACK_MARKET_DOES_NOT_ERASE_INSTITUTIONAL_HARM",
            "FACT_LINXUN_LEFT_A_TRACE_IN_THE_MARKET",
            "FACT_CH02_NIGHT_FERRY_ROUTE_EXISTS",
        },
        writes = {
            "chapter.ch01.compilation.framework",
            "chapter.ch01.compilation.erased_detail",
            "chapter.ch01.carried_evidence",
            "chapter.ch01.entry_mode",
            "relationship.wen_xu.stance",
            "relationship.zhou_yuan.stance",
            "memory.debts",
            "progress.completed_chapters",
        },
        requiredEvents = {
            "Chapter01.MultiAccountEvidenceConfirmed",
            "Compilation.Confirmed",
            "Compilation.DetailErased",
            "Evidence.CarriedOut",
        },
    },
}

local events = {
    ["Chapter00.LetterRead"] = { persistent = true },
    ["Chapter00.FirstCaseConfirmed"] = { persistent = true },
    ["Chapter00.HezhiContactEstablished"] = { persistent = true },
    ["Chapter01.MultiAccountEvidenceConfirmed"] = { persistent = true },
    ["Chapter01.OptionalMemoryReturned"] = { persistent = false },
    ["Chapter01.NoForcedExtractionInScene"] = { persistent = false },
    ["Evidence.CarriedOut"] = { persistent = true },
    ["Compilation.Confirmed"] = { persistent = true },
    ["Compilation.DetailErased"] = { persistent = true },
}

function ContractData.Load()
    return registry, outcomes, events
end

ContractData.registry = registry
ContractData.outcomes = outcomes
ContractData.events = events

return ContractData
