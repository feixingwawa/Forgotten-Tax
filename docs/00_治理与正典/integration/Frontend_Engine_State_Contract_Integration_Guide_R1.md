# 《遗忘税》前端／引擎状态契约与结局收束对接开发指南 R1

> **文档状态**：Draft · 技术对接基线  
> **适用对象**：客户端、玩法/任务、UI/UX、叙事系统、工具链、QA、技术美术与制作  
> **适用范围**：CH00–CH07、FIN《最后一次征税》、EP《空白家书》  
> **实现立场**：引擎无关；可落地为 Unity 的 ScriptableObject + C#、Unreal 的 DataTable + Gameplay Tags，或自研 JSON 数据管线。  
> **唯一事实源**：状态注册表、章节输出契约、事件目录、成就注册表与章节剧本。[1] [2] [3] [4]

---

## 一、目标与非目标

本指南解决的不是“如何把 YAML 读进游戏”这一单点问题，而是如何保证一段叙事选择在**任务、UI、存档、音画表现、成就、章节交接和终局**之间只有一份可追溯的事实。任何章节都可以有局部探索、镜头和临时谜题状态，但只有经过章节结算的 `chapter_outcome` 才能成为下一章可读的战役状态。

| 本指南必须保证 | 本指南明确不做 |
|---|---|
| 每个跨章选择有稳定 `state_id`、枚举值、写入事件与下游消费者。 | 不将 YAML 直接作为运行时热路径数据库。 |
| 章节完成是原子提交：核心事实、状态、事件和快照不会出现半写入。 | 不让 UI 文案、任务标题、演员台词或镜头标签充当条件。 |
| 记忆债务、关系姿态和表现标签不会移除主线事实、关键交互或无障碍信息。 | 不把“好感数值”暴露为可刷取 HUD 资源。 |
| 成就记录玩法与边界，不反向改变主线、资源、许可或结局。 | 不将成就解锁状态作为剧情条件。 |
| CH07 的九条宪章由玩家明确确认；终章只执行已确认的规则。 | 不由历史路线自动填出一套所谓“正确结局”。 |

> **一条总规则**：内容可以请求“读取已注册状态”或“提交已定义事件”；内容不能临时发明全局变量。

---

## 二、交付物与运行时职责

### 2.1 数据源文件

| 文件 | 归属 | 引擎导入产物 | 前端用途 |
|---|---|---|---|
| `Global_State_Registry_Draft.yaml` | 状态治理 | `StateDefinition[]`、枚举表、迁移表、条件白名单。 | 显示名/图标/可见性和开发调试页元数据。 |
| `CH00_CH04_State_Contracts.yaml` | 早期章节接口 | CH00–CH04 `ChapterContract`。 | 章节完成页和交接摘要。 |
| `CH05_FIN_State_Contracts.yaml` | 后段与终局接口 | CH05–FIN `ChapterContract`、论据映射、回归用例。 | 合唱、宪章、终章的可用模块列表。 |
| `Event_Catalog.yaml` | 事件治理 | `EventDefinition[]`。 | 调试事件流、成就 toast 的本地化入口。 |
| `Achievement_Registry.yaml` | 平台与玩家回顾 | `AchievementDefinition[]`。 | 成就页、无剧透提示、结算动画。 |
| `遗忘税_第七章至终章_剧本与全结局收束逻辑.md` | 终局叙事 | 由内容工具转出的 `EndingContentPack`。 | 宪章听证 UI、程序卡、城市/角色/家书后记模块。 |

### 2.2 推荐子系统边界

```mermaid
flowchart LR
    C[章节内容/任务节点] -->|请求写入局部状态| LS[Local Chapter Store]
    C -->|提交稳定事件| ED[Event Dispatcher]
    LS -->|章节结算| OC[Outcome Committer]
    ED --> EL[Event Log]
    OC --> SS[Campaign State Store]
    OC --> EL
    SS --> CE[Condition Evaluator]
    SS --> PR[Presentation Resolver]
    SS --> EC[Ending Composer]
    EL --> AR[Achievement Resolver]
    CE --> UI[前端/任务/对白条件]
    PR --> UI
    PR --> AV[音画与无障碍表现]
    EC --> FIN[CH07/FIN/EP 内容模块]
    AR --> PA[平台成就适配器]
    SS --> SG[SaveGame + Migration]
```

