return {
    id = "CH01_UNNUMBERED_GLASS_INQUIRY",
    checkpointId = "CH01_UNNUMBERED_GLASS",
    speaker = "林澈",
    nodes = {
        start = {
            type = "line",
            speaker = "林澈",
            text = "这不是审讯。你们可以各自说清楚，玻璃里留下的是什么。",
            next = "inquiry",
        },
        inquiry = {
            type = "question",
            speaker = "林澈",
            ask = "你要先问谁？",
            answerNodes = { "he_why_sold", "zhou_needs", "suo_ticket", "bell_followup", "trust_echo" },
        },
        he_why_sold = {
            type = "choice",
            checkpointId = "CH01_HE_ACCOUNT",
            speaker = "闻絮",
            options = {
                {
                    text = "你为什么卖掉它？",
                    statementId = "HE_SOLD_MEMORY",
                    next = "he_sold_answer",
                },
            },
        },
        he_sold_answer = {
            type = "line",
            speaker = "闻絮",
            text = "因为它每天准时回来。闻雨叫我妈妈，叫得和活着时一模一样。",
            next = "inquiry",
        },
        zhou_needs = {
            type = "choice",
            checkpointId = "CH01_ZHOU_ACCOUNT",
            speaker = "周原",
            options = {
                {
                    text = "你为什么需要它？",
                    statementId = "ZHOU_NEEDS_MEMORY",
                    next = "zhou_needs_answer",
                    trustDelta = { character = "zhou", value = 1 },
                },
            },
        },
        zhou_needs_answer = {
            type = "line",
            speaker = "周原",
            text = "我需要我自己那三十七秒，不需要再被写成她的赎罪证据。",
            next = "inquiry",
        },
        suo_ticket = {
            type = "choice",
            checkpointId = "CH01_SUO_ACCOUNT",
            speaker = "苏枕",
            options = {
                {
                    text = "你怎么得到它？",
                    statementId = "SUO_TICKET_ACCOUNT",
                    next = "suo_ticket_answer",
                },
            },
        },
        suo_ticket_answer = {
            type = "line",
            speaker = "苏枕",
            text = "借潮票签着闻絮，见证人已经不记得自己做过见证。票没有问题。人有。",
            next = "inquiry",
        },
        bell_followup = {
            type = "choice",
            checkpointId = "CH01_BELL_ACCOUNT",
            speaker = "周原",
            options = {
                {
                    text = "火灾后，闻雨的铜铃为什么在你手里？",
                    statementId = "BELL_ACCOUNT",
                    next = "bell_answer",
                    conditions = { contains = { state = "local.ch01.clues", value = "CLUE_BELL" } },
                },
            },
        },
        bell_answer = {
            type = "line",
            speaker = "周原",
            text = "她塞给我的。她说门口别回家。我后来才知道，她是在让我跑。",
            next = "inquiry",
        },
        trust_echo = {
            type = "choice",
            checkpointId = "CH01_TRUST_ECHO",
            speaker = "闻絮",
            options = {
                {
                    text = "闻雨也许不想被任何人代言。",
                    statementId = "HE_REFUSES_REPRESENTATION",
                    next = "trust_echo_answer",
                    trustDelta = { character = "he", value = -1 },
                },
            },
        },
        trust_echo_answer = {
            type = "line",
            speaker = "闻絮",
            text = "那就别替她说完。把她留在句子里，也留给她自己。",
            next = "finish",
        },
        finish = {
            type = "line",
            speaker = "林澈",
            text = "我听见了。接下来，让碎述自己把雨说完。",
        },
    },
}
