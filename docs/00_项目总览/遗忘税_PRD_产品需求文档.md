# 《遗忘税》产品需求文档（PRD）

| 项目 | 内容 |
|---|---|
| 版本 | V1.4 |
| 正典 | Canon R1 |
| 状态 Schema | 1.1.0 |
| 执行范围 | TapTap Maker / UrhoX / Lua 5.4 单机叙事切片 |

## 1. 产品概述

《遗忘税》是发生在**未潮港**的调查式叙事游戏。玩家作为记忆税务执行人，在 CH00–CH07–EP 的章序中调查矛盾记忆、保留或删节公共叙述，并承担不可逆的关系与城市后果。产品不提供“唯一正确答案”；证据冲突用于提示与后果强度，而不锁死主线。

## 修订记录

| 版本 | 修订内容 |
|---|---|
| V1.0 | 初始叙事产品与章节需求基线。 |
| V1.1 | §5 契约对齐：将状态、事件与章节结果纳入可验证的正典约束。 |
| V1.2 | NFR-08/§8.4 美术门/FR 视觉基准：新增视觉基准强制阅读、美术三要素自查与验收门。 |
| V1.3 | 纳入平台内 3D 升级专项（FR-11～FR-16、NFR-09～NFR-12、里程碑 T1–T3、§8.5 验收门）；详见《遗忘税_平台内3D升级PRD》。 |
| V1.4 | 并入可控角色探索范式升级（里程碑重构为 T1–T4、新增 FR-17～FR-19、NFR-13、§8.5 移动交互确定性测试项）；详见《遗忘税_平台内3D升级PRD》V2.0。 |

## 2. 里程碑定义

| 编号 | 名称 | 交付 | 验收 | 美术基准 |
|---|---|---|---|---|
| P0 | 工程与正典门槛 | PRD、Start、src 骨架、契约副本 | 17 项资料库测试通过 | FT_REF_01–05 |
| P1 | 叙事核心运行时 | YAML 加载、契约、状态、事件、条件、结果提交 | 6 模块 TDD 全绿 | 无直接页面资产 |
| P2 | 对话运行器与 HUD | 图对话、状态驱动 HUD | 未注册 ID 拦截、表现层只读 | FT_REF_01、ch01_ui_reference_market.png |
| P3 | 调查与证据 | 热点、证据、手动矛盾连线 | Evidence 事件与证据板只读 | FT_REF_02、ch01_ui_evidence_board.png |
| P4 | 余述与编纂 | 多视角余述、叙述编纂 | 观点完成与删节后果可存档 | FT_REF_03、FT_REF_04、ch01_ui_recollection_viewpoints.png、ch01_ui_compilation_choice.png |
| P5 | CH01 纵向切片 | 对话、调查、余述、编纂串联 | 通关矩阵与存档往返 | CH01 五张 UI/平衡基准 |
| P6 | 数值与债务 | 借潮簿、锚点、债务演出 | 不产生主线软锁 | ch01_balance_overview.png |
| P7 | 跨章正典 | CH02–EP 内容契约接入 | 章序与事件目录对齐 | 后续章节视觉基准 |
| P8 | 表现联调与发布验收 | 全页面、音频、性能、可访问性 | §8 全部验收门 | FT_REF_01–05 + CH01 五图 |
| T1 | 视差与转场（3D 升级阶段一） | FR-15 全部调查页视差背景、FR-12 首版城市全景 | NFR-10 性能达标；关闭档回落正确；美术门通过；工期估算 3–6 人·周 | 3D 场景对照 FT_REF 色彩令牌 |
| T2 | 角色移动与章节枢纽（3D 升级阶段二） | FR-17 移动系统、FR-18 NPC 对话交互、「灯下栈桥」枢纽探索首版 | 摇杆移动与导航网格贴边滑动实机可玩；对话圈触发成功载入既有对话图；同目标重复触发结果一致 + 存档往返比对通过（NFR-13）；既有回归全绿；工期估算 5–10 人·周 | FT_REF_03 对照 |
| T3 | 余述与运镜（3D 升级阶段三） | FR-13 首个余述 3D 场景、FR-14 运镜节点类型 | CH01 余述实机可玩；机位切换无状态污染；回归全数 PASS；存档往返一致；工期估算 4–7 人·周 | FT_REF_03 对照 |
| T4 | 补夜号与定版（3D 升级阶段四） | FR-16 补夜号 B1 可控探索、FR-19 任务点交互、FR-11 设置页、回落映射表定稿 | S3 场景 30 FPS 达标；三档切换全流程通关；任务点三态联动正确；Go/No-Go 评审产出结论；工期估算 7–14 人·周 | FT_REF_01–05 + 蓝图白盒规格 |

