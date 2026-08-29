# 《遗忘税》UI 音频触发逻辑与接入说明 R1

> **本文件的作用**：说明客户端、UI、任务、叙事系统与音频中间件如何消费 `audio/FT_UI_Audio_Event_Catalog_R1.yaml`。YAML 是**事件与参数的可导入真源**；本文件定义接入顺序、调用边界、伪代码、错误处理与自动化验收。音频系统只能消费已验证的页面状态、表现参数或稳定事件，绝不能反向写入剧情。[1] [2]

## 一、接入总览

音频请求分为三类：`ui` 是页面瞬态反馈；`system` 是加载、设置和无障碍变化；`stable_story` 是对 `EventDispatcher` 已成功分发的稳定叙事事件的只读订阅。`ui` 与 `system` 不创建故事事件；`stable_story` 必须使用故事事件的幂等键，保证读档、回放或重复回调不产生双重落印、双重结算或重复高影响音效。[2]

```mermaid
flowchart LR
    UI[UI / 输入组件] -->|ui 事件| AR[AudioPresentationRouter]
    QS[任务/场景系统] -->|system 事件| AR
    PR[PresentationResolver] -->|表现参数与无障碍替代| AR
    ED[EventDispatcher] -->|stable_story 只读事件| AR
    VM[NarrativeViewModel] -->|页面/可见参数| AR
    AR --> VC[Catalog Validator]
    VC --> AM[Audio Middleware Adapter]
    AM --> B[总线 / Cue / Stem / SFX]
    AR --> AA[Accessibility Announcer]
```

| 模块 | 输入 | 输出 | 明确禁止 |
|---|---|---|---|
| `AudioPresentationRouter` | 目录中的 Event ID、白名单 payload、已解析参数。 | 中间件播放／音乐状态／辅助公告请求。 | 写 campaign state、定义章节结果。 |
| `CatalogValidator` | Event ID、事件类型、payload、参数范围。 | 通过／拒绝／开发日志。 | 自动修补未知 Event ID 或未知枚举。 |
| `AudioMiddlewareAdapter` | 已验证播放请求。 | Wwise Event、FMOD Event 或自研音频图调用。 | 读取存档、解析条件表达式。 |
| `MusicStateController` | `WAITING` 等音乐状态与参数。 | base/layer 的淡入淡出、参数曲线。 | 从 UI 文案、点击数判断剧情。 |
| `AccessibilityAnnouncer` | 本地化键、优先级、播放器设置。 | 读屏／文本等价物／方向提示。 | 被装饰性音效静音或遮盖。 |

## 二、导入与校验流程

构建阶段将 YAML 导入为引擎无关的 `AudioEventDefinition[]`、`MusicStateDefinition[]` 与 `AudioParameterDefinition[]`。Unity 可以映射为 ScriptableObject，Unreal 可以映射为 DataTable + Gameplay Tag，其他引擎可导入 JSON；运行时不应逐帧读取 YAML。[2]

```text
读取 YAML → Schema 校验 → 校验 Event ID 唯一性 → 校验 Cue 存在于中间件工程
→ 校验总线与参数 → 生成运行时 Catalog → 构建期导出缺失报告。
```

| 构建期检查 | 阻断条件 | 处理方式 |
|---|---|---|
| Event ID 唯一性 | 任何重复 `id`。 | P0：构建失败。 |
| Cue 存在性 | `playback.cue` 非空但中间件未找到对应事件。 | P0：构建失败。 |
| 总线有效性 | `playback.bus` 不在 YAML `buses` 中。 | P0：构建失败。 |
| 参数范围 | 页面发送值不满足定义的类型／范围。 | P0 开发断言；发布版回退默认值并上报。 |
| 白名单 payload | 请求携带目录外字段。 | P0：拒绝请求并记录调用方。 |
| 稳定事件幂等 | `stable_story` 缺失故事事件幂等键。 | P0：不播放，记录错误。 |
| 无障碍键 | `accessibility_key` 缺失本地化条目。 | P1：构建警告，阻止无障碍认证包。 |
| 低感官替代 | 异常或临界 Cue 没有 `comfort_mode` 行为。 | P1：提交前阻断。 |

