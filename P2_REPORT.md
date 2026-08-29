# P2 报告

## 对话运行器

- `systems/dialogue_runner_test.lua` 覆盖：合法图执行、未注册状态拦截、未注册事件拦截、effect 失败回滚。
- `LoadGraph` 对 `UNREGISTERED_STATE` 与 `UNREGISTERED_EVENT` 均有拦截实现。
- P2 视觉基准已记录：`FT_REF_01_调查HUD.png`、`ch01_ui_reference_market.png`。

## 表现层静态合规

- `systems/presentation/ui_hud_presenter.lua` 静态禁令检查：0 命中。
- 表现层仅订阅 `Dialogue.NodeChanged`、`Dialogue.ChoicesShown`，不写状态、不发事件、不执行条件求值。
- `systems/presentation/art_tokens.lua` 提供冷蓝黑、铜绿、米白、铜橙四色令牌。
- NFR-08 三项自查已注释：色彩语义、双通道传达、边缘信息/中心无干扰布局。

## 回归

- P1 Lua minitest：22/22 PASS。
- Python 资料库契约回归：退出码 0。
- 构建：UrhoX MCP build 成功。