> 3D 升级四阶段的详细分级规范（S0–S3）、资产预算与阶段门禁定义见专项文档《遗忘税_平台内3D升级PRD》（V2.0）§02/§05/§06。上一阶段未过门不开下一阶段。

## 3. 功能需求（FR）

- **FR-01 叙事入口**：提供章节入口、继续记录、新建记录、卷宗回望、设置与退出。视觉基准：FT_REF_05_主菜单.png。
- **FR-02 对话调查**：展示说话人、问题、选择与线索不足状态；选择写入已注册状态或事件。视觉基准：FT_REF_01_调查HUD.png。
- **FR-03 调查热点**：场景热点可被观察、调查、归档，且重复点击有状态反馈。视觉基准：ch01_ui_reference_market.png。
- **FR-04 证据板**：按私人记忆／事件核心／公共法律展示证据，并允许玩家手动标记矛盾。视觉基准：FT_REF_02_证据板.png。
- **FR-05 余述重建**：在多个观看位置切换、记录残留并显示稳定度。视觉基准：FT_REF_03_余述重建.png。
- **FR-06 叙述编纂**：选择公共叙述骨架并锁定删节细节，明确保存不等于其他版本为假。视觉基准：FT_REF_04_叙述编纂.png。
- **FR-07 章节结果提交**：章节完成以原子事务写入 campaign 状态及稳定事件。视觉基准：ch01_ui_compilation_choice.png。
- **FR-08 本地存档**：保存运行时 Snapshot、事件日志和章节位置，并支持读档往返。视觉基准：ch01_balance_overview.png。
- **FR-09 主菜单与设置**：支持横竖屏、DPR、键鼠和触摸的入口操作。视觉基准：FT_REF_05_主菜单.png。
- **FR-10 可访问性表现**：重要信息同时使用文字、颜色、印章／线条等至少两种通道。视觉基准：FT_REF_01_调查HUD.png。
- **FR-11 3D 呈现开关与降级**：设置页提供精致／流畅／关闭三档画质，变更即时生效并持久化；「关闭 3D」档全量回落 S0 等价物且必须可通关。详见专项 PRD §03。
- **FR-12 章节间城市过场 3D 环视**：章节提交后的固定机位全景漂移过场，节点与引言取自内容层 `transition_panorama` 字段组，纯表现无状态写入。详见专项 PRD §03。
- **FR-13 余述重建空间化**：余述观看位置轨映射为场景内预设机位，稳定度驱动雾效与镜头漂移三层反馈；机位与稳定度存于 local_draft，线索文字等价物永远完整。详见专项 PRD §03。
- **FR-14 关键节点脚本化运镜**：以对话图 `cine` 节点类型实现，单段 ≤20s、单章累计 ≤90s；跳过无状态差异，存档点位于运镜结束后的常规节点。详见专项 PRD §03。
- **FR-15 调查场景 2.5D 视差背景（S1）**：远中近三层视差背景（≤3000 面），热点仍为 2D 叠加层，语义不变。详见专项 PRD §03。
- **FR-16 CH02 补夜号场景 3D 化（S3）**：B1 可控角色探索——玩家角色沿导航网格移动，NPC 对话圈与任务点交互回流既有对话图与任务系统；S3 等级唯一持有者，实测数据作为 Go/No-Go 决策输入。详见专项 PRD §03。
- **FR-17 角色控制与移动**：摇杆／方向输入驱动玩家角色在导航网格内八向移动，贴边滑动、固定跟随镜头；两帧行走动画无骨骼系统；对话、运镜与菜单期间 `runtime.input_lock` 锁输入。详见专项 PRD §03。
- **FR-18 NPC 交互**：进入对话圈（默认半径 2m）浮现交互按钮，点击确认后载入既有对话图入口；名牌常驻、最近者高亮挂按钮；重复触发走既有对话图分支，无表现层状态镜像。详见专项 PRD §03。
- **FR-19 任务点交互**：任务点以青绿菱形标记呈现空心呼吸／实心／金色光晕三态；按钮按任务态提供接取／查看／提交；提交类操作经 result_committer 原子写入既有任务状态表。详见专项 PRD §03。

## 4. 非功能需求（NFR）

