# P3 报告

## NFR-08 美术合规

- 已对照 `FT_REF_02_证据板.png` 与 `ch01_ui_evidence_board.png`。
- 色彩令牌：`systems/investigation/art_tokens.lua` 定义未检视、已检视、矛盾标记三态。
- 双通道：证据卡同时使用色差与印章/裂纹符号差异；铜橙仅为玩家矛盾标记，不代表系统判错。
- 布局：左上来源区 / 中央证据格 / 右下矛盾连线区。

## 证据事件与状态合规

- `EvidenceStore:AddEvidence` 校验 tags 必须是契约已注册 state，并发布 `Evidence.CarriedOut`。
- `MarkContradiction` 仅在两条已收集证据之间建立玩家标记，并通过 `StateStore` 写入 `constitution.evidence_tags`，不提供直写绕过路径。
- 事件发布前检查 `contract.events`，不发明未注册事件。
- `InvestigationRunner` 不自动连线、不自动判定，只返回手动标记提示。

## 静态禁令

- `systems/investigation/evidence_board_presenter.lua`：`:Set(`、`store:Set`、`bus:Publish`、`:Publish(`、`ConditionEvaluator.Eval`、`:Eval(` 均 0 命中。
- P2 HUD presenter 同类检查仍为 0 命中。

## 回归

- `python3 -m unittest discover -s tests -v`：退出码 0。
- P1 Lua minitest：22/22 PASS。
- 构建：UrhoX MCP build 成功。