## 三、运行时模型

### 3.1 核心数据结构

```ts
// 引擎无关伪代码。字段名与 YAML 对齐。
type AudioRequest = {
  eventId: string;
  eventType: "ui" | "system" | "stable_story";
  page: string;
  payload: Record<string, unknown>;
  parameters: Record<string, unknown>;
  storyIdempotencyKey?: string;
};

type ResolvedAudioRequest = {
  definition: AudioEventDefinition;
  cue?: string;
  bus: string;
  variantIndex?: number;
  ducking?: { targetBuses: string[]; amountDb: number; releaseMs: number };
  musicCommand?: MusicCommand;
  accessibilityKey: string;
};

type AudioPresentationSnapshot = {
  musicState: "WAITING" | "OBSERVING" | "ORDERING" | "DISLOCATING" | "BEARING" | "ECHOING";
  focusIntensity: number;
  stability: number;
  anomalyIntensity: number;
  draftState: string;
  comfortMode: string;
  locationProfile: string;
  debtProfile: string[];
};
```

### 3.2 路由器调用规则

```ts
class AudioPresentationRouter {
  postUi(eventId: string, payload: Record<string, unknown>): void {
    this.route({ eventId, eventType: "ui", page: this.page(), payload,
      parameters: this.presentationSnapshot() });
  }

  postSystem(eventId: string, payload: Record<string, unknown>): void {
    this.route({ eventId, eventType: "system", page: this.page(), payload,
      parameters: this.presentationSnapshot() });
  }

  onStableStoryEvent(event: StoryEvent): void {
    const eventId = this.catalog.findAudioSubscriber(event.eventId);
    if (!eventId) return;
    this.route({ eventId, eventType: "stable_story", page: this.page(),
      payload: event.payload, parameters: this.presentationSnapshot(),
      storyIdempotencyKey: event.idempotencyKey });
  }
}
```

`postUi()` 只能由用户可感知的 UI 行为调用，例如焦点、展开、建立关联、选择草案、开始确认或取消确认。`onStableStoryEvent()` 只能在 `EventDispatcher` 记录了合法稳定事件后执行；它不能由“长按开始”或“按钮被点击”代替。以 CH01 编纂为例：`CRIT.COMPILATION.COMMIT_BEGIN` 是瞬态 UI 反馈，而 `CRIT.COMPILATION.ARCHIVE_DONE` 只能订阅 `Chapter01.CompilationConfirmed` 成功分发。[1] [2]

## 四、页面生命周期与事件调用顺序

### 4.1 主菜单

| 入口／状态 | 调用方 | 事件 | 参数／payload | 预期结果 |
|---|---|---|---|---|
| 主菜单加载完成 | `MainMenuController` | `UI.MENU.ENTER` | `has_continue_save`、`location_profile`。 | 建立 `WAITING` 音乐状态。 |
| 菜单项焦点改变 | `MenuNavigation` | `UI.MENU.FOCUS` | `item_id`、`is_default_focus`。 | 播放低强度焦点声。 |
| 继续记录被确认 | `MainMenuController` | `UI.MENU.SELECT_CONTINUE` | `checkpoint_id`、`chapter_id`。 | 播放档案夹扣合并过渡到 `OBSERVING`。 |
| 子菜单打开 | `MainMenuController` | `UI.MENU.SELECT_SECONDARY` | `item_id`。 | 播放纸页展开，保留 base。 |
| 闲置玻璃罐脉冲 | `MainMenuIdleScheduler` | `UI.MENU.IDLE_PULSE` | 无。 | 随机异常 layer；遵守 20 秒冷却。 |

### 4.2 探索 HUD

