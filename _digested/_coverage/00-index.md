# `_coverage` — 源码消化核验矩阵

本页记录 `_digested` 明确回答了哪些问题、结论住在哪篇机制参考、最后对哪个产品源码 commit 复核。它不按篇数估算“完成度”，也不承诺覆盖未列出的包或行为；完整包组清单由 [`packages/README.md`](../../packages/README.md) 维护。

<!-- catalog:coverage:start -->
产品源码基线：`22a53e17f6b4c38096bfa655da76c46f2f9887b3`（`dsh-v0.3.0-rc.4`）。本块由 [`render-indexes.mjs`](../render-indexes.mjs) 从 [`catalog.json`](../catalog.json) 生成；不要手改。

## 专题总览

| 专题 | 范围 | 页数 | 已核验 | 沿用 | 未登记 |
|---|---|---:|---:|---:|---:|
| [`system-overview/`](../system-overview/00-map.md) | 按下回车之后，插件怎么拼成一次能跑的对话；扩展点、单 loop 对照与门禁/基准。 | 4 | 4 | 0 | 0 |
| [`two-tree-runtime/`](../two-tree-runtime/00-map.md) | 同一套 Cordis 在 Node 与浏览器各长一棵树，中间是类型化的线；一条会话事件穿过两棵树。 | 3 | 3 | 0 | 0 |
| [`two-tree-runtime/framework/`](../two-tree-runtime/framework/00-map.md) | 两棵树共用的框架本体：五原语、waterfall、Loader/Include、vendor 本地修改。 | 6 | 6 | 0 | 0 |
| [`two-tree-runtime/client/`](../two-tree-runtime/client/00-map.md) | 分层与单向依赖、模块身份与激活、浏览器启动、状态所有权、资源与视图、插件纪律。 | 16 | 16 | 0 | 0 |
| [`two-tree-runtime/remote/`](../two-tree-runtime/remote/00-map.md) | Typert 声明、Gateway 派发、载体与认证、两条出站链路与 wire 校验。 | 9 | 9 | 0 | 0 |
| [`runtime-profiles/`](../runtime-profiles/00-map.md) | 一次启动装入什么：七个 launcher profile（web / headless / sdk / sdk-preset / sdk-minimal / acp / cua-mcp）与 desktop 应用自有 profile 的组合、差异与装载路径。 | 9 | 9 | 0 | 0 |
| [`session-and-loop/`](../session-and-loop/00-map.md) | 会话存在哪、怎么读回来：事件映射、inbox/turn 时序、换 loop 的半径、格式世代。 | 5 | 5 | 0 | 0 |
| [`agent-loop/`](../agent-loop/00-map.md) | 一次对话怎么推进与收尾：turn/step/activity/goal 边界、goal 状态机与自动续轮。 | 5 | 5 | 0 | 0 |
| [`delegation-and-orchestration/`](../delegation-and-orchestration/00-map.md) | 入门三页 + 两条座位：驾驶座看原语机制与选择，作者座看组合、合同、终态与观测；含九条陷阱与源码入口。 | 4 | 4 | 0 | 0 |
| [`delegation-and-orchestration/delegation-primitives/`](../delegation-and-orchestration/delegation-primitives/00-map.md) | 每个原语是什么、保证什么、隔离什么、谁推进、怎么结算。 | 8 | 8 | 0 | 0 |
| [`delegation-and-orchestration/primitive-selection/`](../delegation-and-orchestration/primitive-selection/00-map.md) | 官方边界句、互路由、升级阶梯、没说清的部分。 | 4 | 4 | 0 | 0 |
| [`delegation-and-orchestration/preset-composition-and-contract-placement/`](../delegation-and-orchestration/preset-composition-and-contract-placement/00-map.md) | 能力面怎么组合、怎么收窄、合同放哪、深度与通知怎么叠加。 | 7 | 7 | 0 | 0 |
| [`delegation-and-orchestration/completion-and-observation/`](../delegation-and-orchestration/completion-and-observation/00-map.md) | 五个完成时刻、谱系、状态三分、workflow 可复现性，及后续图投影与证据分层。 | 8 | 8 | 0 | 0 |
| [`delegation-and-orchestration/design-perspectives/`](../delegation-and-orchestration/design-perspectives/00-map.md) | 为什么是这个形状、外部叙事逐条对照、九条陷阱。 | 5 | 5 | 0 | 0 |
| [`capability-seams/`](../capability-seams/00-map.md) | 同一能力有多个实现时怎么换而不改调用方；从 bash 到 SSH、MCP、hooks 与新执行面。 | 14 | 14 | 0 | 0 |
| [`plugin-system/`](../plugin-system/00-map.md) | 插件系统的三个轴：有什么、怎么成树、怎么走完一生；对外暴露另见 two-tree-runtime。 | 1 | 1 | 0 | 0 |
| [`plugin-system/composition/`](../plugin-system/composition/00-map.md) | 一份 profile 怎么叠成运行中的插件树；dump、HMR、启动窗口与首屏交接。 | 6 | 6 | 0 | 0 |
| [`plugin-system/lifecycle/`](../plugin-system/lifecycle/00-map.md) | 插件从打包到卸载的七段；安装、启动、首启、配置、诊断、信任与端到端。 | 13 | 13 | 0 | 0 |
| [`plugin-system/inventory/`](../plugin-system/inventory/00-map.md) | 现成包、服务与工具的横切清单、复用出路与分类法。 | 6 | 6 | 0 | 0 |
| [`runtime-integrity/`](../runtime-integrity/00-index.md) | Config 的同步解析、缺省与复合语义，以及设置、序列化、JSON Schema 和目录各自的保证范围。 | 5 | 5 | 0 | 0 |
| [`experimental/`](../experimental/00-map.md) | 已评估但未承诺产品支持的实验能力：Python 子进程、Agent Teams、Inspector。 | 5 | 5 | 0 | 0 |
| [`tools-prompt-llm/`](../tools-prompt-llm/00-map.md) | 模型每一步看见什么：工具清单、系统提示词、历史投影与内容块。 | 9 | 9 | 0 | 0 |
| [`surfaces-entrypoints/`](../surfaces-entrypoints/00-map.md) | 人/程序从哪里进：CLI、headless、Web、ACP、SDK、桌面，以及它们复用的 runtime spine。 | 4 | 4 | 0 | 0 |
| [`test-strategy/`](../test-strategy/00-map.md) | DSH 怎么测：资产分布与成本、防漏机制、选层决策程序、CI 门禁、快照机制，以及插件项目的测试契约。 | 16 | 16 | 0 | 0 |
| [`development-flow/`](../development-flow/00-map.md) | DSH 的决策文档怎么立项、落地、忘记与回写：两轴路径编码、三生命周期义务、三个 leaf 门禁、状态转换的改写纪律、归档四分法与封印、命名与工程习惯、元环回写、六类执法者与诚实缺口。 | 11 | 11 | 0 | 0 |
| [`harness-idea/`](../harness-idea/00-map.md) | 判断层：dsh 这种 harness 形态做对了什么、边界与成本在哪、反馈如何回写。 | 10 | 10 | 0 | 0 |
| [`canon/`](../canon/00-map.md) | 宪章层：每个承重词的 repo 原文、它排除的写法、常规流程的名字与边界，以及生态做法的证据等级。 | 7 | 7 | 0 | 0 |

