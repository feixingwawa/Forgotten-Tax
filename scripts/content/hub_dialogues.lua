-- T2 FR-18：灯下栈桥枢纽 NPC 对话内容
-- 结构契约与 content/ch01_dialogue.lua 一致：{id, checkpointId, speaker, start, nodes={type="line|question|choice"}}
-- 由 main.lua 的 Explorer3D FR-18 接入层 DialogueRunner.new(store, bus, eval, this) 启动；
-- 与 CH01 运行时完全隔离，对话结束回调后 restore 快照。

local graph_liangwei = {
    id = "HUB_LIANGWEI_PRESS_KIOSK",
    checkpointId = "HUB_LIANGWEI",
    speaker = "梁未",
    start = "greet",
    completionEvents = {},
    nodes = {
        greet = {
            type = "line",
            speaker = "梁未",
            text = "你来了。补夜号还有两小时靠岸，在这之前，你打算先找谁？",
            next = "branch",
        },
        branch = {
            type = "choice",
            speaker = "林澈",
            options = {
                { text = "先和杂货商聊聊旧码头。", next = "grocer_hint" },
                { text = "再陪你走一遍栈桥。", next = "walk_with_liangwei" },
                { text = "我想直接上船。", next = "boarding_warn" },
            },
        },
        grocer_hint = {
            type = "line",
            speaker = "梁未",
            text = "旧货摊的陈老板手里有货运单。逆生火灾之前，那条船的运货记录是他亲手算的账。",
            next = "end_hub",
        },
        walk_with_liangwei = {
            type = "line",
            speaker = "梁未",
            text = "……好。栈桥尽头有我放的一把伞，下雨时它会自己撑开。（她笑了一下，很轻。）走吧。",
            next = "end_hub",
        },
        boarding_warn = {
            type = "line",
            speaker = "梁未",
            text = "现在上去你只能看见雾。等卷宗把 CH01 三人证词、CH02 余波档案、编纂删节都收齐，潮水才会让你登船。",
            next = "end_hub",
        },
        end_hub = {
            type = "line",
            speaker = "林澈",
            text = "（记者亭的煤油灯晃了一下。对话回到栈桥。）",
            next = nil,  -- 触发 isFinished=true
        },
    },
}

local graph_grocer = {
    id = "HUB_GROCER_OLD_STALL",
    checkpointId = "HUB_GROCER",
    speaker = "陈老板",
    start = "greet",
    completionEvents = {},
    nodes = {
        greet = {
            type = "line",
            speaker = "陈老板",
            text = "要什么？旧车票、未寄出的信、半只铜铃——都卖。钱不给也行，拿你记得的事情换。",
            next = "ask",
        },
        ask = {
            type = "question",
            speaker = "林澈",
            ask = "你想先问哪件货？",
            answerNodes = { "ask_ticket", "ask_letter", "ask_bell" },
        },
        ask_ticket = {
            type = "choice",
            speaker = "陈老板",
            options = { { text = "借潮票的运货记录。", statementId = "HUB_GROCER_TICKET_SEEN", next = "ans_ticket" } },
        },
        ans_ticket = {
            type = "line",
            speaker = "陈老板",
            text = "逆生火灾那一航，货舱里多写了两桶鲸蜡油。油是谁订的？没人签。（他翻出一张皱巴巴的纸）你看，签名那里是空白。",
            next = "ask",
        },
        ask_letter = {
            type = "choice",
            speaker = "陈老板",
            options = { { text = "一封没寄出的信。", statementId = "HUB_GROCER_LETTER_SEEN", next = "ans_letter" } },
        },
        ans_letter = {
            type = "line",
            speaker = "陈老板",
            text = "收件人写的是周原。寄件人只写了半个字，像个‘雨’。（他推过眼镜）你要找他的话，就在栈桥西边。",
            next = "ask",
        },
        ask_bell = {
            type = "choice",
            speaker = "陈老板",
            options = { { text = "半只铜铃。", statementId = "HUB_GROCER_BELL_SEEN", next = "ans_bell", trustDelta = { character = "he", value = 1 } } },
        },
        ans_bell = {
            type = "line",
            speaker = "陈老板",
            text = "只有半只。另一半……听说被一个小姑娘带走，带进火里了。（他停下擦铜铃的手）你如果要查，别在夜里摇它。",
            next = "ask",
        },
    },
}

return {
    HUB_LIANGWEI_PRESS_KIOSK = graph_liangwei,
    HUB_GROCER_OLD_STALL = graph_grocer,
}