| 页面行为 | 调用前置 | 事件 | 白名单 payload | 禁止调用时机 |
|---|---|---|---|---|
| 进入可调查物焦点 | `InteractionFocus` 确认可交互。 | `UI.HUD.FOCUS_ENTER` | `object_id`、`object_material`、`source_mode`。 | 仅镜头扫过但不可交互时。 |
| 观察无号玻璃罐 | 观察动画开始。 | `SFX.HUD.OBJECT.GLASS_JAR` | `object_position`、`observation_id`。 | 作为常规按钮焦点。 |
| 新证据出现在侧栏 | `EvidencePresenter` 已生成可见条目。 | `UI.HUD.EVIDENCE_ADDED` | `evidence_id`、`source_mode`。 | 仅在内部数据加载但玩家不可见时。 |
| 通讯通道开启 | VO 即将在 150 ms 内开始。 | `UI.HUD.VOICE_OPEN` | 无。 | VO 已结束后补播。 |
| 卷宗打开 | UI 工作层转场开始。 | `UI.HUD.OPEN_DOSSIER`。 | 无。 | 卷宗已在打开状态时重复调用。 |

### 4.3 证据板

| 页面行为 | 事件 | 关键规则 | 失败安全 |
|---|---|---|---|
| 卷宗展开 | `UI.DOSSIER.OPEN`。 | 先播放封皮，再进入 `ORDERING`。 | Cue 丢失则只进入状态，不阻断页面。 |
| 聚焦证据卡 | `UI.DOSSIER.CARD_FOCUS`。 | 依据 `evidence_material` 选变体，不映射可信度。 | 90 ms 合并窗口内只保留最后一个。 |
| 进入连线 | `UI.DOSSIER.LINK_BEGIN`。 | 开启 `MUSL.DOSSIER.LINK_TENSION`。 | 取消连线时关闭 layer。 |
| 建立／移除关系 | `UI.DOSSIER.LINK_CREATE`／`LINK_REMOVE`。 | 仅局部草案反馈。 | 不向 `EventDispatcher` 写剧情事件。 |
| 标记矛盾 | `UI.DOSSIER.CONFLICT_MARK`。 | 播放边界声，非错误声。 | `conflict_count` 仅改变空气层。 |
| 试听证据 | `UI.DOSSIER.AUDITION_START`。 | 先轻引子，再向 VO／原始素材让位。 | 听觉关闭时仍显示字幕与来源。 |

### 4.4 余述重建

```text
进入余述
  → UI.RECOLLECTION.ENTER（切到 DISLOCATING）
  → UI.RECOLLECTION.VIEWPOINT_CHANGE（切换 P1/P2/P3 空间层）
  → UI.RECOLLECTION.SCAN_BEGIN
  → UI.RECOLLECTION.SCAN_FOUND（事实可见后）
  → UI.RECOLLECTION.STABILITY_STEP（仅更新参数，不播额外提示音）
  → 主动退出 UI.RECOLLECTION.EXIT
  或稳定度 <= 14 → CRIT.RECOLLECTION.COLLAPSE。
```

稳定度带跨越阈值时，`Recollection.OnStabilityBandChanged` 只更新 `stability` 参数和文本等价物；不得每下降 1 点就触发 one-shot。关键台词、扫描结果、操作音和辅助公告不允许被 `MEMORY_ANOMALY` 延迟、倒放或强制滤镜化。[1]

### 4.5 编纂、确认与归档

| 时机 | 发起者 | 事件 | 是否稳定事件 | 音频逻辑 |
|---|---|---|---|---|
| 选定叙述骨架 | `CompilationController`。 | `UI.COMPILATION.FRAME_SELECT`。 | 否。 | 三卡同等的纸／铜焦点音。 |
| 更换骨架 | `CompilationController`。 | `UI.COMPILATION.FRAME_CHANGE`。 | 否。 | 旧卡回落、新卡提起。 |
| 选定删节 | `CompilationController`。 | `UI.COMPILATION.OMISSION_SELECT`。 | 否。 | 暗红蜡封轻裂，不是失败。 |
| 打开后果摘要 | `CompilationController`。 | `UI.COMPILATION.REVIEW_OPEN`。 | 否。 | 进入 `BEARING`／摘要 layer。 |
| 玩家开始长按 | `CompilationController`。 | `CRIT.COMPILATION.COMMIT_BEGIN`。 | 否。 | 收束到静默窗口；不落印。 |
| 玩家松开／取消 | `CompilationController`。 | `UI.COMPILATION.CANCEL`。 | 否。 | 恢复草案与 `BEARING`。 |
| 校验成功、章节事件已分发 | `EventDispatcher`。 | `CRIT.COMPILATION.ARCHIVE_DONE`。 | **是**。 | 印章和回响仅一次。 |
| Outcome 事务失败 | `OutcomeCommitter`。 | `CRIT.COMPILATION.COMMIT_FAILED`。 | 否。 | 中性回退，恢复 `REVIEW`。 |

