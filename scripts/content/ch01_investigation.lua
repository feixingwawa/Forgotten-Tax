return {
    id = "ch01_market",
    hotspots = {
        {
            id = "bell_stall",
            evidenceId = "CLUE_BELL",
            reliability = "OBSERVED",
            supports = { "BELL_ACCOUNT" },
            contradicts = {},
        },
        {
            id = "waterline_note",
            evidenceId = "CLUE_WATERLINE_NOTE",
            reliability = "HEARD",
            supports = { "HE_SOLD_MEMORY" },
            contradicts = { "SUO_TICKET_ACCOUNT" },
        },
        {
            id = "ledger_drawer",
            evidenceId = "CLUE_LEDGER",
            reliability = "RECONSTRUCTED",
            visibleConditions = { contains = { state = "local.ch01.clues", value = "CLUE_BELL" } },
            supports = { "SUO_TICKET_ACCOUNT" },
            contradicts = { "HE_SOLD_MEMORY" },
        },
    },
}