## 页面明细

### `system-overview/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../system-overview/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-finding-extension-points-for-new-behavior`](../system-overview/01-finding-extension-points-for-new-behavior.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-mapping-a-single-agent-loop-to-dsh`](../system-overview/02-mapping-a-single-agent-loop-to-dsh.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-quality-gates-and-performance-benchmarks`](../system-overview/03-quality-gates-and-performance-benchmarks.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `two-tree-runtime/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../two-tree-runtime/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-session-events-from-host-log-to-client-renderer`](../two-tree-runtime/01-session-events-from-host-log-to-client-renderer.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-desktop-processes-and-host-client-trees`](../two-tree-runtime/02-desktop-processes-and-host-client-trees.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `two-tree-runtime/framework/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../two-tree-runtime/framework/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-cordis-primitives-and-source-ownership`](../two-tree-runtime/framework/01-cordis-primitives-and-source-ownership.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-waterfall-delegation-and-event-dispatch`](../two-tree-runtime/framework/02-waterfall-delegation-and-event-dispatch.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-loader-include-and-javascript-expression-timing`](../two-tree-runtime/framework/03-loader-include-and-javascript-expression-timing.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-vendored-framework-modifications-and-product-dependencies`](../two-tree-runtime/framework/04-vendored-framework-modifications-and-product-dependencies.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-entry-groups-and-isolated-service-realms`](../two-tree-runtime/framework/05-entry-groups-and-isolated-service-realms.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `two-tree-runtime/client/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../two-tree-runtime/client/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`rules/01-client-exports-and-package-domain-structure`](../two-tree-runtime/client/rules/01-client-exports-and-package-domain-structure.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`rules/02-client-dependencies-build-environment-and-package-registration`](../two-tree-runtime/client/rules/02-client-dependencies-build-environment-and-package-registration.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`rules/03-theme-tokens-styling-and-localized-copy`](../two-tree-runtime/client/rules/03-theme-tokens-styling-and-localized-copy.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`rules/04-client-test-ladder-and-structural-gates`](../two-tree-runtime/client/rules/04-client-test-ladder-and-structural-gates.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`state/01-client-state-ownership-and-react-bindings`](../two-tree-runtime/client/state/01-client-state-ownership-and-react-bindings.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`state/02-resource-addresses-providers-and-holder-lifetimes`](../two-tree-runtime/client/state/02-resource-addresses-providers-and-holder-lifetimes.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`state/03-session-event-windows-and-reconnect-generations`](../two-tree-runtime/client/state/03-session-event-windows-and-reconnect-generations.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`state/04-workspace-baselines-updates-and-command-ordering`](../two-tree-runtime/client/state/04-workspace-baselines-updates-and-command-ordering.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`tree/01-client-layers-and-one-way-dependencies`](../two-tree-runtime/client/tree/01-client-layers-and-one-way-dependencies.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`tree/02-module-identity-external-imports-and-service-activation`](../two-tree-runtime/client/tree/02-module-identity-external-imports-and-service-activation.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`tree/03-browser-boot-and-first-render-handoff`](../two-tree-runtime/client/tree/03-browser-boot-and-first-render-handoff.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`tree/04-client-hot-reload-and-module-cache-revisions`](../two-tree-runtime/client/tree/04-client-hot-reload-and-module-cache-revisions.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`view/01-slot-registration-and-derived-component-props`](../two-tree-runtime/client/view/01-slot-registration-and-derived-component-props.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`view/02-conversation-node-definitions-and-incremental-rendering`](../two-tree-runtime/client/view/02-conversation-node-definitions-and-incremental-rendering.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`view/03-sidebar-tabs-resource-navigation-and-document-preview`](../two-tree-runtime/client/view/03-sidebar-tabs-resource-navigation-and-document-preview.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `two-tree-runtime/remote/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../two-tree-runtime/remote/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`connection/01-connection-carriers-rpc-identifiers-and-multiplexed-streams`](../two-tree-runtime/remote/connection/01-connection-carriers-rpc-identifiers-and-multiplexed-streams.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`connection/02-browser-authentication-and-host-admission`](../two-tree-runtime/remote/connection/02-browser-authentication-and-host-admission.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`gateway/01-host-remote-dispatch-and-access-control`](../two-tree-runtime/remote/gateway/01-host-remote-dispatch-and-access-control.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`gateway/02-client-remote-namespace-mounting-and-assembly`](../two-tree-runtime/remote/gateway/02-client-remote-namespace-mounting-and-assembly.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`streams/01-session-follow-and-host-event-forwarding`](../two-tree-runtime/remote/streams/01-session-follow-and-host-event-forwarding.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`streams/02-follow-frame-types-and-session-wire-validation`](../two-tree-runtime/remote/streams/02-follow-frame-types-and-session-wire-validation.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`typert/01-remote-declarations-decorators-and-namespaces`](../two-tree-runtime/remote/typert/01-remote-declarations-decorators-and-namespaces.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`typert/02-type-graphs-and-generated-host-client-artifacts`](../two-tree-runtime/remote/typert/02-type-graphs-and-generated-host-client-artifacts.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `runtime-profiles/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../runtime-profiles/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-web`](../runtime-profiles/01-web.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-headless`](../runtime-profiles/02-headless.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-sdk`](../runtime-profiles/03-sdk.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-sdk-minimal`](../runtime-profiles/04-sdk-minimal.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-acp`](../runtime-profiles/05-acp.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-desktop`](../runtime-profiles/06-desktop.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-sdk-preset`](../runtime-profiles/07-sdk-preset.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`08-cua-mcp`](../runtime-profiles/08-cua-mcp.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `session-and-loop/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../session-and-loop/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-session-event-map`](../session-and-loop/01-session-event-map.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-inbox-wakeup-and-turn-timing`](../session-and-loop/02-inbox-wakeup-and-turn-timing.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-agent-loop-replacement-and-compatibility`](../session-and-loop/03-agent-loop-replacement-and-compatibility.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-session-format-generations-and-migrations`](../session-and-loop/04-session-format-generations-and-migrations.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `agent-loop/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../agent-loop/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-goal-lifecycle`](../agent-loop/01-goal-lifecycle.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-goal-round-driver`](../agent-loop/02-goal-round-driver.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-activity-vs-goal-boundaries`](../agent-loop/03-activity-vs-goal-boundaries.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-agent-runtime-identity`](../agent-loop/04-agent-runtime-identity.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-one-task-five-ways`](../delegation-and-orchestration/01-one-task-five-ways.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-terms-and-planes`](../delegation-and-orchestration/02-terms-and-planes.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-newcomer-questions`](../delegation-and-orchestration/03-newcomer-questions.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/delegation-primitives/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/delegation-primitives/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-scripted-workflow-and-sandboxed-fan-out`](../delegation-and-orchestration/delegation-primitives/01-scripted-workflow-and-sandboxed-fan-out.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-bounded-delegation-with-fresh-and-forked-subagents`](../delegation-and-orchestration/delegation-primitives/02-bounded-delegation-with-fresh-and-forked-subagents.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-fresh-agent-iteration-loop-and-round-handoff`](../delegation-and-orchestration/delegation-primitives/03-fresh-agent-iteration-loop-and-round-handoff.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-cross-round-goals-and-the-round-driver`](../delegation-and-orchestration/delegation-primitives/04-cross-round-goals-and-the-round-driver.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-background-jobs-and-wall-clock-schedules`](../delegation-and-orchestration/delegation-primitives/05-background-jobs-and-wall-clock-schedules.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-persistent-teams-with-a-shared-task-board`](../delegation-and-orchestration/delegation-primitives/06-persistent-teams-with-a-shared-task-board.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-shipped-mount-state`](../delegation-and-orchestration/delegation-primitives/07-shipped-mount-state.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/primitive-selection/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/primitive-selection/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-per-primitive-usage-sentences-from-tool-descriptions`](../delegation-and-orchestration/primitive-selection/01-per-primitive-usage-sentences-from-tool-descriptions.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-cross-primitive-routing-and-the-official-upgrade-order`](../delegation-and-orchestration/primitive-selection/02-cross-primitive-routing-and-the-official-upgrade-order.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-unspecified-gaps-and-contradictions-in-usage-policy`](../delegation-and-orchestration/primitive-selection/03-unspecified-gaps-and-contradictions-in-usage-policy.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/preset-composition-and-contract-placement/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/preset-composition-and-contract-placement/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-channel-capability-differences-and-inheritance`](../delegation-and-orchestration/preset-composition-and-contract-placement/01-channel-capability-differences-and-inheritance.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-preset-composition-as-a-static-self-contained-model`](../delegation-and-orchestration/preset-composition-and-contract-placement/02-preset-composition-as-a-static-self-contained-model.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-worker-profiles-and-the-only-narrowing-lever`](../delegation-and-orchestration/preset-composition-and-contract-placement/03-worker-profiles-and-the-only-narrowing-lever.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-contract-placement-between-policy-and-engine`](../delegation-and-orchestration/preset-composition-and-contract-placement/04-contract-placement-between-policy-and-engine.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-ownership-depth-and-notification-channels`](../delegation-and-orchestration/preset-composition-and-contract-placement/05-ownership-depth-and-notification-channels.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-depth-concurrency-and-capacity-limits`](../delegation-and-orchestration/preset-composition-and-contract-placement/06-depth-concurrency-and-capacity-limits.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/completion-and-observation/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/completion-and-observation/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-acceptance-visibility-quiescence-and-disposal`](../delegation-and-orchestration/completion-and-observation/01-acceptance-visibility-quiescence-and-disposal.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-terminal-states-and-bounded-retry-authority`](../delegation-and-orchestration/completion-and-observation/02-terminal-states-and-bounded-retry-authority.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-session-lineage-and-agent-incarnation`](../delegation-and-orchestration/completion-and-observation/03-session-lineage-and-agent-incarnation.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-persistent-facts-derived-projections-and-live-authority`](../delegation-and-orchestration/completion-and-observation/04-persistent-facts-derived-projections-and-live-authority.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-delegation-graph-node-and-edge-projection`](../delegation-and-orchestration/completion-and-observation/05-delegation-graph-node-and-edge-projection.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-workflow-reproducibility-cancellation-and-missing-results`](../delegation-and-orchestration/completion-and-observation/06-workflow-reproducibility-cancellation-and-missing-results.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-evidence-layers-declaration-mount-mechanism-behaviour`](../delegation-and-orchestration/completion-and-observation/07-evidence-layers-declaration-mount-mechanism-behaviour.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `delegation-and-orchestration/design-perspectives/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../delegation-and-orchestration/design-perspectives/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-graph-computation-essence-invariant-derivation-and-execution`](../delegation-and-orchestration/design-perspectives/01-graph-computation-essence-invariant-derivation-and-execution.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-external-narratives-versus-source-truth`](../delegation-and-orchestration/design-perspectives/02-external-narratives-versus-source-truth.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-why-primitives-instead-of-a-central-scheduler`](../delegation-and-orchestration/design-perspectives/03-why-primitives-instead-of-a-central-scheduler.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-nine-traps-in-delegation-surfaces`](../delegation-and-orchestration/design-perspectives/04-nine-traps-in-delegation-surfaces.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `capability-seams/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../capability-seams/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`core/01-three-roles`](../capability-seams/core/01-three-roles.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/01-bash-execution`](../capability-seams/execution/01-bash-execution.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`subagent/01-subagent-provider`](../capability-seams/subagent/01-subagent-provider.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`core/02-new-seams-remote`](../capability-seams/core/02-new-seams-remote.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`subagent/02-subagent-catalog`](../capability-seams/subagent/02-subagent-catalog.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`integration/01-egress-proxy`](../capability-seams/integration/01-egress-proxy.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/02-native-containment`](../capability-seams/execution/02-native-containment.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`integration/02-external-ecosystem`](../capability-seams/integration/02-external-ecosystem.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/03-ssh-execution`](../capability-seams/execution/03-ssh-execution.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/04-new-execution-surface`](../capability-seams/execution/04-new-execution-surface.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/05-computer-use-app-cast-and-shared-texture`](../capability-seams/execution/05-computer-use-app-cast-and-shared-texture.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/06-document-deliverables-and-exec-host`](../capability-seams/execution/06-document-deliverables-and-exec-host.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`integration/03-credentials-account-and-connectors`](../capability-seams/integration/03-credentials-account-and-connectors.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `plugin-system/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../plugin-system/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |

### `plugin-system/composition/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../plugin-system/composition/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-boot-sequence`](../plugin-system/composition/01-boot-sequence.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-dump-and-boot-fidelity`](../plugin-system/composition/02-dump-and-boot-fidelity.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-user-patch-hmr`](../plugin-system/composition/03-user-patch-hmr.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-profile-creation-and-reserved-names`](../plugin-system/composition/04-profile-creation-and-reserved-names.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-startup-window-and-first-screen-handoff`](../plugin-system/composition/05-startup-window-and-first-screen-handoff.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `plugin-system/lifecycle/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../plugin-system/lifecycle/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-packaging`](../plugin-system/lifecycle/01-packaging.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-distribution`](../plugin-system/lifecycle/02-distribution.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-installation`](../plugin-system/lifecycle/03-installation.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-startup`](../plugin-system/lifecycle/04-startup.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-special-initialization`](../plugin-system/lifecycle/05-special-initialization.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-update-and-stop`](../plugin-system/lifecycle/06-update-and-stop.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-uninstallation-and-retention`](../plugin-system/lifecycle/07-uninstallation-and-retention.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`08-first-run-initialization`](../plugin-system/lifecycle/08-first-run-initialization.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`09-configuration-and-settings`](../plugin-system/lifecycle/09-configuration-and-settings.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`10-diagnostic-map`](../plugin-system/lifecycle/10-diagnostic-map.md) | playbook | 已核验 | 22a53e17f6 | 页面声明 |
| [`11-trust-and-execution-boundaries`](../plugin-system/lifecycle/11-trust-and-execution-boundaries.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`12-minimal-plugin-bootstrapping`](../plugin-system/lifecycle/12-minimal-plugin-bootstrapping.md) | playbook | 已核验 | 22a53e17f6 | 页面声明 |