- **NFR-01 契约唯一源**：状态与事件仅以 `docs/00_治理与正典/state/*.yaml` 五件套为事实源；运行时副本只用于加载。
- **NFR-02 原子性**：章节写入或事件发布失败必须回滚，不允许半提交。
- **NFR-03 正典稳定性**：不得发明未注册 state_id、event_id 或跨章读取 local.*。
- **NFR-04 可测试性**：运行时核心必须有测试优先覆盖，资料库契约测试不得回归。
- **NFR-05 可存档性**：状态 Snapshot 为深拷贝纯 Lua 数据，能够 Restore。
- **NFR-06 表现层隔离**：表现层订阅状态／事件，禁止 Set、Publish、Eval。
- **NFR-07 多设备适配**：raw NanoVG 使用系统逻辑分辨率与 DPR；输入坐标按 DPR 转换。
- **NFR-08 美术符合性**：UI、表现层、场景任务开工前必须查看对应基准图；自查**色彩语义／双通道／布局**，并在合入前填写 §8.4 美术符合性验收门。
- **NFR-09 表现层隔离延伸**：3D 场景控制器视同表现层组件，禁止 Set / Publish / Eval；静态禁令扫描扩展至 3D 目录且零命中。
- **NFR-10 性能门**：目标机型（2020 年前后中端安卓）3D 页面 ≥30 FPS、页面加载 ≤3s、内存峰值增量 ≤150MB；实机录屏与 profiler 报告归档。
- **NFR-11 全量降级完整性**：「关闭 3D」档下全程可通关；每个 3D 页面在专项 PRD §07 登记回落映射后方可合入。
- **NFR-12 资产预算硬门**：场景面数与贴图分辨率不得超过专项 PRD §05 分级预算；超规格资产构建期报警拒收。
- **NFR-13 移动交互确定性**：角色移动至任一交互目标并重复触发，结果完全一致；任务点状态每帧从既有任务状态表推导，表现层零镜像副本。验收方式：同目标重复触发回归测试 + 存档往返一致性比对。

## 5. 数据契约对齐规范

### 5.1 campaign state（11 个跨章核心状态）

以下名称、类型、scope 与五份 YAML 真源逐字保持一致；表列的是跨章运行时首先覆盖的 11 项核心状态，其他注册状态同样受 NFR-01 约束。

| state_id | type | scope | 真源 |
|---|---|---|---|
| meta.schema_version | semver | campaign | Global_State_Registry_Draft.yaml |
| meta.canon_revision | enum | campaign | Global_State_Registry_Draft.yaml |
| progress.completed_chapters | set<chapter_id> | campaign | Global_State_Registry_Draft.yaml |
| progress.current_checkpoint | object | campaign | Global_State_Registry_Draft.yaml |
| world.city_order | enum | campaign | Global_State_Registry_Draft.yaml |
| memory.anchors | array<object> | campaign | Global_State_Registry_Draft.yaml |
| memory.debts | array<object> | campaign | Global_State_Registry_Draft.yaml |
| constitution.evidence_tags | set<string> | campaign | Global_State_Registry_Draft.yaml |
| constitution.axes | object | campaign | Global_State_Registry_Draft.yaml / CH05_FIN_State_Contracts.yaml replaces |
| chapter.ch00.first_case_outcome | enum | campaign | CH00_CH04_State_Contracts.yaml |
| chapter.ch00.hezhi_contact_basis | enum | campaign | CH00_CH04_State_Contracts.yaml |

### 5.2 事件域

`Event_Catalog.yaml` 的物理章节键为 CH00、CH01、CH02、CH03、CH04、CH05、CH06、CH07_FIN_EP；为了覆盖该合并域内的稳定事实，运行时校验使用下列 11 个逻辑事件域，事件 ID 必须逐字来自目录。

| 逻辑事件域 | 已注册事件示例 |
|---|---|
| CH00 阅读 | Chapter00.LetterRead |
| CH00 定案 | Chapter00.FirstCaseConfirmed、Chapter00.HezhiContactEstablished |
| CH01 调查 | Chapter01.MultiAccountEvidenceConfirmed、Evidence.CarriedOut |
| CH01 编纂 | Compilation.Confirmed、Compilation.DetailErased |
| CH02 回潮 | Chapter02.ReturnListConfirmed、Chapter02.DecreeConfirmed |
| CH03 共居 | Cohabitation.PermissionGranted、Chapter03.IdentityRecognized |
| CH04 替位 | Chapter04.SubstitutionPolicyConfirmed、Chapter04.NonSubstitutableDeclared |
| CH05 交叉见证 | Chapter05.CrossWitnessConfirmed、Chapter05.RecordBoundaryConfirmed |
| CH06 拒缴日 | Chapter06.PublicTestimonyConfirmed、BlankSeat.Declared |
| CH07 宪章 | Chapter07.ConstitutionFinalized、Chapter07.LinxunWithdrawalResolved |
| FIN/EP 结局 | Ending.ConstitutionApplied、Epilogue.Completed |

