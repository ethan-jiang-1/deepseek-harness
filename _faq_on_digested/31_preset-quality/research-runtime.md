# FAQ 31 Agent preset：运行时一手资料研究

本页保存专题的运行时出处与测试记录，范围只含 DSH 声明、装配、生命周期、可见性及可维护性证据。2026-11-20 对本地源码做静态核对，并执行下述定向测试；核验版本统一见[集中登记](../00-baseline.md)。GitHub `master` 链接会随源码移动，结论来自本次实际读取与明确列出的执行，不表示每条所链接测试都已运行。

## 1. 精确定义与配置入口

Agent preset 是“带身份和展示字段的子 Cordis 插件组合声明”，不是一个模型名称，也不是仅有一段 persona 文本。`PresetDefinition` 字段为 `id`、可选 `name` / `description` / `order`，以及 `plugins` 子条目列表；子条目可以带 `disabled` 表达式。声明插件 `@deepseek-ai/dsh-agent-preset` 注入 `agentPresets`，在 Service init 中调用 `registry.register`；`EntryGroup.key` 保留子插件表达式直到其自身激活。来源：[`definition.ts`（`PresetDefinition`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/definition.ts)、[声明插件（`agent-preset`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts)。

声明的顶层 schema 要求 `id` 为字符串、`plugins` 为数组；单个子插件的配置 schema 由 Cordis / 各插件所有者验证，声明插件仅用 `z.any()` 接受数组项，随后 registry 验证条目结构。Registry 的配置是 required deployment `default` 和 volatile `selectedDefault`；新建时未指定 preset，用户选择优先于部署默认。来源：[声明 `Config` schema](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts)、[`AgentPresetRegistry` 默认解析](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[配置类型（`preset.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/preset.ts)。

当前创作路径是 bundle patch 插入或覆盖一个声明行；覆盖按 Loader row id（例如 `preset-standard`），需要重述完整 config / 子列表，不能期待自动继承未来 builtin 列表变化。Registry 的 `read` 只把声明子列表渲染为 YAML（保留 `!!js`），没有接受 YAML 回写的对称接口；registry 不扫描 preset 目录，不接受 preset 路径。来源：[README（Minimal configuration）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#minimal-configuration)、[`readDocument`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[skill 覆盖说明](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md#change-a-shipped-preset)、[README 限制](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#known-limitations-and-deferred-work)。

需保留一个“文档指导 vs 实际约束”区别：skill 写 id 为 lowercase letters / digits / hyphens；读到的运行时代码只要求字符串且 `trim()` 后非空，拒绝重复 id，没有正则约束，也没有把 id trim 后再存储。FAQ 可建议采用该命名约定，不能写成当前 validator 已保证的格式。来源：[skill（Where declarations live）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md#where-declarations-live)、[声明 schema](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts)、[`register`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)。

## 2. 定义存在、激活可用与 Agent 发布：不同验证时点

| 时点 | 实际检查 / 行为 | 主要源码 |
|---|---|---|
| 声明插件加载 | 顶层 Config 类型；registry 检查非空 / 重复 id | [声明插件（`agent-preset`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts)、[`register`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts) |
| register 的 eager activate | 注册定义后立即建立 registry-owned scope，验证顶层插件列表 / 每行 map 和非空 name / 递归 group，加载实际插件树 | [`activate`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[`entryListProblem`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/definition.ts) |
| mountPreset | 等待子树；enabled 行导入失败、启动失败、激活异常会拒绝 mount；发布到 root realm 的服务泄漏也拒绝；禁用行跳过 | [`auditRows` / `mountPreset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts) |
| roster / resolve / 新 binding 读取 | mounted tree 重新 audit；若有等待服务的行，等待 Host loader settle 后再 audit | [`diagnostic`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts) |
| retain / mount | missing id 抛 `agent-preset/not-found`；broken / 无 generation 抛 `agent-preset/invalid`；不是静默回退默认 | [`retain`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts) |
| 委派工具插件加载 | `SubagentPresetSelection` 校验部署选项（`allowedAgentPresets` 去重且包含 `agentPreset`）、`agentPresets` 服务存在及 `assertProvider` 能力支持，安装含 `agent_preset` enum 的工具 schema | [`tool-subagent`（`apply` / `mount`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/index.ts)、[`SubagentPresetSelection`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/preset-selection.ts) |
| model 请求独立 child preset | `presets.resolve()` 校验 `agent_preset` 属于 allowlist；实际 spawn/mount 时解析目标 preset，缺失或损坏以工具错误（`agent-preset/not-found` / `agent-preset/invalid`）返回且不留下残留子会话 | [`SubagentPresetSelection.resolve`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/preset-selection.ts)、[`tool-subagent` `execute`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/index.ts) |

三个容易混淆的状态：

- 自包含结构 / 导入 / 激活 / 服务泄漏失败：record.broken 保存错误，失败 scope 清理；声明仍在 roster，健康 preset 与 Host 可继续运行。[`activate` / `list`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[对应测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)。
- 服务暂未到位：tree 保留，Cordis 可在 Host provider 完成后自动激活行；diagnostic 不是一次性的“启动时失败”缓存。若 Host settle 后仍缺服务，拒绝新 binding。[`mountPreset` 注释及实现](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts)、[缺服务 / 慢 provider 测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)。
- 委派工具部署期校验与调用期解析分离：`tool-subagent` 加载时仅校验部署配置形态（`SubagentPresetSelection` 构造函数）和提供者能力（`assertProvider`），不提前解析或挂载目标 preset；缺失或损坏的目标 preset 只在实际发起委派调用时才经工具结果报告 `agent-preset/not-found` / `agent-preset/invalid`，并保证不留下残留子 Agent 或子会话。[`SubagentPresetSelection`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/preset-selection.ts)、[委派目标缺失与损坏测试（`preset-selection.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/tests/preset-selection.spec.ts)。

延迟到调用期解析还有实际目的：自己选择自己、两个 preset 按任意注册顺序相互选择都可正常加载并创建 Agent；真正委派到缺失或损坏 preset 时才返回错误工具结果，且不污染已有 Agent/Session 列表。不能把“声明注册成功”或“委派工具加载成功”宣传为“目标 preset 已经验证可挂载”。来源：[self / mutual / missing / broken 测试（`preset-selection.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/tests/preset-selection.spec.ts)。

额外条件：profile 版本兼容策略可以在审计之前将不兼容插件行变为 disabled；audit 将其视为有意不启用，整个 preset 未必 broken。因此“没有 broken”也不保证声明列表每个名字都实际提供工具。来源：[`mountPreset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts)、[兼容策略测试（`mount.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/mount.spec.ts)。

## 3. Revision 保留与现有 / 新会话的效果

一个声明 revision eagerly 激活一次，被选择它的 Agents 共享。更新 / 移除声明时，原 generation 标记 retired；旧 Agents、children 和临时 cold-read lease 仍引用该 generation；只有 retired 且 users=0 才 dispose scope / tree。新 Agent 选择 registry 当前声明；移除声明不撤销已绑定的 live Agent。来源：[`register` / `collect` / `bind` / `join` / `mount`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[retention 与 cold-read lease 测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)。

这是一段进程内 live revision 的保留规则，不是持久化版本锁定。日志保留 preset ID 和选择事件；重启 / cold reconstruction 用该 ID 的当前定义；旧实现不会跨进程留存。来源：[README（Understand the implementation）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#understand-the-implementation)、[已声明限制](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#known-limitations-and-deferred-work)、[API `resumeObserved`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/session-controller/src/agent.ts)。

普通 Web Session 新建时，`composeAgent` 先 resolve identity，`setup` 在发布前 mount；creation header 记录 preset id。cold resume 读 projection 的当前 preset，不单看 immutable creation header，再 compose 当前声明。来源：[`composeAgent` / `createAgent` / `presetForObservation`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/session-controller/src/agent.ts)、[`agentPresetProjectionDefinition`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/session.ts)。

未锁定的 Session 可以 `select`：判定是当前无进行中的 turn（`openTurnStartSeq === null`）且 `agentPresetSelectable` 投影状态未进入 `'started'`，不是“当前 idle”。在已记录 preset 下开始第一轮后，即使轮次结束，也拒绝修改，错误为 `agent-preset/locked`（日志中从未记录 preset 的会话仍可选择，直到记录后开始新轮）。成功 recompose 后追加 `agent-preset/selected`；该事件改变 projection。若已记录同 id 且恰好运行当前 generation，重复 select 不追加 / 不通知；同 id 定义被替换后，空白 Agent 再 select 可转到新 revision 并记录第二次选择。来源：[`select`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[`agentPresetSelectableProjectionDefinition`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/session.ts)、[重复选择测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)。

API `session.create` 的“复用空白草稿”不同于“恢复原会话继续聊天”：create 请求没有 preset 时使用当前默认，可以给复用的空白草稿重新选默认；若已有 turn，另建新 identity。不能泛化为所有 resume 都回退默认。已有 live 空白 Session 若目标 preset id 与 projection 相同，API `reuseLive` 直接返回，没有调用 `registry.select` 的 generation-refresh 检查；因此“对同 id 再次 create 一定加载新 revision”也不成立。来源：[`reuseLive` / `reuseSetup` / `isBlank`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/session-controller/src/agent.ts)、[stale blank draft 测试（`session-presets.host.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/api/session-controller/tests/session-presets.host.spec.ts)。

## 4. Child composition：省略与显式同 ID 不能互换

新 child 不指定独立 preset 时，`composeFrom` 同步 join parent 当时保留的 exact generation；不按 id 回 registry 取新定义。明确选 preset 则 mount 当前定义，即使 id 与 parent 相同，也可能拿到不同 revision。child creation metadata 记录实际 composition id（读取 parent live binding，而非 parent header）。来源：[`composeFrom`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)、[`childSessionMeta` / `applyChildComposition`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/src/child-agent.ts)、[同 ID 显式选择对照测试（`activation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/activation-presets.spec.ts)。

独立选择需要 provider 支持 independent preset 且不继承 parent context；fork 即使显式给与 parent 相同 id 也拒绝，测试断言未发布 session / agent / subagent，未触发模型请求。来源：[`assertProvider`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/preset-selection.ts)、[fork 验证测试（`continuation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/continuation-presets.spec.ts)。

Cold child resume 由 `restoreTarget` 直接读取该子会话的 `agentPreset` 投影（若有 `agent-preset/selected` 但缺投影则抛 `NOT_RESUMABLE`，否则回退到 `source.header.agentPreset` 并恢复）。来源：[`materialize` / `restoreTarget` / `requirePersistence`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/src/manager.ts)。

这覆盖了三个值得保留的边界：显式与 parent 同 id 的 spawn 仍可独立恢复；历史 children（无独立标记）用当前 parent composition，并重放历史 persona / toolFilter；独立目标 missing 或 broken 时 cold resume 抛 `NOT_RESUMABLE`，cause 分别为 not-found / invalid，不回退 parent。来源：[continuation / fork / failure 测试（`continuation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/continuation-presets.spec.ts)。

## 5. Tool / prompt 可见性和 Host 放置

Preset 本身不直接向模型贡献一段“preset 信息”；实际可见工具、prompt sections、skills 由子插件贡献。Host 共享 Agent loop / 注册中心；preset 提供 scope 内贡献。测试用同一个 Host 建立 standard 和 minimal Agents，工具和 prompt sections 分别可见，全局 `ctx.tools.getAll()` 不包含它们。来源：[Model Experience](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#model-experience)、[scope 可见性测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)。

Scope 控制注册及事件可见性；`isolate` 控制 service instances。Preset 自己提供 service 必须让 provider 与 consumers 在同一隔离 group；root service leak 会拒绝 mount。普通 agent.ctx service lookup 不因此自动指向 entry-local isolated 服务；`agentPresets.serviceFor` 是显式读取保留 composition 的方法，不能据此宣称所有 service lookup 自动隔离。Host consumers 要用的服务放 Host。来源：[skill（Choose plugin placement）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md#choose-plugin-placement)、[README（Understand the implementation）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#understand-the-implementation)、[`serviceFor`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts)。

Persona 是其中一个 scoped 插件：prefix / suffix shadow deployment persona；`complete: true` 使 prefix 成为完整 system prompt，抑制其他 sections；`includeRuntimeContext: false` 抑制该 scope 的可选 runtime-context，`required: true` 的操作上下文仍保留；`complete` 也不删除工具 schema 或独立 pre-step 注入的上下文。精确过滤规则见 [`system-prompt` 组装实现](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/system-prompt/src/index.ts)，minimal 仍发送工作目录的断言见 [Web snapshot（`minimal-preset.snapshot.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/minimal-preset.snapshot.ts)。这会影响工具使用指导能否进入 prompt，不能只检查工具插件是否安装。来源：[`persona` 配置与 `apply`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/persona/src/index.ts)。实际 shipped minimal 就配置了 `complete=true`、`includeRuntimeContext=false`，且有按平台 `disabled` 的 shell 行；名称 minimal 本身不能推导具体行为。来源：[`minimal.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/minimal.patch.yml)。另 shipped `chat` 在 `complete: true`、`includeRuntimeContext: false` 之外再挂载 `optional-working-directory-context`（`required: false`）与 `tool-registry-native`（`allow: [web_search, web_fetch]`），从而从模型上下文省去当前工作目录行并把暴露工具收口到两项网络工具，来源：[`chat.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/chat.patch.yml)、[`chat-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/chat-preset.snapshot.ts)。

独立 child 最终 request 只带 selected preset 的工具，parent 工具保持原 composition；runtime result tool 还可叠加，因此 preset 列表也不等于最终工具全集。来源：[selected tools 测试（`continuation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/continuation-presets.spec.ts)、[structured result tool 测试（`activation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/activation-presets.spec.ts)。

## 6. 长期质量：可据源码提出的维护准则

以下是由上述机制得出的编辑 / 维护建议，不是声称运行时已经实现的评分器或质量认证：

1. 把 preset 视为有版本演进的配置产物：记录 bundle 来源和完整 override 列表；builtin 更新时主动比较，不能期待列表自动 merge。[override 规则](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md#change-a-shipped-preset)、[限制](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#known-limitations-and-deferred-work)。
2. 检查声明、实际 activation 状态、具体 Agent 的模型请求三层证据；委派工具加载时不提前解析目标 preset，且 disabled 行也不会触发 audit failure。[缺失/损坏委派目标测试（`preset-selection.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/tests/preset-selection.spec.ts)、[disabled admission 测试（`mount.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/mount.spec.ts)。
3. 验证更新后的行为时创建新 Session；再单独检查旧 live Session / child retention 与 cold recovery。不要用旧会话看不到改动来判断更新失败，也不要承诺跨 restart 保留旧实现。[revision 测试（`registry.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/tests/registry.spec.ts)、[README limitation](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#known-limitations-and-deferred-work)。
4. 保留最小职责划分：Host shared services，preset scoped contributions；自带 service 的 group 同时包含全部 consumers。一个能 mount 的 preset 仍需任务效果验证；activation audit 没有评价回答质量、任务完成率或 prompt 内容适用性。[`auditRows` 实际检查](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts)、[placement guidance](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md#choose-plugin-placement)。
5. 测试应包含真实 request 的工具 / prompt 与持久化 selection，而不能只看 YAML 可解析或 roster 行存在；已有 child tests 提供了对应断言范例。[request 断言（`continuation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/continuation-presets.spec.ts)、[logged prompt 断言（`activation-presets.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/tests/activation-presets.spec.ts)。

Preset 不是安全 sandbox；YAML / 插件可以执行 Host code。Scope 可见性与系统权限策略不能混成同一承诺。来源：[README 限制](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md#known-limitations-and-deferred-work)。

## 7. 已执行测试与核验范围

本次真实执行（工作目录 `/Users/bowhead/deepseek-harness`）：

```sh
pnpm exec vitest run packages/preset/agent-preset-registry/tests/registry.spec.ts packages/preset/agent-preset-registry/tests/mount.spec.ts packages/preset/agent-preset-registry/tests/session.spec.ts packages/subagent/subagent/tests/activation-presets.spec.ts packages/subagent/subagent/tests/continuation-presets.spec.ts packages/subagent/tool-subagent/tests/preset-selection.spec.ts packages/api/session-controller/tests/session-presets.host.spec.ts
```

结果：exit code 0；7 个文件、116 个测试通过；Vitest 4.1.11，耗时 3.03s。分项：registry 36、mount 5、projection 2、activation-presets 6、continuation-presets 12、preset-selection 21、session-presets.host 34。stderr 有 vite-tsconfig-paths 提示，以及兼容策略测试有意输出的 incompatible plugin disabled 诊断；均未造成失败。这里只声称该 focused run 通过，没有运行 full suite、coverage、真实 API e2e、GUI、build 或 lint。

以下补充测试本轮未执行，不能纳入本轮通过计数：

```sh
pnpm exec vitest run packages/preset/persona/tests/persona.spec.ts packages/preset/agent-preset-registry/tests/composition-inventory.spec.ts
```

若增加长周期 preset 质量回归，建议新增 / 选择真实 Loader composition 场景，检查完整 model-visible request 与 durable events；当前 focused suite 有大量关键行为断言，但不能替代实际 profile 的最终装配验证。未在本次运行任何额外 snapshot 命令；不要把“读过测试源文件”写成“执行过所有相关测试”。

产品源码与集中基线的对照：执行 `git diff --stat 62adbb04417f3214eb4428c4ac28490d7ea0fdcf -- packages/preset packages/subagent packages/api/session-controller packages/skill docs/testing.md`，输出为空；这些已核对范围没有产品差异。本轮文档检查：FAQ 自检通过；`pnpm run test:docs` 21 项通过，`pnpm run doc-sync` 43 项通过，`pnpm run lint` 0 errors（1 项现有 unused oxlint-disable warning），`git diff --check` 通过。来源路径与行号边界独立核对通过；这不验证每个外部 URL 的联网可达性，也不把静态阅读当作场景实跑。

## 8. FAQ 最应防止的误解

- “Preset 就是 system prompt”：实际是插件组合，persona 只是其中一行。
- “定义存在 / read 成功 / bundle 已安装就代表可用”：activation、引用消费与 mount 各有独立验证时点。
- “所有错误都在声明加载时一次性确定”：Host 服务晚到会 re-audit，委派目标 preset 的缺失或损坏在调用发起装配时检查并返回工具错误。
- “改 preset 会更新所有旧聊天”：live generation 继续保留；新 Session 才直接拿新声明。
- “保留 revision 等于永久版本锁定”：旧实现只进程内保留，cold recovery 使用当前 ID 定义。
- “重启按 creation header 原样恢复”：应读 selection projection；child 还须区分 own descriptor 前的独立选择。
- “省略 child preset 与显式传 parent 相同 id 一样”：前者保留 parent exact revision，后者 mount 当前定义。
- “列表不 broken 表示所有插件都启用”：disabled / compatibility-denied 行不参与 failure audit。
- “Scope/isolate 就是安全隔离”：一个控制贡献可见性，一个控制 service instances；插件仍可执行 Host code。
- “覆写后自动得到 builtin 后续新增能力”：完整子列表 override 不自动合并。
- “运行时验证通过就是 Agent 长期质量认证”：当前审计检查可装配性，不评分任务质量。

上述误解的逐项依据位于前面相应段落，避免 FAQ 将维护建议写成新 API 或产品承诺。

## 9. 补充核验与执行记录

本节记录 2026-11-20 本次补充，不覆盖第 7 节先前执行记录。原生定义、组合和质量机制以本地工作树为依据；已执行 `git fetch origin` 并比较相关路径。`origin/master` 与本工作树存在差异，包括 preset 空白会话重复选择优化和 snapshot 实现更新；没有将远端内容覆盖当前工作树，也不把移动的 master 链接当成本次版本锁。核验版本仍由[集中登记](../00-baseline.md)拥有。

### 新增的一手证据

| 主题 | 精确原生出处 | 本次确认的范围 |
|---|---|---|
| shipped Web 组合 | [`bootWeb` 与能力断言（`web-agent-presets.e2e.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts) | 实际 base/Web 配置经 Loader 加载；精确工具集、minimal prompt 与服务查找 |
| skill 分层与加载 | [Web skill 分层测试（`web-agent-presets.e2e.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts) | global 与 preset/cwd 层合并；provider 可见与具备模型 loader 是不同条件 |
| skill 目录与正文 | [`tool-skill`（`index.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/skill/tool-skill/src/index.ts)、[正文更新测试（`tool-skill.spec.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/skill/tool-skill/tests/tool-skill.spec.ts) | 目录按摘要变化发布 durable context；只改正文不重发目录，下次读取新正文；用户显式调用有独立输入路径 |
| complete 与必需上下文 | [`system-prompt`（`index.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/system-prompt/src/index.ts)、[minimal 请求断言（`minimal-preset.snapshot.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/minimal-preset.snapshot.ts) | 完整 system section 不删除 tools；runtime suppression 保留 required contexts |
| 回放来源 | [`llm-replay` 提取与运行实现](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/test-support/llm-replay/src/index.ts) | 固定 Assistant 流，不由 adapter 逐次校验完整 prompt；输入由快照断言比较 |
| 当前程序重新执行 | [headless 启动与比较（`headless.snapshot.ts`）](https://github.com/deepseek-ai/deepseek-harness/blob/master/snapshots/session/headless.snapshot.ts) | 当前 dsh profile 重跑真实工具，比较新日志、输入及完整工作区 |
| 独立结果期望 | [workspace 捕获](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/test-support/session-snapshot/src/workspace.ts)、[存储规则](https://github.com/deepseek-ai/deepseek-harness/blob/master/snapshots/AGENTS.md) | 文本/二进制内容、链接、空目录；非全部文件系统元数据；record/refresh 不写回 expected |
| 测试 patch 范围 | [普通回放 patch](https://github.com/deepseek-ai/deepseek-harness/blob/master/snapshots/session/text-turn/cordis.snapshot.yml) | 替换模型并使用 passthrough sandbox runner；不声称验证生产全部默认配置或 OS confinement |
| source / artifact | [`loader-smoke` 双模式实现](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/test-support/loader-smoke/src/index.ts)、[`nodeCompatSmokeGates` 编排](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/run-gates.ts) | 源码路径行为反馈和普通 Node/built exports 消费验证分别存在 |

`llm-replay` 的返回 handle 提供 `assertConsumed()`，但不能据此称所有 profile 都自动在 teardown 执行该检查；本次所读插件 `apply` 不保留该 handle。真实场景的完整 Session 比较仍能发现轨迹差异。本文没有把这个辅助 API 扩大为普遍承诺。

### 本轮额外执行

```sh
pnpm exec vitest run packages/preset/persona/tests/persona.spec.ts packages/skill/tool-skill/tests/tool-skill.spec.ts packages/preset/agent-preset-registry/tests/composition-inventory.spec.ts
pnpm exec vitest run --config vitest.e2e.config.ts apps/cli/tests/web-agent-presets.e2e.ts -t 'composes the full agent|composes the exact RL prompt|merges the global skill layer|shows a minimal agent'
```

第一项 exit 0，3 文件 45 项通过（persona 12、tool-skill 32、composition-inventory 1）；第二项 exit 0，4 项通过、32 项因名称过滤未运行。第二项验证真实组合，使用确定性测试输入，不是有 Key 的真实模型评测；它依赖当前已有构建，本轮未重新 build。未执行浏览器产品测试、录制/refresh、真实 API 或完整测试套件。

另执行以下原生回放：

```sh
pnpm run test:snapshot snapshots/session/headless.snapshot.ts -t 'replays (fs-write|skill-load) through dsh --profile headless$'
```

exit 0，2 项通过、164 项因过滤未运行，耗时 4.54s。前两次使用错误名称过滤，166 项均未执行；它们不计入通过证据，核对 `scenarioTest` 的实际名称后才运行上述两项。未执行 record/refresh 或真实模型推理。

补读 `.agents/skills` 的模型体验、组合编辑、按影响选检查与测试可靠性指导，以及 active Notes 中的指引归属、Host 服务归属、渐进 Office 方法、请求记录与 Session 回放决策；只吸收能够由当前代码和测试确认的理由，不把内部流程复制为外部项目义务。正文用工具指引归属、token meter 放置、逐步方法输入三个实例解释设计取舍。

补充执行：

```sh
pnpm exec vitest run packages/skill/skill-office/tests/skill-office.spec.ts packages/skill/skill-office/tests/progressive-loading.spec.ts
pnpm exec vitest run --config vitest.e2e.config.ts apps/cli/tests/web-agent-presets.e2e.ts -t 'keeps the token meter and its context-meter projections on the host plane'
```

两命令均 exit 0：Office 2 文件 14 项通过，Host token meter 1 项通过、35 项因过滤未运行。后者仍有测试启动范围内 `harness-dev-context` 等待 `webApp` 的诊断，不影响被测断言。上述 Office 场景固定加载选择，不能当成真模型自主方法选择证据。

五张 SVG 使用 Chromium 实际渲染并检查文字范围；图源均为静态 SVG，无外部脚本或资源。结构复审将学习路径调整为对象与职责、原生 skill 开发走查、行为验收、持续迭代；较密的验证实现与生命周期独立为查阅篇。同步修正生命周期图：按 ID 解析当前定义的框限定为进程重启后的普通会话恢复，不泛化到继承父组合的 child 冷恢复。

已运行 `pnpm run test:docs`（21 项通过）、`pnpm run doc-sync`（43 项通过）、`pnpm run lint`（0 errors，1 项现有 unused oxlint-disable warning），以及 FAQ 自检与 `git diff --check`。后续结构调整仅改变本 FAQ 的 Markdown 与 SVG，最终再次执行其完整性和图文检查；未改产品或测试代码。