### `plugin-system/inventory/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../plugin-system/inventory/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-capability-tour`](../plugin-system/inventory/01-capability-tour.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-plugin-catalog`](../plugin-system/inventory/02-plugin-catalog.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-reference-lists`](../plugin-system/inventory/03-reference-lists.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-reuse-paths-and-gaps`](../plugin-system/inventory/04-reuse-paths-and-gaps.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-taxonomy-and-design`](../plugin-system/inventory/05-taxonomy-and-design.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `runtime-integrity/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-index`](../runtime-integrity/00-index.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-schemastery-configuration-and-usage`](../runtime-integrity/01-schemastery-configuration-and-usage.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-coercion-and-fail-fast-mechanisms`](../runtime-integrity/02-coercion-and-fail-fast-mechanisms.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-runtime-integrity-and-quality-assurance`](../runtime-integrity/03-runtime-integrity-and-quality-assurance.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-advanced-algebraic-patterns`](../runtime-integrity/04-advanced-algebraic-patterns.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `experimental/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../experimental/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-code-runtime-python`](../experimental/01-code-runtime-python.md) | experiment | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-agent-teams`](../experimental/02-agent-teams.md) | experiment | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-inspector`](../experimental/03-inspector.md) | experiment | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-experimental-package-policy-and-isolation`](../experimental/04-experimental-package-policy-and-isolation.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `tools-prompt-llm/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../tools-prompt-llm/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-prompt-section-order-and-prefix-stability`](../tools-prompt-llm/01-prompt-section-order-and-prefix-stability.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-tool-pipeline-approval-and-timeouts`](../tools-prompt-llm/02-tool-pipeline-approval-and-timeouts.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-system-prompts-as-session-surface-nodes`](../tools-prompt-llm/03-system-prompts-as-session-surface-nodes.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-in-history-system-prompt-updates`](../tools-prompt-llm/04-in-history-system-prompt-updates.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-streaming-chunks-and-attempt-settlement`](../tools-prompt-llm/05-streaming-chunks-and-attempt-settlement.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-file-and-image-content-projection`](../tools-prompt-llm/06-file-and-image-content-projection.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-skill-input-lifecycle`](../tools-prompt-llm/07-skill-input-lifecycle.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`08-user-questions-and-blocking-timeouts`](../tools-prompt-llm/08-user-questions-and-blocking-timeouts.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `surfaces-entrypoints/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../surfaces-entrypoints/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-source-and-built-launchers-and-headless-output`](../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-acp-and-jsonrpc-protocol-guarantees`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-desktop-electron-shell-and-private-host`](../surfaces-entrypoints/03-desktop-electron-shell-and-private-host.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `test-strategy/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../test-strategy/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`philosophy/01-dsh-testing-philosophy-and-doctrine`](../test-strategy/philosophy/01-dsh-testing-philosophy-and-doctrine.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`philosophy/02-dsh-testing-tiers-and-selection`](../test-strategy/philosophy/02-dsh-testing-tiers-and-selection.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/03-dsh-testing-asset-census`](../test-strategy/execution/03-dsh-testing-asset-census.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/04-dsh-testing-anti-omission-mechanisms`](../test-strategy/execution/04-dsh-testing-anti-omission-mechanisms.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/05-dsh-testing-decision-procedure`](../test-strategy/execution/05-dsh-testing-decision-procedure.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/06-dsh-testing-rules-ownership`](../test-strategy/execution/06-dsh-testing-rules-ownership.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/07-dsh-ci-gates-and-reliability`](../test-strategy/execution/07-dsh-ci-gates-and-reliability.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/08-dsh-testing-reliability-and-flake-analysis`](../test-strategy/execution/08-dsh-testing-reliability-and-flake-analysis.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`execution/09-dsh-testing-infrastructure`](../test-strategy/execution/09-dsh-testing-infrastructure.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`mechanisms/10-dsh-snapshot-machinery`](../test-strategy/mechanisms/10-dsh-snapshot-machinery.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`mechanisms/11-dsh-snapshot-external-face`](../test-strategy/mechanisms/11-dsh-snapshot-external-face.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`mechanisms/12-dsh-probe-and-evidence-collection`](../test-strategy/mechanisms/12-dsh-probe-and-evidence-collection.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`plugin-testing/13-dsh-plugin-testing-policy`](../test-strategy/plugin-testing/13-dsh-plugin-testing-policy.md) | playbook | 已核验 | 22a53e17f6 | 页面声明 |
| [`plugin-testing/14-dsh-plugin-testing-playbook`](../test-strategy/plugin-testing/14-dsh-plugin-testing-playbook.md) | playbook | 已核验 | 22a53e17f6 | 页面声明 |
| [`plugin-testing/15-dsh-plugin-testing-contract`](../test-strategy/plugin-testing/15-dsh-plugin-testing-contract.md) | playbook | 已核验 | 22a53e17f6 | 页面声明 |