### 5.3 违规拦截规则

1. 任何 `local.ch01.commitments` 等未注册或跨章 local.* 引用，必须在 LoadGraph／Set 前返回 `UNREGISTERED_STATE`。
2. 任何 `Dialogue.Completed` 等未注册事件，必须在 Publish／图加载前返回 `UNREGISTERED_EVENT`。
3. 任何 persistent 事件重复发布、不可逆状态改值或章节提交中途失败，必须拒绝或回滚，保持提交前 Snapshot。

## 6. 三层架构

```text
内容层（YAML / JSON，只读） → 运行时层（6 模块，唯一写入点） → 表现层（订阅事件，只读渲染）
```

- 内容层：治理正典 YAML、章节 JSON／Lua 内容；不得被运行时写回。
- 运行时层：`yaml_loader`、`contract_loader`、`state_store`、`event_bus`、`condition_evaluator`、`result_committer`。
- 表现层：HUD、对话、证据板、余述、编纂；**禁止 Set/Publish/Eval**，只订阅事件和读取状态快照。

## 7. 正典治理引用

- 城市名统一为：**未潮港**。
- 章序统一为：**CH00–CH07–EP**。
- 章节命名和 ADR 采用：**ADR-CAN-003**。
- **全港拒缴日**发生在 **CH06**。
- 术语统一：记忆税、借潮簿、余述、叙述编纂、证据板、campaign、local、正典；不得混用未注册同义词作为状态或事件 ID。

## 8. 验收体系

### 8.1 资料库 17 项

执行 `python -m unittest discover -s tests -v`；所有资料库契约测试必须通过。

### 8.2 运行时 TDD

六模块各自先有红测，再实现；最少覆盖 YAML 加载、重复状态、状态强类型、事件持久化去重、嵌套条件、章节原子提交。

### 8.3 通关矩阵+存档往返

对 CH00／CH01 的主要选择矩阵执行：提交 → Snapshot → 新 Store Restore → Get/事件日志一致；非法值和第二次持久事件不得污染存档。

### 8.4 美术符合性验收门

| 自查项 | 通过条件 | 证据 |
|---|---|---|
| 色彩语义 | 冷蓝黑底、铜绿／米白结构色；铜橙仅为玩家关注或矛盾标记 | art_tokens 与截图对照 |
| 双通道 | 重要风险和状态同时有文字与印章／线条／音频等第二通道 | 页面交互截图 |
| 布局 | 边缘信息、中心无干扰；证据板三栏；竖屏和 DPR 不错位 | 多分辨率验证 |

### 8.5 3D 性能门与回落完整性测试

适用于全部 T1–T4 阶段交付的 3D 页面，验收标准定义见专项 PRD §04（NFR-09～NFR-13）与 §07（回落映射表）：

| 测试项 | 通过条件 | 证据 |
|---|---|---|
| 性能门（NFR-10） | 目标机型 3D 页面 ≥30 FPS、加载 ≤3s、内存峰值增量 ≤150MB | 实机录屏 + profiler 报告归档 |
| 回落完整性（NFR-11） | 「关闭 3D」档全流程通关，各页面回落形态语义一致、进度互通 | 关闭档通关回归录屏 |
| 表现层隔离（NFR-09） | 3D 目录静态禁令扫描（Set/Publish/Eval）零命中；机位切换后存档往返一致 | 扫描日志 + 存档往返测试 |
| 移动交互确定性（NFR-13） | 同一交互目标重复触发结果完全一致；任务点状态从既有任务状态表每帧推导，表现层无镜像副本；探索位置存档往返后恢复一致 | 同目标重复触发回归记录 + 存档往返比对报告 |
| 资产预算（NFR-12） | 全部 3D 资产通过构建期预算检查，无超规格拒收记录 | 构建管线检查报告 |
| Go/No-Go 备忘（T4 收口） | S3 面数水位、帧率余量（含角色移动与跟随镜头开销）、制作耗时实测数据归档 | 数据备忘文档 |

## 9. 参考索引

1. `docs/00_治理与正典/state/Global_State_Registry_Draft.yaml`
2. `docs/00_治理与正典/state/CH00_CH04_State_Contracts.yaml`
3. `docs/00_治理与正典/state/CH05_FIN_State_Contracts.yaml`
4. `docs/00_治理与正典/state/Event_Catalog.yaml`
5. `docs/00_治理与正典/state/Achievement_Registry.yaml`
6. `docs/05_页面与体验规范/reference_images/`（FT_REF_01–05 与 CH01 五张视觉参考图目录）