| 子系统 | 责任 | 禁止事项 |
|---|---|---|
| `LocalChapterStore` | 保存本章探索、谜题、镜头和临时协商位。 | 被下一章直接读取。 |
| `EventDispatcher` | 去重、记录、广播稳定事件。 | 直接修改任意 campaign state。 |
| `OutcomeCommitter` | 校验并原子写入 `chapter_outcome`。 | 接受未注册状态或缺失核心事实的 outcome。 |
| `CampaignStateStore` | 保存所有 `scope: campaign` 的状态与快照。 | 保存纯派生 UI 标签作为唯一事实。 |
| `ConditionEvaluator` | 用白名单表达式判断内容、任务和 UI 条件。 | 解析自由脚本、显示字符串或废弃旧键。 |
| `PresentationResolver` | 将债务、关系、事件和状态转换为音画/字幕/环境标签。 | 阻断主线、角色名、教程或无障碍替代。 |
| `AchievementResolver` | 在稳定事件与结算后评估非阻塞成就。 | 反向赋予资源、开关章节或改写结局。 |
| `EndingComposer` | 将九轴宪章、关系模式和表现债务组合为 FIN/EP 模块。 | 为玩家自动填九轴；给林珣创建永久零号席位。 |

---

## 三、运行时数据模型

### 3.1 StateDefinition

引擎导入器应将 YAML 解析为强类型定义。运行时只依赖导入后的二进制/JSON 包；源 YAML 保持为策划可审阅的真源。

```ts
// TypeScript 风格伪代码；C#/C++ 可一对一映射。
type StateScope = "session" | "chapter" | "campaign" | "presentation";

type StateDefinition = {
  stateId: string;                 // e.g. "chapter.ch06.public_testimony_mode"
  displayNameKey: string;          // e.g. "FT.STATE.CH06.PUBLIC_TESTIMONY_MODE"
  type: "enum" | "integer" | "array" | "set" | "object" | "semver";
  scope: StateScope;
  defaultValue: unknown;
  enumId?: string;
  allowedValues?: string[];
  owner: "narrative" | "quest" | "systems" | "ending" | "technology";
  writeEvents: string[];
  readSites: string[];
  irreversible?: boolean;
  accessibilityRules?: string[];
};
```

### 3.2 CampaignState 与 ChapterOutcome

`CampaignState` 是存档中的持久事实；`ChapterOutcome` 是章节结算时被签名/校验的传输对象。两者不可混用。

```ts
type CampaignState = {
  meta: {
    schemaVersion: string;         // 对应 meta.schema_version
    canonRevision: "R1";
  };
  progress: {
    completedChapters: Set<ChapterId>;
    currentCheckpoint: { chapterId: ChapterId; checkpointId: string };
  };
  values: Record<string, unknown>; // 键必须是注册 stateId
  eventLog: StoryEvent[];
  achievementLedger: Record<string, AchievementStatus>;
};

type ChapterOutcome = {
  chapterId: ChapterId;
  canonRevision: "R1";
  completedAt: string;             // ISO 8601
  irreversibleChoices: Record<string, string>;
  coreFactsGuaranteed: string[];
  campaignWrites: Record<string, unknown>;
  presentationTags: string[];
  eventIds: string[];
  readableSummaryKey: string;
};
```

**必须校验的字段**如下：

| 字段 | 校验 | 失败处理 |
|---|---|---|
| `chapterId` | 存在于章节枚举且与当前任务图一致。 | 拒绝提交，进入开发错误页。 |
| `canonRevision` | 与内容包、存档兼容。 | 执行迁移或显示不可兼容提示。 |
| `coreFactsGuaranteed` | 至少包含该章节契约的全部保证事实。 | 阻断章节完成；记录缺失项。 |
| `campaignWrites` | 键必须已注册、作用域为 campaign、值符合类型/枚举。 | 阻断提交。 |
| `eventIds` | 全部存在于事件目录并遵守持久性规则。 | 阻断提交或降级为开发构建警告。 |
| `presentationTags` | 不得包含“禁用主线/禁用字幕/隐藏角色名”类标签。 | 移除非法标签并记录错误。 |

### 3.3 Event 与幂等键

所有成就、存档审计和跨系统行为应从稳定事件读取。事件只代表“发生了什么”，不代表“这是正确选择”。

