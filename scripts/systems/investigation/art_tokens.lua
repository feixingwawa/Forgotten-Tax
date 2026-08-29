-- NFR-08：已对照 docs/README.md 索引中的 FT_REF_02_证据板.png 与 ch01_ui_evidence_board.png。
-- evidence_card 三态使用色差+符号差双通道：未检视/已检视/矛盾标记。
-- contradiction_marker = 铜橙，仅表示玩家标记，不表示系统判错。
-- board_layout = 左上来源区 / 中央证据格 / 右下矛盾连线区。
return {
    evidence_card = {
        unexamined = { tone = "muted_gray", symbol = "open_seal" },
        examined = { tone = "paper_white", symbol = "examined_seal" },
        contradiction_marked = { tone = "paper_white", symbol = "cracked_seal" },
    },
    contradiction_marker = "#E8A87C 铜橙 专用；不得用作系统判错（语义是玩家标记，不是系统判决）",
    board_layout = "左上来源区 / 中央证据格 / 右下矛盾连线区",
}