### `development-flow/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../development-flow/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-lifecycle`](../development-flow/01-lifecycle.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-gates`](../development-flow/02-gates.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-transitions`](../development-flow/03-transitions.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-forgetting`](../development-flow/04-forgetting.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-writeback-loop`](../development-flow/05-writeback-loop.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-honest-gaps`](../development-flow/06-honest-gaps.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-naming-and-house-style`](../development-flow/07-naming-and-house-style.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`08-enforcement-sites`](../development-flow/08-enforcement-sites.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`09-agent-note-decision-classification`](../development-flow/09-agent-note-decision-classification.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |
| [`10-gate-admission-and-retirement`](../development-flow/10-gate-admission-and-retirement.md) | mechanism | 已核验 | 22a53e17f6 | 页面声明 |

### `harness-idea/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../harness-idea/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`01-role-and-substrate`](../harness-idea/01-role-and-substrate.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-legibility`](../harness-idea/02-legibility.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-paved-road`](../harness-idea/03-paved-road.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-participation-paths`](../harness-idea/04-participation-paths.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`05-dynamic-legibility`](../harness-idea/05-dynamic-legibility.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`06-tech-and-language-fit`](../harness-idea/06-tech-and-language-fit.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`07-boundaries-costs-fit`](../harness-idea/07-boundaries-costs-fit.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`08-judgement-discipline`](../harness-idea/08-judgement-discipline.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`09-feedback-loop`](../harness-idea/09-feedback-loop.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |

### `canon/`

| 页面 | 角色 | 状态 | 最近核验 | 来源 |
|---|---|---|---|---|
| [`00-map`](../canon/00-map.md) | map | 已核验 | 22a53e17f6 | 页面声明 |
| [`GLOSSARY`](../canon/GLOSSARY.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`02-judgements`](../canon/02-judgements.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`03-retired`](../canon/03-retired.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`04-writing`](../canon/04-writing.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`10-process`](../canon/10-process.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
| [`11-ecosystem`](../canon/11-ecosystem.md) | analysis | 已核验 | 22a53e17f6 | 页面声明 |
<!-- catalog:coverage:end -->

## 状态说明

| 状态 | 含义 |
|------|------|
| 已核验 | 页面自己登记了当前基线，结论按该 commit 对照过源码 |
| 沿用 | 页面登记的是更早的 commit，或核验点来自专题声明 / 矩阵沿用；结论未按当前基线重核 |
| 未登记 | 没有页面级或专题级核验记录 |
| 需复核 | 上游同步触及来源，尚未重新核验 |

「最近核验」是页面自己的记录点，可以早于产品基线；`来源` 说明它来自页面声明、专题声明还是矩阵沿用。`沿用` 不等于按当前基线核过。状态由 [`catalog.json`](../catalog.json) 的 `verifiedAt` / `status` 派生，本页不手工维护。

## 怎么读

- **专题总览**回答「这个专题覆盖什么、当前有多少页已核验 / 沿用 / 未登记」。
- **页面明细**回答「这一页最后对到哪个 commit、这个记录点来自哪里」。
- 要判断一条结论是否仍可信，先看页面的 `最近核验` 与 `来源`，再按 [`../_change_log/`](../_change_log/00-index.md) 的跨度记录判断来源路径是否被触及。
- 轮次叙事、受影响文件清单与修复记录在 [`../_change_log/`](../_change_log/00-index.md)；本页只保留当前矩阵。

## 覆盖方式

反向核验（引用对不对）与正向覆盖（有没有漏）是两件事，本语料两件都做：

1. **反向**：`ref-sweep.mjs` 把全部 `path:line` 引用解析成仓库相对路径，逐条检查路径存在、行号在文件长度内，并可对带引文的 `> ——` 行做锚点漂移核对。报告是候选不是门禁；历史路径、冻结存档与注记过的退役面按 [`../_change_log/0009-independent-recheck.md`](../_change_log/0009-independent-recheck.md) 的三态口径分诊。
2. **正向**：把项目树摊开与语料求差，逐项判定「已补齐」「登记为已知未覆盖」「确认覆盖良好」三类。`verify.mjs` 现在强制页面清单与文件树双向一致，漏登记会直接失败；生成目录、扩展面与文件级回归的判定方法见 [`../_change_log/0011-0.2.0-rc.2-to-0.2.1-rc.2.md`](../_change_log/0011-0.2.0-rc.2-to-0.2.1-rc.2.md) 的「反查纪律」节。

## 已知未覆盖

这些是**真实存在且有 owner 的机制**，本语料目前不覆盖，登记在此以免被读成遗漏。每项都给了权威入口。

| 未覆盖项 | 权威入口 | 为什么不在本语料 |
|----------|----------|------------------|
| 门禁系统自身的 mode 分类与阻断语义（`scripts/run-gates.ts` 的 24 个 mode，含 `i18n` 与 `ci-unit`、`allowFailure`/`quick`） | `scripts/run-gates.ts`、`scripts/AGENTS.md`；聚合清单与调度语义已由 `test-strategy/execution/07-dsh-ci-gates-and-reliability.md` 承载，机制级概述见 `system-overview/03-quality-gates-and-performance-benchmarks.md` | 逐 mode 的完整语义仍以 `run-gates.ts` 为权威，语料不逐条展开 |
| Python 发行物（SDK / runtime 拆分、单文件可执行、wheel 的发行机制） | `python/README.md`、`python/development.md` | 测试面（pytest、单 exe 快照、installed-wheel 黑盒 CI）已由 `test-strategy/execution/09-dsh-testing-infrastructure.md` 承载；发行物拆分与打包机制仍未覆盖 |
| PR 历史的当前契约（官方 stack 对象、`gh stack merge`、lease 重写） | `AGENTS.md` 的「Choose PR history deliberately」、`dsh-merging-stacked-prs` skill | `_faq_on_digested/11` 记的是历史观察，非当前契约 |
| GitHub 标签法与加权审批 | `AGENTS.md` 的 Labels 行、`docs`/`.github/issue-management/policy.mjs`、`.github/review-ownership/` | 同上 |
| 根级政策文档 `SAFETY.md` / `BRAND_GUIDELINES.md` | 仓库根 | 非机制 |
| `docs/rescope.md` 的 vendored 包命名映射权威 | `docs/rescope.md`、`vendor/README.md` | 概念已覆盖（`two-tree-runtime/framework/00-map.md`），文件名未引 |
| `docs/ui-radius.md` 与 `docs/deepseek-llm-api-wire-extensions.md` 的逐条细则 | 两页本体；权威入口已挂 `two-tree-runtime/client/rules/03`、`tools-prompt-llm/00-map.md` | 语料只引权威入口，不逐条展开视觉 token 与线协议字段 |
| 未挂载 shipped 组合的工具族与零落点事件键：`tool-session-query` 5 工具、`tool-terminal` 6 工具、`tool-subagent-oar`、`lsp` 工具名；事件键 `session/title(-llm-request)`、`web/deepseek-search-llm-request`、`llm/retry(-started)` | `packages/experimental/tool-session-query/src/index.ts`、`packages/experimental/tool-terminal/src/index.ts`、`packages/experimental/tool-subagent-oar/src/index.ts`、`packages/lsp/tool-lsp/src/index.ts`、`packages/core/session/src/known-event-types.ts` | 整族零落点但机制近邻有承载（`capability-seams/execution/04-new-execution-surface.md`、`runtime-profiles/01-web.md`）；事件名零落点、机制旁及 |
| 配置字段级落点：`compaction-basic` 的 `thresholdRatio`、`tool-fs` 的 `applyPatch` 等逐键明细 | `docs/config-catalog.md` | 机制页有落点（`tools-prompt-llm/03`、`capability-seams/execution/04-new-execution-surface.md`），字段名不逐一收录 |
| 既有范围选择未展开的面：`ctx.shellEnv` 的 DSH_* 注册表、`ctx.sessionSkillCatalog`（Host 侧 skills namespace 适配器）、`identity/anonymous-user-id`、`compaction/command-compact` | `packages/shell/shell-env/`、`packages/api/session-controller/src/skill-catalog.ts`（`SessionSkillCatalog`）、`packages/identity/anonymous-user-id/`、`packages/compaction/command-compact/` | 机制近邻有承载（`capability-seams/execution/01-bash-execution.md` bash 链、`runtime-profiles/01-web.md` 的 ui-skill、遥测事实行、`tools-prompt-llm/03` 压缩机制） |
| `native/` 的 Windows job 名与 source-of-record 表述 | `native/README.md`、`.github/workflows/node-addon-system.yml` | 区域级已覆盖，未到 job 级 |
| `client/locale`、`client/store` 等平台包的内部机制 | 各自 package README | 属客户端基础设施，`two-tree-runtime/client/` 的 rules 覆盖其对外纪律（`client/hmr` 已由 `two-tree-runtime/client/tree/04` 展开） |
| ssh 各 provider 的逐行传输合同（master channel、TLS-PSK、心跳租约的深读） | `packages/ssh/`、`capability-seams/execution/03-ssh-execution.md`（本语料已有族级页） | 已有族级机制页；逐条 wire 细节待有需要再扩 |
| browser-use 与实验 CUA driver 的内部契约（stagehand-native / MCP 挂载细节） | `packages/browser-use/`、`packages/experimental/browser-use-runtime/`、`packages/experimental/computer-use-cua-driver-native/`、`capability-seams/execution/04-new-execution-surface.md` | 地图先行，原生 CUA 家族已由 `capability-seams/execution/05-computer-use-app-cast-and-shared-texture.md` 成页，其余实验驱动待有使用压力再扩 |
| Forge 代码评审与 Worktree 深入实现（GitHub/GitLab 评审流、分支生命周期） | `packages/experimental/forge/`、`packages/experimental/forge-github/`、`packages/experimental/forge-gitlab/`、`packages/experimental/worktree/`、`docs/subsystems/forge.md`、`docs/subsystems/worktrees.md` | 属可选实验包，`experimental/00-map.md` 与 `capability-seams/execution/04` 已列清定位与工具入口，逐 provider 细则留给权威子系统文档 |
| IM 自动化连接器家族（Lark / QQ / Telegram 适配与 8 个 `im_*` 工具） | `packages/experimental/im/`、`packages/experimental/im-connector/`、`docs/subsystems/im.md` | 属可选实验包，已登记于 `experimental/00-map.md`，协议与适配器细则归子系统文档 |
| 插件市场索引生成、推荐卡片与动作卡（`pluginMarket`、`actionCards`、`creation/plugin-recommendations`） | `packages/boot/plugin-market/`、`packages/interaction/action-cards/`、`packages/extensions/creation-recommendations/`、`packages/extensions/plugin-recommendations/`、`apps/plugin-market-generator/` | 机制面较薄，`capability-seams/execution/04` 已覆盖 `ctx.pluginMarket`，索引生成与推荐卡片细则以包 README 为权威 |
| 会话检索（`session-query` / SQLite FTS）、`session-reference` 与工具输出落盘 `spill` | `packages/session-query/`、`packages/context/session-reference/`、`packages/spill/`、`docs/subsystems/session-query.md`、`docs/subsystems/session-reference.md`、`docs/subsystems/spill.md` | 检索与落盘各自自包含，已有完整子系统文档，语料仅在关联机制页旁及 |
| 语音、朗读、推理翻译、LiveShare、Sidechat、Timeline 与 Auto-Review 实验束 | `docs/subsystems/voice-input.md`、`docs/subsystems/read-aloud.md`、`docs/subsystems/translation.md`、`docs/subsystems/liveshare.md`、`packages/experimental/` 对应包 | 全部属可选实验能力，`experimental/00-map.md` 与 `capability-seams/execution/04` 已登记家族映射与入口 |
| 持久化终端 PTY 面板与远端控制器（`terminal-panel`、`terminalController`） | `packages/terminal/`、`packages/experimental/terminal-panel/`、`packages/api/terminal-controller/`、`docs/subsystems/terminal.md` | `capability-seams/execution/01` 与 `runtime-profiles/04-sdk-minimal.md` 已覆盖 PTY 执行链，Web 面板与远端控制器留给子系统文档 |
| 设备中枢与二维码远程配对（`deviceHub`、`remoteConnection`） | `packages/host/device-hub/`、`packages/client/remote-connection/`、`packages/client/ui-device-info/` | 属多端配对功能，自挂 Remote 已登记于 `two-tree-runtime/remote/gateway/02`，配对协议细则留给包 README |
| 桌面发布器、Web 服务器路由细则、原生 `landlock-run` 与 OTel / 反馈上传细则 | `apps/desktop-publisher/`、`packages/host/webserver/`、`docs/subsystems/web-server.md`、`native/landlock-run/`、`packages/telemetry/otel/`、`packages/host/product-telemetry-otel/`、`packages/feedback/`、`docs/subsystems/otel.md`、`docs/subsystems/feedback.md` | 运行主干已在 `two-tree-runtime/`、`surfaces-entrypoints/03`、`capability-seams/execution/02`、`harness-idea/09` 覆盖，发行管道与遥测字段留给各自权威文档 |