```ts
type StoryEvent = {
  eventId: string;                 // e.g. "Chapter06.PublicTestimonyConfirmed"
  chapterId: ChapterId;
  occurredAt: string;
  idempotencyKey: string;          // `${saveId}:${chapterId}:${eventId}:${decisionId}`
  payload: Record<string, unknown>;// 只允许白名单字段
  persistent: boolean;
};

function dispatchOnce(event: StoryEvent): void {
  if (eventLog.has(event.idempotencyKey)) return;
  validateEventAgainstCatalog(event);
  eventLog.append(event);
  achievementResolver.evaluate(event, campaignState);
}
```

> **禁止**：用 UI 点击次数、自动播放镜头、平台 callback 或“玩家已经拿到某成就”来创建剧情事件。

---

## 四、章节结算与存档事务

### 4.1 原子提交流程

章节完成必须是一次事务，而不是“先写变量、再跳转、最后存档”的串行临时操作。

```text
1. 任务图声明 ChapterCompleteRequested(CHxx)。
2. OutcomeBuilder 收集本章不可逆选择与已获得事实。
3. ContractValidator 验证 core facts、状态定义、类型、事件和 fallback 条件。
4. 建立 CampaignState 的不可变 candidate snapshot。
5. 写入 campaign_writes、completed_chapters、chapter outcome 摘要与事件日志。
6. 再次运行 Condition/ProtectedFact/Accessibility 校验。
7. 持久化 SaveGame；成功后才解锁下一章节入口。
8. 触发成就评估、表现缓存刷新与结算 UI。
```

```ts
function commitChapterOutcome(
  state: CampaignState,
  outcome: ChapterOutcome,
  contract: ChapterContract,
): CampaignState {
  validateOutcome(outcome, contract, state);

  const next = structuredClone(state);
  for (const [stateId, value] of Object.entries(outcome.campaignWrites)) {
    next.values[stateId] = validateStateWrite(stateId, value);
  }
  next.progress.completedChapters.add(outcome.chapterId);

  for (const eventId of outcome.eventIds) {
    dispatchOnce(toStoryEvent(eventId, outcome));
  }

  validateProtectedFacts(next, outcome.chapterId);
  validateNextChapterReachability(next, outcome.chapterId);
  return next;
}
```

### 4.2 章节链路与写入边界

| 章节 | 必须写入的关键状态 | 下章最小读取 | 失败安全 |
|---|---|---|---|
| CH00 | `chapter.ch00.first_case_outcome`、`chapter.ch00.hezhi_contact_basis`。 | CH01 的开场语气与首案引导。 | 无论首次处理方式，均进入镜市新委托。 |
| CH01 | 编纂框架、删节细节、带离证物、入口、关系/债务。 | CH02 的入口、可选回响。 | 缺油纸/铜铃时由余述和节拍采样补足核心线索。 |
| CH02 | 无梦裁定、录音保管人、潮息标签。 | CH03 的首个接触和 CH06 的区域回响。 | 保管人任一选择均有灯船/档案/工人替代路径。 |
| CH03 | 身份认定、归航通道、优先诉求、停止权、会话历史。 | CH04–CH07 的身份与撤回表达。 | 撤回和低关系只改变关系/日志，不阻断主线。 |
| CH04 | 替位政策、不可替代项、宪章论据。 | CH05 入场、CH07 听证。 | 四种政策均收束到断潮闸。 |
| CH05 | 责任结构、档案边界。 | CH06 合唱话语和责任模板。 | 12 种组合均生成三类证词池。 |
| CH06 | 公共证词形式、清算响应。 | CH07 的开场压力与听证模块。 | 16 种组合均进入 CH07。 |
| CH07 | 九轴宪章、林珣关系模式。 | FIN 程序池与 EP 后记。 | 任何九轴组合均可处理闻霁第一案。 |
| FIN/EP | `ending.*` 表现摘要、完成事件。 | 平台结算与 New Game Plus。 | 不创建“永久零号席位”状态。 |

### 4.3 局部状态提升规则

`local.*` 状态只能在当前章/场景使用。章节结束时必须通过映射提升为 outcome 中声明的 campaign 字段；未映射项应销毁或折叠为日志。