## 五、参数更新与音乐状态机

`MusicStateController` 只接受 `AudioPresentationSnapshot`，不读取完整 `CampaignState`。由 `PresentationResolver` 输出的债务档案必须包含可访问性替代，且异常层参数只改变环境、层级和效果，不影响事实可达性。[2]

```ts
function updateAudioPresentation(snapshot: AudioPresentationSnapshot): void {
  music.setParameter("stability", clamp(snapshot.stability, 0, 100));
  music.setParameter("anomaly_intensity", clamp(snapshot.anomalyIntensity, 0, 3));
  music.setParameter("focus_intensity", clamp(snapshot.focusIntensity, 0, 1));
  music.setParameter("comfort_mode", snapshot.comfortMode);
  music.setParameter("location_profile", snapshot.locationProfile);

  if (snapshot.comfortMode === "LOW_SENSORY") {
    audio.setBusFilter("MEMORY_ANOMALY", "reduced");
    audio.setBusFilter("SFX_WORLD", "low_sensory");
  }
}
```

| 参数变化 | 更新频率 | 可影响内容 | 不可影响内容 |
|---|---|---|---|
| `focus_intensity` | 焦点进入／退出，或 10 Hz 平滑采样。 | 焦点 SFX 强度、探索微张力层。 | 剧情条件、证据有效性。 |
| `stability` | 跨越 70／40／15 阈值时事件化；数值层可平滑。 | 余述异常层、空间感、文字状态词。 | 台词可听性、核心事实。 |
| `anomaly_intensity` | 表现档案或空间对象变化时。 | 玻璃脉冲、盐晶颗粒、环境尾音。 | 菜单操作可用性、主线路径。 |
| `draft_state` | 选择、回看、确认、归档。 | `BEARING` 层与临界交互音。 | ChapterOutcome 的写入真源。 |
| `comfort_mode` | 设置变化时立即。 | 动态范围、低频、脉冲、反向声。 | 事件 ID、叙事事实、字幕。 |

## 六、音频中间件映射建议

本项目保持引擎无关，但在中间件中应有同构层级。下面的表可直接作为 Wwise Event／FMOD Event／自研音频图节点命名的对照。

| Catalog 字段 | Wwise 对照 | FMOD 对照 | 自研对照 |
|---|---|---|---|
| `playback.cue` | Event 名称。 | Event Path。 | `AudioNodeId`。 |
| `playback.bus` | Bus / Auxiliary Bus。 | Bus。 | Mixer Group。 |
| `music_command.set_state` | State Group `MusicState`。 | Parameter `music_state`。 | `MusicStateController.SetState`。 |
| `music_command.set_layer` | Switch / RTPC Layer。 | Parameter / Snapshot。 | Stem Layer Toggle。 |
| `parameters.stability` | RTPC `Stability`。 | Global Parameter `stability`。 | Float Parameter。 |
| `ducking` | Sidechain / Bus Ducking。 | Snapshot / VCA automation。 | Mixer sidechain rule。 |
| `accessibility_key` | Localized subtitle / TTS event。 | Localization callback / TTS hook。 | `AccessibilityAnnouncer`。 |

## 七、错误、读档与幂等处理

