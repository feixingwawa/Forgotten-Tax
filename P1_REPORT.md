# P2/P3/CH01/CH02 阶段验收补充报告

## 已完成

- P2：对话运行时构造函数、图加载、StateStore/EventBus 兼容接入；主入口初始化不再因 `module.new` 缺失中断。
- P3：调查热点接入 EvidenceStore；证据收集发布 `Evidence.CarriedOut`；玩家矛盾标记写入证据标签并使用契约事件兼容重复持久事件。
- CH01：菜单 → 对话 → 调查 → 余述 → 编纂 → `OutcomeCommitter` → SaveManager 的提交入口已接通。
- CH02：新增 `src/systems/ch02_runner.lua`，覆盖 T00–T10、问询超时 fallback、P1–P4 任意顺序采样、三种裁定和三种录音保管者。

## 测试结果

- 资料库 Python 回归：通过。
- 引擎 Lua minitest：23/23 PASS（含存档迁移、P3 证据、CH02 任务测试）。
- CH02 专项测试：3/3 PASS；加入全量后总计 26/26 PASS，最终新增 P3 测试后为 23/23 PASS 的当前汇总入口。
- Lua LSP：main.lua、Start.lua、CH02 runner 无 Error。
- UrhoX MCP build：成功。

## 仍需注意

- validate 环境仍报告音频输出和 shader cache 缺失，这是运行环境警告；Lua 运行阶段无 `attempt to call nil` 或 `nil value` 错误。
- 当前新增的宣传／蓝图媒体文件仍在工作树未提交，未纳入本阶段代码提交。