| 局部示例 | 不可跨章直读原因 | 合法提升方式 |
|---|---|---|
| `local.ch02.sleep_debt` | 这是本章试玩/节奏数值，不能成为后续剧情惩罚。 | 压缩为 `chapter.ch02.interest_tag` 和 `memory.debts` 的表现记录。 |
| `local.cohabitation.tension` | 实时张力不是道德分数，也不稳定。 | 会话关闭后保存许可、归还状态、后果标签。 |
| `local.ch06.order` | 合唱临时排序服务当前演出。 | 仅将最终 `public_testimony_mode` 写入 campaign。 |
| `local.ch07.draft_order` | 条款编辑过程不应改变结局。 | 仅在九轴明确确认后写入 `constitution.axes`。 |

---

## 五、前端接入规范

### 5.1 UI 只能订阅可见、可派生状态

前端不得读取存档内部结构后自行推断叙事。应通过 `NarrativeViewModel` 获取已解析的显示数据，并将本地化、可访问性、债务表现与权限状态一并处理。

```ts
type NarrativeViewModel = {
  chapterId: ChapterId;
  chapterTitleKey: string;
  objectiveKey: string;
  selectedFacts: Array<{ id: string; labelKey: string; readable: boolean }>;
  availableChoices: ChoiceViewModel[];
  presentation: PresentationProfile;
  accessibility: AccessibilityProfile;
};

type ChoiceViewModel = {
  choiceId: string;
  labelKey: string;
  consequencePreviewKey?: string;
  isAvailable: boolean;
  unavailableReasonKey?: string;   // 不显示“数值不足”，显示世界内理由
  requiresExplicitConfirm: boolean;
  confirmationKey?: string;
};
```

| UI 模块 | 读取来源 | 必须展示 | 不得展示 |
|---|---|---|---|
| 卷宗夹/任务页 | `ChapterOutcome`、已保证事实。 | 已确认事实、可返回的档案条目。 | 局部谜题变量、隐藏关系分。 |
| 身份共居界面 | 会话权限、锚定物、归还条件。 | 声音/动作/记忆许可、期限、撤回入口。 | “控制欲/好感”数值化仪表。 |
| CH05 听证 UI | 责任结构、档案边界。 | 谁承担什么、谁可撤回、空白是否被声明。 | 单一“正确答案”提示。 |
| CH06 合唱 UI | 三类证词、称呼、范围、撤回规则。 | 每位发言者的授权范围、退出条件与来源。 | 强制把个体压缩成“最佳代表”。 |
| CH07 九格卷宗厅 | `constitution.axes` 草案、论据标签。 | 每条规则的支持者、担忧者、代价和明确确认。 | “推荐宪章”或基于历史选择的自动预选。 |
| FIN 程序卡 | 已确认九轴 + 闻霁案事实。 | 引用的宪章条款、可执行程序、不可消除代价。 | 与已写宪章冲突的快捷选项。 |
| EP 家书 | 城市骨架、林珣关系模式、债务表现档案。 | 可访问的文本替代、退出/留白说明。 | 以债务隐藏核心署名或结局读法。 |

### 5.2 Choice 的确认与撤回交互

每一个不可逆选择都必须使用两步确认：阅读后确认，而不是弹出“你确定吗”。玩家要能理解自己在确认**什么事实、谁受影响、是否还有撤回窗口**。

```text
选择卡 → 展开后果摘要 → 阅读支持/担忧/代价 → 明确确认 → 写入事件 → 更新局部视图
```

| 类型 | UI 要求 | 事件写入 |
|---|---|---|
| 可逆局部选择 | 可返回、可重排、无 campaign 写入。 | 无或 chapter-local event。 |
| 许可/共居选择 | 显示许可范围、期限、锚定物、随时撤回入口。 | `Cohabitation.PermissionGranted`。 |
| 章节裁定 | 显示核心事实、下章回响与回退保障。 | `ChapterXX.*Confirmed` + outcome。 |
| CH06 代读 | 强制展示原主、授权范围和删除/删改说明。 | `Representation.AccountabilityLogged`。 |
| CH07 条款 | 显示支持、反对、现实代价，要求单独确认。 | `Ending.ConstitutionClauseConfirmed`。 |

### 5.3 无障碍与债务表现