| 情况 | 路由器行为 | 玩家表现 | 开发日志 |
|---|---|---|---|
| 未知 Event ID | 拒绝播放。 | UI 与文字继续，不用默认电子提示音。 | `AUDIO_UNKNOWN_EVENT`。 |
| Cue 缺失 | 保留音乐状态变化和无障碍公告。 | 不阻断页面。 | `AUDIO_MISSING_CUE` P0。 |
| payload 越权 | 丢弃越权字段并拒绝请求。 | 无剧情影响。 | `AUDIO_INVALID_PAYLOAD` P0。 |
| 稳定事件重复 | 用 `storyIdempotencyKey` 去重。 | 不重复落印／结算。 | `AUDIO_DUPLICATE_STORY_EVENT`。 |
| 读档到已归档页 | 从表现快照重建音乐状态；不重播 archive one-shot。 | 回到环境与已归档状态。 | `AUDIO_LOAD_REBUILD`。 |
| 中断长按确认 | 立刻结束 `COMMIT_BEGIN` 侧链并播放取消。 | 草案仍在。 | `AUDIO_COMMIT_CANCELLED`。 |
| 低感官模式切换 | 立即应用总线滤镜并更新文本替代。 | 信息保持完整。 | `AUDIO_ACCESSIBILITY_MODE_CHANGED`。 |

## 八、测试与验收接口

```ts
// 测试伪代码：只断言播放请求、状态和文本替代，绝不以声音播放成功作为剧情完成条件.
expectAudioEvent("UI.DOSSIER.CONFLICT_MARK")
  .withPayload({ evidence_ids: ["E01", "E05"] })
  .onAction("EvidenceBoard.OnConflictMarked")
  .toUseBus("UI_CRITICAL")
  .toAnnounce("FT.A11Y.AUDIO.CONFLICT_MARKED");

expectStoryEvent("Chapter01.CompilationConfirmed")
  .toTriggerAudioOnce("CRIT.COMPILATION.ARCHIVE_DONE")
  .withIdempotency();
```

| 自动化用例 | 给定 | 操作 | 断言 |
|---|---|---|---|
| 焦点合并 | 90 ms 内经过三张卡。 | 快速移动焦点。 | 一条完整焦点声 + 末端简化焦点，不堆叠。 |
| 证据非评判 | 建立关系并标记矛盾。 | 创建／标记。 | 调用 `LINK_CREATE`／`CONFLICT_MARK`，无 `success`／`failure` Cue。 |
| 余述阈值 | 稳定度 41→39→14。 | 扫描。 | 只在阈值更新参数；14 时一次 collapse，字幕保留。 |
| 编纂取消 | 开始确认后松开。 | 取消。 | `COMMIT_BEGIN` 后 `CANCEL`，无稳定故事事件。 |
| 归档幂等 | 同一 story event 重放两次。 | 恢复存档／重复回调。 | `ARCHIVE_DONE` 只播放一次。 |
| 无障碍静音 | `MEMORY_ANOMALY=0`。 | 进入余述。 | 全部事实仍有文本与操作路径。 |
| 设置切换 | 沉浸→低感官。 | 更改音频模式。 | 脉冲／低频减少，状态和叙事不变。 |

## 九、交接清单

| 角色 | 交付前必须确认 |
|---|---|
| 音频设计 | Cue、变体、循环点、尾音、Bus、冷却和低感官版本已挂入中间件。 |
| 作曲 | 所有动态 Cue 均有 base/layer/tail；不存在强迫选择的 build。 |
| 客户端 | 目录导入、payload 白名单、稳定事件幂等、读档重建与异常回退已实现。 |
| UI／任务 | 每个 UI 行为在表中拥有唯一事件调用点；不会因镜头或点击次数误触发。 |
| 叙事系统 | 音频只订阅 `PresentationResolver` 与稳定事件，不写章节／campaign 状态。 |
| 无障碍 | 所有异常、方向、撤回、归档都有本地化文本等价物和音量控制。 |
| QA | 已执行 YAML schema、Cue 存在性、页面流程、读档、重复事件和低感官模式回归。 |

## References

[1]: audio/FT_UI_Audio_Event_Catalog_R1.yaml "可导入的 UI 音频事件、参数与音乐状态目录"
[2]: ../00_治理与正典/integration/Frontend_Engine_State_Contract_Integration_Guide_R1.md "状态、事件、表现解析与原子提交边界"
[3]: 遗忘税_动态配乐与交互音效Cue_Sheet_R1.md "动态配乐与交互音效制作单"
[4]: 遗忘税_UI音效与视听氛围规范_R1.md "声音语言、混音与无障碍规范"
