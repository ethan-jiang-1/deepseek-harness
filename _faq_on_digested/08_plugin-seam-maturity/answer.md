# Answer 08 · 插件生态成熟度：42.9% 的可替换率、三个常见误判与真实缺口清单

## 一句话结论

打开由源码自动生成的 [`docs/capability-seams.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md)，当前 DSH 一共有 **140 个 `ctx` 服务**（`67 core + 42 seam + 30 service + 1 bundle`）。其中真正按“服务定义 + 实现方 + 消费方”三角色拆开、设计用来替换的 **capability seam 共 42 条**：

- **18 条（42.9%）已有 2 个及以上 Provider**：集中分布在底层执行环境（shell / 文件系统 / 子进程 / 沙箱 / 终端）、模型与搜索接入、子智能体委派和基础存储。这些底座再从头重造几乎没有收益。
- **9 条只有单个 Provider 且 `C ≥ 2`，11 条 `P = 1, C ≤ 1`，另有 4 条在生成表里显示为 0 Provider**。
- **真正的外部生态缺口不在底层执行，而在外围连接与上层治理**：IM 与通知渠道（仓库已有 `ctx.im`、`ctx.imConnector` 等领域服务，但它们仍属 `service` 角色而非三角色可替换 seam）、面向模型的长期记忆、丰富的人类审批交互与多方会签，以及跨会话可恢复的持久工作流。

下面先把这笔账摊开算清楚，再讲哪些直觉容易看走眼、哪些方向值得投入。如果想直接查“怎么在仓库里找现成能力”，可以直接跳读 [`01-finding-existing-capabilities.md`](./01-finding-existing-capabilities.md)。

![DSH 插件接缝全景：三角色契约与 42 条 Seam 四档成熟度](./figures/seam-anatomy-and-maturity.svg)

---

## 一、怎么衡量一条 seam 成不成熟？

在 DSH 里，单个插件不叫 seam，**Service Definition（定义接口）+ Service Provider（提供实现）+ Consumer（调用服务）** 三个角色齐备才叫一条 capability seam。判断它成不成熟，光数插件个数不够，得同时看供需两端：

- **供给端（真能无痛换掉吗）**：看有没有第 2 个真实 Provider，并且在切换时上游消费方一行代码不用改。最典型的正例是远程 SSH 执行环境：`fs-ssh`、`subprocess-ssh`、`sandbox-ssh` 共享同一个 [`ctx.ssh`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md) 连接，上层的 `tool-fs` 和 `tool-bash` 原封不动就能把工作目录切到远端机器；`ctx.execHosts` 也把「执行宿主」抽象成了拥有 3 个 Provider（`exec-host-local`、`exec-host-ssh`、`exec-host-ssh-config`）的 seam。
- **需求端（有多少地方在用）**：看消费方覆盖了几个平面（模型工具、前后端 Remote 通信、兼容桥、内部沙箱包装等）。消费面越多，说明接口越不是某一个工具的私有定制。
- **三个需要警惕的信号**：
  1. **自消费（`P = 1, C = 1` 且在同一个包）**：比如 `ctx.compaction`，接口和唯一调用方都在 `compaction-basic` 里，还没经历过外部实现的检验。
  2. **零 Provider（`P = 0`）**：接口先立了，但要么实现机制不走 Provider 注册，要么第一个实现还没落地。
  3. **表内零直连消费方（`C = 0`）**：不代表没人用，需看数据出口——例如 `ctx.sessionTelemetry` 直接往进程外发遥测，`ctx.sessionTitle` 通过会话投影间接消费。

---

## 二、42 条 seam 全景：按成熟度分四档看

下面按生成表的 `implementations`（记为 `P`）和 `direct consumers`（记为 `C`）把 42 条 seam 分成四档，一眼就能看出官方把精力砸在了哪里。

### 1. 多实现已跑通（`P ≥ 2`，共 18 条）

| 领域 | seam（`P / C`） | 实际构成说明 |
|---|---|---|
| **执行环境底座** | `ctx.shell`（3/4）、`ctx.fs`（3/1）、`ctx.subprocess`（2/7）、`ctx.sandbox`（2/3）、`ctx.terminals`（2/1）、`ctx.execHosts`（3/0） | 本地直连、同环境进程沙箱（`sandbox-local`）、持久终端与远程 SSH（`*-ssh`）并存；消费方无需关心底层在哪跑 |
| **子智能体与执行引擎** | `ctx.subagents`（6/3） | 子智能体覆盖进程内 spawn/fork、进程外 ACP/Codex/Claude Code 与 SDK 驱动 |
| **模型与请求扩展** | `ctx.llm`（3/2）、`ctx.deepseekLlmApiExtensions`（2/1）、`ctx.connection.authentication`（2/1） | `llm-deepseek` + 多厂商路由 `llm-pi-ai` + 测试回放 `llm-replay`；官方 API 扩展支持多插件独立挂顶层字段 |
| **外部感知与技能** | `ctx.web`（3/1）、`ctx.skills`（4/1）、`ctx.browserUse`（3/3）、`ctx.computerUse`（2/2）、`ctx.forge`（2/2） | Web 含多家搜索与 HTTP 抓取；浏览器驱动含 Stagehand / Chrome DevTools MCP / Playwright MCP；桌面操控含 MCP 与原生驱动；Forge 覆盖 GitHub 与 GitLab 两个 provider |
| **存储与桌面交互** | `ctx.storage`（2/1）、`ctx.directoryPicker`（2/1）、`ctx.sessionTitle`（2/0） | 非会话存储支持 JSON 与 SQLite；目录选择器支持系统原生弹窗与网页内浏览（方便自动化测试） |

### 2. 单实现挑大梁的核心底座（`P = 1, C ≥ 2`，共 9 条）

这组虽然只有一个默认实现，但被多个模块重度依赖，接口已经非常稳定：

- **会话与目录核心**：`ctx.sessionPersistence`（1/8）、`ctx.sessionData`（1/5，会话事件数据与 State Map 存储）、`ctx.workingDirectory`（1/16，统一管理会话有效工作目录，供 fs/bash/pwsh/subagent/SDK 等消费）、`ctx.sessionQuery`（1/2，SQLite 全文检索与浏览索引）。
- **任务、附件与构筑**：`ctx.jobs`（1/5，后台任务管理）、`ctx.attachments`（1/4，二进制附件）、`ctx.credentials`（1/3，凭据管理）、`ctx.workflowEngine`（1/2，基于 worker thread 的编排引擎）、`ctx.ptcRuntime`（1/2，基于 Node 的 PTC 执行运行时）。

### 3. 单点或演进中的单实现（`P = 1, C ≤ 1`，共 11 条）

- **稳定单点能力**：`ctx.fileReferences`（1/0）、`ctx.spillStore`（1/1，超长输出落盘）、`ctx.lsp`（1/1，语言服务器宿主）、`ctx.mcpResources`（1/1，按需发现与读取 MCP 资源）、`ctx.speechToText`（1/1，语音转写）、`ctx.textToSpeech`（1/1，语音合成）、`ctx.cuaCompanionLauncher`（1/1）、`ctx.appCastOverlays`（1/1，应用预览 overlay 快照面，动画器供指针运动）。
- **尚在演进或特殊出口**：`ctx.worktrees`（1/1，目前仅 experimental 的 `worktree` 包自产自销）、`ctx.compaction`（1/1，自消费）、`ctx.sessionTelemetry`（1/0，进程外遥测出口）。

### 4. 零 Provider 特殊位（`P = 0`，共 4 条）

- `ctx.approval`（0/3）：**不是没实现，而是机制特殊**——审批应答方（Web UI 的审批卡片、ACP 桥）是通过监听 `approval/request` waterfall 响应的，不走常规 Provider 注册。
- `ctx.userQuestions`（0/1）：提问界面的真实渲染与作答落在前端客户端。
- `ctx.authorization`（0/1）：面向外部服务的授权获取流，目前刚立接口，还没有第一个正式 Provider。
- `ctx.sharedTexture`（0/1）：桌面端共享纹理的客户端服务位，由产品 preload 提供，不走常规 Provider 注册。

---

## 三、别被 42.9% 骗了：“能换”和“换了有差异”是两码事

`18 / 42 = 42.9%` 只说明这 18 条接缝在架构上验证过“插拔替换不断裂”，但如果问“换个 Provider 能不能带来产品体验上的实质差异”，水分必须挤掉：

1. **`ctx.llm` 的 3 个实现里含 1 个测试桩**：`llm-replay` 是给无密钥录制回放测试用的（见 [FAQ 29](../29_keyless-meaning-boundaries/answer.md)），真正面向生产的只有官方 `llm-deepseek` 和多模型聚合器 `llm-pi-ai`。
2. **`ctx.web` 的 3 个实现高度同质**：Search 与 HTTP Fetch 后端喂给同一个 `tool-web`，挂掉的原因也高度一致（上游 API 超时或限流）。
3. **`ctx.subagents` 的 6 个实现按运行位置只有三类**：本进程内派生（spawn/fork）、外部 CLI 代理进程（ACP / Claude Code / Codex）、SDK 宿主驱动。
4. **`ctx.skills` 的 4 个实现并不是可互换替代品**：`skill-filesystem` 是通用目录加载器，而 `skill-office`、`skill-badge`、`sandbox-windows-acl` 只是借同一个注册口塞入各自的内置技能包。`ctx.shell` 里的 `bash` 和 `pwsh` 也是跨操作系统语族，不是同生态竞品。

反过来看，这也揭示了一个很关键的判断：**多 Provider 区大多是基础设施（怎么跑命令、怎么调模型），而真正拉开产品差距的能力往往还在单 Provider 甚至零 seam 区。**

---

## 四、三个容易看走眼的直觉

1. **“审批已经有完备机制了，所以不用管”——错在一半。**
   `ctx.approval` 的底座确实很硬：请求与决定成对写审计日志、没挂应答器时自动 fail-closed 拒绝、支持中断取消（见 [`user-approval` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/user-approval/README.md)）。但它的人机交互形态还很窄：前端只有命令确认和 diff 预览，没有结构化表单、多选确认单；而且多个监听器之间没有策略编排（比如“先自动风控、高危再转人工群批”）。缺的不是底层安全栅栏，而是上层交互与审批流。

2. **“seam 越多说明扩展性越好”——要把 `service` 角色一起看。**
   全仓 140 个 `ctx` 服务中，除了 67 个 `core` 主干服务和 42 条 `seam`，还有 30 个 `service` 角色服务（覆盖连接器、IM、设备目录、认证、遥测等）与 1 个 `bundle` 角色服务（`ctx.agentLoop`）。这些 `service` 角色不是 seam：它们只有一个单一实现、也没有预留多 Provider 替换位；把它们当成“可替换能力”会高估扩展面。

3. **“跨会话工作流已经能用，就不用关注”——恢复与可观测性仍是缺口。**
   `ctx.workflowEngine` 是单 Provider seam，`ctx.goals` 与 `ctx.planMode` 属于 `core` 角色；跨会话的持久执行状态、失败恢复与多方会签在 seam 层面仍没有独立的位置。

---

## 五、真实缺口清单（给外部生态的投入方向）

- **IM 与通知渠道**：仓库已有 `ctx.im`、`ctx.imConnector`、`ctx.connectorAccounts` 等 `service` 角色服务以及若干官方连接器包，但它们尚未抽成三角色齐全的可替换 seam；若要统一接入新 IM 或通知渠道，仍缺少协议中立的渠道接缝。
- **长期记忆 / 跨会话状态**：目前没有独立的 `ctx` 键。
- **结构化人类审批**：只有 `ctx.approval` 的 waterfall 应答位，没有多步审批流 seam。
- **多方会签与审批编排**：同上。
- **可恢复的持久工作流**：`ctx.workflowEngine` 是单实现，且偏编排引擎，不提供跨会话恢复语义。

## 六、怎么查“现成能力”

- 全局 `ctx` 服务：[`docs/capability-seams.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/capability-seams.md)（140 条，角色分 `core` / `seam` / `service` / `bundle`）
- 全部包分组索引：[`packages/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/README.md)（56 个功能组、443 个包）与各组内 `README.md`
- 工具能力映射：[`docs/tool-catalog.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/tool-catalog.md)（39 个工具包）
- 配置与官方可选清单：[`docs/config-catalog.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/config-catalog.md) 与 [`packages/util/official-bundles/src/bundles.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/util/official-bundles/src/bundles.ts)
- 动手前四步查货架与扩展手册：[`01-finding-existing-capabilities.md`](./01-finding-existing-capabilities.md)、[`docs/cookbook/extension-cookbook.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/cookbook/extension-cookbook.md) 与 [`docs/cookbook/adding-a-tool.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/cookbook/adding-a-tool.md)；外部社区生态参照见 [`research.md`](./research.md)