债务必须表现为“感知上的代价”，而不是“玩家失去理解剧情的权利”。`PresentationResolver` 需要在每一个表现标签旁带替代键。

```ts
type PresentationProfile = {
  audioFilters: string[];
  subtitleEffects: string[];
  worldEffects: string[];
  accessibilityFallbacks: Array<{
    effectId: string;
    fallbackKey: string;
    enabledByDefault: boolean;
  }>;
};
```

| 债务/标签 | 可用表现 | 强制替代 |
|---|---|---|
| `NAMELESS` | 环境称呼淡去、卷宗边缘缺字。 | 字幕/卷宗显示“此处有被删节的称呼”并提供可读身份卡。 |
| `WHITE_FIRE` | 高亮泛白、光源不稳定。 | 高对比/舒适度开关与文本说明。 |
| `SILENCE` | 一段可感知空白、低频潮声。 | 字幕标注“此处有被撤回的声音”，不得只用静音。 |
| `BROKEN_PROMISE` | 物件纹理裂开、台词停顿。 | 卷宗提供不带镜头效果的事实摘要。 |

---

## 六、条件表达与内容工具

### 6.1 允许的条件语言

内容编辑器只暴露注册表允许的声明式条件。推荐将条件编译为 AST，禁止直接执行字符串表达式。

```ts
type Condition =
  | { op: "equals"; stateId: string; value: string }
  | { op: "contains"; stateId: string; value: string }
  | { op: "atLeast"; stateId: string; value: number }
  | { op: "has"; stateId: string }
  | { op: "all"; children: Condition[] }
  | { op: "any"; children: Condition[] }
  | { op: "not"; child: Condition };
```

```json
{
  "op": "all",
  "children": [
    { "op": "equals", "stateId": "chapter.ch06.public_testimony_mode", "value": "PLAYER_PROXY" },
    { "op": "contains", "stateId": "constitution.evidence_tags", "value": "REPRESENTATION_REQUIRES_ACCOUNTABILITY" }
  ]
}
```

| 合法 | 非法 |
|---|---|
| `equals(chapter.ch03.return_policy, OPEN_CHANNEL)` | `if (subtitleText.includes("归航"))` |
| `contains(constitution.evidence_tags, CONSENT_CAN_BE_WITHDRAWN)` | `if (relationshipScore > 62)` |
| `all([has(progress.completed_chapters), ...])` | `if (camera == "closeup_03")` |
| `not(has(legacy.CH01_APPROACH))` | `if (achievementUnlocked("..."))` |

### 6.2 内容构建期静态检查

每次内容构建应至少做以下检查：

1. 所有状态条件对应已注册的 `state_id`；
2. 枚举值属于该状态引用的 enum；
3. 写入事件存在于事件目录；
4. 章节 outcome 满足 contract 的所有 `guarantees`；
5. 带债务/关系差异的场景仍保留 `core_facts_guaranteed`；
6. 成就触发不含 UI、镜头、实时张力、强制调用或平台状态；
7. CH07 每个宪章轴至少保留两种可确认值；
8. FIN 每个合法九轴组合都至少存在一个可执行程序。

---

## 七、结局收束实现

### 7.1 EndingComposer 输入与输出

```ts
type EndingInput = {
  axes: Record<
    | "private_memory"
    | "withdrawal_right"
    | "public_safety_limit"
    | "victim_priority"
    | "collective_responsibility"
    | "identity_cohabitation"
    | "representation_right"
    | "tax_burden"
    | "uncertainty_tolerance",
    string
  >;
  linxunRelationMode: "WITNESS" | "SIBLING_MEMORY" | "DECLARED_BLANK" | "WITHDRAWN_TRACE";
  clearanceResponse: string;
  petitioner: string;
  evidenceTags: Set<string>;
  memoryDebts: MemoryDebt[];
  sessionHistory: CohabitationSession[];
};

type EndingPlan = {
  citySpine: "WITNESS_CITY" | "FRAGILE_COEXISTENCE" | "QUIET_BREAKWATER" | "UNOWNED_TIDE" | "DECLARED_BLANK";
  firstCaseProcedures: ProcedureCard[];
  cityEpilogueModules: string[];
  characterEpilogueModules: string[];
  letterModule: string;
  presentationProfile: PresentationProfile;
};
```

### 7.2 生成顺序

```text
验证九轴完整 → 生成可用条款程序 → 解析城市骨架 → 生成闻霁第一案卡
→ 加载 CH03 诉求人/CH05 责任/CH06 合唱的角色回响 → 叠加债务表现
→ 选择林珣家书模块 → 输出 EP 播放清单。
```

| 步骤 | 必须事实 | 不允许的捷径 |
|---|---|---|
| 宪章验证 | 九轴全部非空并带 `Ending.ConstitutionClauseConfirmed` 记录。 | 用 evidence tags 代填轴值。 |
| 程序生成 | 至少一个程序兼容闻霁撤回边界与即时管道风险。 | 重新给玩家一套违反已写宪章的“最佳选项”。 |
| 城市骨架 | 从已确认条款解析主镜头。 | 将骨架当作唯一结局/道德排名。 |
| 角色回响 | 读取诉求人、责任结构、合唱形式与日志。 | 让任一关系值取消核心后记。 |
| 感知层 | 叠加债务与辅助替代。 | 用债务隐藏家书、程序或字幕事实。 |

### 7.3 城市骨架解析

```ts
function resolveCitySpine(axes: EndingInput["axes"]): EndingPlan["citySpine"] {
  if (axes.private_memory === "DECLARED_BLANK"
      && axes.uncertainty_tolerance === "REFUSE_FALSE_FINALITY") {
    return "DECLARED_BLANK";
  }
  if (["VISIBLE_DISTRIBUTION", "REVOCABLE_ROTATION"].includes(axes.collective_responsibility)) {
    return "WITNESS_CITY";
  }
  if (["FRAGILE_COEXISTENCE", "TIME_BOUND_NEGOTIATION"].includes(axes.uncertainty_tolerance)) {
    return "FRAGILE_COEXISTENCE";
  }
  if (axes.collective_responsibility === "EMERGENCY_SINGLE_BEARER") {
    return "QUIET_BREAKWATER";
  }
  return "UNOWNED_TIDE";
}
```

此函数只解析**主镜头与后记语气**。所有九条条款仍以独立模块生效；不得因为城市骨架是 `WITNESS_CITY` 就把玩家写下的其他条款静默替换。

### 7.4 FIN 第一案的 UI 规则

闻霁个案的程序卡必须由已确认条款生成。每张卡至少显示三项：引用规则、能保护的事实、无法消除的代价。

| 程序卡 | 典型条件 | UI 文案结构 |
|---|---|---|
| 限定共享审查 | 范围共享 + 留痕撤回 + 可分责任。 | “公开动作的安全事实；撤回姓名；由谁在 90 天后复审。” |
| 来源不公开的危险通知 | 不征用 + 即时撤回 + 公开空缺。 | “先修复管道；不公开母亲身份；责任暂不伪造归属。” |
| 共同注释卷宗 | 公共证词 + 共同复审 + 多方见证。 | “三方分别写下事实和异议；没有一人替所有人定稿。” |
| 不命名的证词保全 | 留白 + 不删除证词 + 拒绝伪定稿。 | “保留危险和未命名来源；承认城市暂时无法写成唯一版本。” |
| 短期检修令 | 透明紧急 + 单人承接 + 明确到期。 | “指定今日执行者；公开日志；到期自动复审。” |

---

## 八、存档、迁移与回放

### 8.1 SaveGame 载入顺序

```text
反序列化 → 读取 meta.schema_version → 执行纯函数迁移链 → 校验 canon revision
→ 校验所有 state 值 → 重放稳定事件索引 → 重建表现缓存 → 恢复检查点。
```

| 情况 | 必须行为 |
|---|---|
| R0 旧键存在 | 映射为 R1 状态，并保留只读 migration audit。 |
| 枚举值未知 | 停止加载到可操作界面，显示版本不兼容/修复信息；不得猜测默认值。 |
| 局部状态缺失 | 根据最近已提交 `ChapterOutcome` 重建该章节安全检查点。 |
| 平台成就同步失败 | 本地 `achievementLedger` 继续记录，稍后补发；不得回滚剧情。 |
| 事件重复 | 用 `idempotencyKey` 忽略重复，并保留首次发生时间。 |

### 8.2 开发调试工具

推荐建立不进入正式玩家界面的 `Narrative Inspector`：

| 工具页 | 必须能力 |
|---|---|
| State Viewer | 显示 campaign 状态、定义来源、最后写入事件、消费者与存档版本。 |
| Chapter Outcome Preview | 预览当前章节结算将写入什么、缺什么核心事实、下章回响是什么。 |
| Event Timeline | 按章节/事件 ID 查看、过滤、导出事件日志与幂等键。 |
| Ending Sandbox | 输入合法的九轴/CH06 状态，预览城市骨架、闻霁程序和 EP 模块。 |
| Accessibility Preview | 模拟 `NAMELESS`、`SILENCE` 等债务，并确认字幕/卷宗替代可读。 |
| Achievement Preview | 显示已满足/未满足条件与触发事件，不允许在此写入平台成就。 |

---

## 九、测试策略与 CI 门禁

### 9.1 必跑测试

```bash
python3 -m unittest discover -s tests -v
```

现有资料库测试覆盖状态声明、早期章节契约、状态消费者、成就事件、CH05→CH06 组合、CH06→CH07 组合、撤回回退、债务不锁终局、宪章显式确认和林珣退出保护。[5]

引擎工程接入后应新增如下自动化层：

| 测试层 | 示例 | 阻断级别 |
|---|---|---|
| Schema 单元测试 | enum 写入值、未知 state、scope 越界。 | P0。 |
| Outcome 集成测试 | 每章最短路径仍提交完整核心事实与可进入下章。 | P0。 |
| Save/Load 回归 | CH01–CH07 各章检查点、R0→R1 迁移、章节途中恢复。 | P0。 |
| UI 合约测试 | ChoiceCard 显示撤回/确认；债务有文本替代。 | P0。 |
| 结局组合测试 | CH06 16 组合 × 九轴基线；每种有 FIN 程序。 | P0。 |
| 平台适配测试 | 成就离线补发、重复事件不重复解锁。 | P1。 |
| 演出冒烟测试 | 每个城市骨架/林珣关系模块可加载。 | P1。 |

### 9.2 最小落地排期

| 阶段 | 目标 | 主要产出 |
|---|---|---|
| Sprint 1 | 状态与存档核心。 | 导入器、`CampaignStateStore`、校验器、R0→R1 迁移、开发查看器。 |
| Sprint 2 | 章节结算与 UI 条件。 | `OutcomeCommitter`、条件 AST、卷宗/共居/选择确认 UI、CH01–CH03 垂直切片。 |
| Sprint 3 | 后段逻辑与表现。 | CH05/CH06 合唱、事件/成就、债务表现、撤回回退。 |
| Sprint 4 | 宪章与终局。 | 九格卷宗厅、`EndingComposer`、闻霁程序卡、EP 模块、全组合回归。 |

---

## 十、合并前检查清单

| 角色 | 必须确认 |
|---|---|
| 叙事 | 新选择是否有已注册状态/事件？是否写入 outcome？是否有下游消费者？ |
| 任务/关卡 | 任一低关系、撤回、缺失可选线索路径是否仍可得到 core facts？ |
| UI/UX | 是否展示范围、期限、撤回、支持者、担忧者与代价？是否不存在善恶数值暗示？ |
| 客户端 | 状态写入是否经过 schema 校验与幂等事件？是否禁止 local 跨章读取？ |
| 存档 | schema 迁移、章节事务、重复事件和断电恢复是否覆盖？ |
| 音画/无障碍 | 债务效果是否都有字幕、文字、视觉或可关闭替代？ |
| QA | 是否跑过最短路径、16 种 CH06 组合、九轴基线、所有林珣退出形式？ |
| 发行 | 平台成就是否只在本地 ledger 成功后异步同步，且失败不影响存档？ |

## References

[1]: ../state/Global_State_Registry_Draft.yaml "全局状态注册表"
[2]: ../state/CH00_CH04_State_Contracts.yaml "CH00–CH04 状态接口与章节输出契约"
[3]: ../state/CH05_FIN_State_Contracts.yaml "CH05–FIN 状态接口与章节输出契约"
[4]: ../state/Event_Catalog.yaml "叙事事件目录"
[5]: ../../../tests/test_story_contract_integration.py "跨章节状态契约测试"
[6]: ../../01_章节剧本/遗忘税_第七章至终章_剧本与全结局收束逻辑.md "CH07、终章与全结局收束逻辑"
