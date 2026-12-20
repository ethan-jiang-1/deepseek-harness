# GLOSSARY · DSH 的词

> 这是 canon 的核心表：DSH 承重词的原文、含义与排除写法。**五分钟读法**：先读 [`00-map`](./00-map.md) 的三组关系图建立画面，再按本表顺序扫**三节**——「对象与组合」「时间与状态」最容易按别家 harness 的习惯读错，「运行时与扩展」是 `ctx`、surface、scope、waterfall、initiator 这些每天都要用的词，第一次通读时就要扫，不要留到查词时（三角色配合 [`../capability-seams/00-map.md`](../capability-seams/00-map.md) 的图）。查词时先定组再定行。

一行一个词。四列：**怎么称呼**、**DSH 怎么说**、**它指什么**、**不要写成什么**。

每条依据前的标记只有两种：**原文**（repo 里逐字可搜到，允许省略号截断）与**译**（repo 是英文，这里给中译）。搜不到的句子不进这张表；[`verify.mjs`](../verify.mjs) 的 canon 引文校验会逐字比对每条引文与它点名的 repo 文件。「不要写成」一栏来自实际返工：每一条都对应过一次被改回来的替换——它们不是风格偏好，是已经付过代价的混淆。

## 对象与组合

| 词 | DSH 怎么说 | 它指什么 | 不要写成 |
|---|---|---|---|
| `plugin` | **原文**「plugins contribute services, typed events, and reversible effects to a shared context」（[architecture](../../docs/architecture.md)） | 向 Cordis 上下文贡献能力的模块；一个实例在配置里是一行 | 「插件包」「插件组件」 |
| `bundle`／组合包 | **原文**「Cordis 配置项及其挂载代码的分发格式」（[architecture.zh](../../docs/architecture.zh.md)） | 声明 `dsh.bundle.patch` 的可安装发布单位 | 「插件集」「扩展包」 |
| `profile` | **原文**「…is a named composition stored in the Harness home. It lists the bundles it stacks…」（[architecture](../../docs/architecture.md)） | 一次启动的具名组合：**launcher profile** 住在 `$DSH_HOME/profiles/<name>` 并由 CLI 发现；**应用自有 profile**（现仅 Electron 的 `desktop`）同路径但由应用用 `loadProfileDirectory` 直装、CLI 不可达 | 「入口 profile」；「应用 profile」只在确指应用自有 profile 时用 |
| `preset` | **原文**「Define an Agent’s child plugins in ordinary Cordis YAML. Declare several presets and let sessions select one.」（[agent-preset](../../packages/preset/agent-preset/README.md)） | 会话级声明；shipped 五个 id 是 `standard` / `ptc` / `minimal` / `cordis` / `chat`（`cordis` 的显示名是 Creator mode / 创造模式） | 「模式」「mode」 |
| `composition` | **原文**「`--dump-config` reports the configured composition」（[app-boot](../../packages/boot/app-boot/README.md)） | 有序层叠算出来的配置集合 | 「配置树」「完整 cordis.yml」 |
| `patch`／`row` | **原文**「Later layers win per row; a patch replaces the targeted row's complete `config` value rather than deep-merging keys, and may insert new rows」（[cli reference](../../apps/cli/reference/README.md)） | 按 id 定位并整份替换，或插入新行 | 「深合并」「字段覆盖」 |
| roster | **原文**「它列出自己叠放的组合包」（[architecture.zh](../../docs/architecture.zh.md)）；字段 `dsh.profile.bundles` | 「装进去了」的可读回证据 | 把 `node_modules` 叫 roster——那是依赖 |

## 时间与状态

| 词 | DSH 怎么说 | 它指什么 | 不要写成 |
|---|---|---|---|
| `turn`／轮次 | **原文**「一次对已接纳输入的排空过程，在模型及其工具停止工作或终止策略介入后结束」（[glossary.zh](../../docs/glossary.zh.md)） | 会话推进的基本单位 | 「回合」「对话轮」 |
| `step`／步骤 | **原文**「一次模型请求，以及由模型响应引发的工具执行」（[glossary.zh](../../docs/glossary.zh.md)） | turn 内部的一步。一次 step 是一个**逻辑**请求周期：`agent/request-error` 的重试在同一 step 内表现为多次 attempt，不新开 step | 「迭代」「循环次数」 |
| `round` | **原文**「承载一个轮次的外层策略迭代」（[glossary.zh](../../docs/glossary.zh.md)） | 策略层迭代（Goal Round、Ralph Round） | 「轮次」——两者不可互换 |
| `exchange`／交互段 | **原文**「…接纳真人输入的轮次起，到下一个这样的轮次为止；由通知（子 agent 完成、Goal Round、定时任务等）唤醒的轮次归入前面的交互段」（[glossary.zh](../../docs/glossary.zh.md)） | Chat 折叠的边界；通知唤醒的轮次归入前面的交互段 | 「会话片段」 |
| `goal`／Goal Round | **原文**「附着在现有会话上的单个持久完成目标……为当前目标接纳的一次续行周期」（[glossary.zh](../../docs/glossary.zh.md)） | 持久目标与其续行 | 「任务」「计划」 |
| `human command`／人类命令 | **原文**「以斜杠开头的指令，由面向人类的适配器通过 `ctx.commands` 解释并执行，不会成为模型消息」（[glossary.zh](../../docs/glossary.zh.md)） | 人与模型的另一条入口 | 「命令工具」「斜杠工具」 |
| session log／会话日志 | **原文**「the session log remains its source of truth」（[glossary](../../docs/glossary.md)） | 会话日志是唯一真相源头；追加写的持久事实 | 「聊天记录」「transcript」 |
| projection／投影 | **原文**「registered units fold committed events; carriers read selected client views through `getProjections()`」（[architecture](../../docs/architecture.md)） | 由日志折叠出的当前值，可重建 | 「摘要」「缓存」 |
| `sessionData` | **原文**「`ReadonlySessionData` and `SessionData` carry one Session's header, inherited cut, and event log, plus the write handle that stores appended events. … `SessionDataService` is the abstract `ctx.sessionData` service whose provider creates and opens data.」（[session-data](../../packages/core/session-data/README.md)） | 位于持久化与 `Session` 之间的会话数据缝：`ctx.sessionData` 负责创建/打开读写数据视图、按日志增量维护 State Map 并支持 `fork` | 「SessionStore」「持久化后端」——前者建在 `SessionData` 之上，后者只是其存储实现 |
| storage domain | **原文**「the Consumer data form … the backend contract's only Consumer and the typed API everything else uses」（[storage](../../docs/subsystems/storage.md)） | 三层分工里的中间层：hub（`ctx.storage`）选后端，data form（`ctx.storageDomain`）拥有语义，插件只碰 data form | 「数据库」（那是后端 json/sqlite）「插件数据根」 |

## 运行时与扩展

| 词 | DSH 怎么说 | 它指什么 | 不要写成 |
|---|---|---|---|
| `seam` | **原文**「一种包含三种角色的*可替换能力*」（[glossary.zh](../../docs/glossary.zh.md)） | 三角色齐备才算；单角色只是其中一员 | 「接口」「抽象层」 |
| Service Definition | **原文**「拥有自身 `ctx.<key>` 和词汇类型的 Cordis `Service`……绝不是 TypeScript `interface`」（[glossary.zh](../../docs/glossary.zh.md)） | 占住 `ctx.<key>` 的抽象类或注册表 | 「接口定义」 |
| Service Provider | **原文**「one or more **Service Providers**」（[glossary](../../docs/glossary.md)） | 提供方，按包计 | 「后端」——除非确指网络后端 |
| Consumer | **原文**「one or more **Consumers** that inject the service」（[glossary](../../docs/glossary.md)） | 注入该服务的插件 | 「客户端」——`client` 在本卷专指浏览器那棵树 |
| `scope`／scope key | **原文**「按 agent（智能体）划分的注册单位……一个活跃的 agent 就是其自身 scope 的 key」（[glossary.zh](../../docs/glossary.zh.md)） | 注册的**归属**只有扁平两层：每项贡献要么*全局*，要么*带作用域*（恰好属于一个 scope key）。**但查找会沿 scope parent chain 从最远祖先读到当前 agent**（preset 是显式祖先层）——扁平指归属，不指查找路径。机制见 [`docs/subsystems/scope.md`](../../docs/subsystems/scope.md) 与 [`../plugin-system/composition/00-map.md`](../plugin-system/composition/00-map.md) | 「租户」「权限域」「继承树」（归属不是树） |
| `slot` | **原文**「`ctx.slots.register({ name, children?, store?, inject? }, Component)` for extension positions」（[client AGENTS](../../packages/client/AGENTS.md)） | UI 上的命名插槽 | 「组件位置」「容器」 |
| `waterfall` | **原文**「**Waterfall listeners MUST call `next()`** to delegate」（[AGENTS](../../AGENTS.md)） | 事件委托链 | 「钩子链」 |
| surface | **原文**「Every surface event requires `surfaceOp`; known log-only events forbid both surface metadata fields.」（[session](../../docs/subsystems/session.md)） | 能进入模型消息投影的五类事件（system / user / assistant / tool-result / developer message）构成的有序集合；其余事件是 log-only 的持久事实 | 「聊天记录里的消息」「UI 事件」 |
| `ToolStep` | **原文**「Before each model step, AgentLoop captures `ctx.tools.getAll(agent)` as a `ToolStep`. The step's prompt declares those entries; its batch and nested program calls execute only them」（[tools](../../docs/subsystems/tools.md)） | 单次模型 step 开始前捕获的工具清单快照：该 step 的 prompt 声明与工具批次/嵌套程序调用都钉死在这份集合上 | 「全局工具表」「运行时工具列表」 |
| `followup` / `steer` / `inject` | **原文**「The unified `send` method exposes target and wakeup routing directly; `followup`, `steer`, and `inject` are fixed-preset aliases.」（[core](../../docs/subsystems/core.md)） | inbox 三入口：followup 开新 turn、steer 插到下一步、inject 塞材料不唤醒 | 「异步调用」「回调」 |
| initiator | **原文**「Ambient presence is neither liveness proof nor authorization;」（[core](../../docs/subsystems/core.md)） | 因果归属边界：`currentInitiator()` 只回答这段操作继承自哪个 Agent，不是存活证明也不是授权 | 「当前用户」「调用者」 |
| goal activation | **原文**「The durable phase answers what happened to the objective. Process-local activation separately answers whether a continuation consumer may start another round.」（[goal](../../docs/subsystems/goal.md)） | phase（持久）与 activation（armed/disarmed，进程内、不持久化）是两根正交的轴；重启即 disarmed，要 human re-arm | 把 armed 当成持久状态 |

## 边界与位置

| 词 | DSH 怎么说 | 它指什么 | 不要写成 |
|---|---|---|---|
| Harness home | **原文**「stored in the Harness home」（[architecture](../../docs/architecture.md)） | 机器本地的状态根 `$DSH_HOME` | 「数据目录」「安装目录」 |
| `workspace` | **原文**「A workspace is the persistent record of a directory the user works in: a stable id over a canonical path, a display title, and the ordered account of sessions that belong to it」（[workspace](../../docs/subsystems/workspace.md)） | 导航与分组用的登记 | 「项目」「工作目录」 |
| `app surface` | **原文**「A profile is how one dsh installation ships distinct compositions from the same launcher」（[app-boot](../../packages/boot/app-boot/README.md)） | profile 决定起哪个面 | 「应用面」「入口面」 |
| `product` | **原文**「Every part of the product is a plugin」（[architecture](../../docs/architecture.md)） | 整台运行中的 dsh；只作整体名词或形容词 | 「产品型 X」「产品 profile」 |
| `quality gate`／门禁 | **原文**「quality gate」与「质量门禁」（[i18n/terminology](../../docs/i18n/terminology.md) 英中对照行） | 可机械失败的检查脚本 | 泛指一切「拦住」；`docs/AGENTS.md` 要求写具体检查名 |

## 证据与验证

| 词 | DSH 怎么说 | 它指什么 | 不要写成 |
|---|---|---|---|
| `keyless` | **原文**「Replay is the keyless default」（[vitest.snapshot.config.ts](../../vitest.snapshot.config.ts)）；「A no-key test proves plumbing; only a with-key run proves the agent works against a real model」（[testing](../../docs/testing.md)） | 不发生真实 provider 调用的取证方式：跑真插件、真 profile，只有模型流是回放的。`replay` 与 `refresh` 都 keyless，只有 `record` 是 live API | 「mock」「离线测试」——它不 mock 产品；也不能写成「等价于真 API」，它与 with-key 是**成对**关系。详见 [`../test-strategy/`](../test-strategy/00-map.md) |

## 怎么读这张表

- 标「原文」的必须能 grep；grep 不到，说明这条已经过期，按 [`03-retired`](./03-retired.md) 的规则处理。
- 一个词在这张表里只能有一种含义。要表达第二个意思，就给它另一个词。
- 本表不收录本语料自己的分类、指标、阶梯——它们不是 DSH 的词，不配与上表并列。
- 权威定义的完整版本在 [`docs/glossary.md`](../../docs/glossary.md) 与 [`docs/glossary.zh.md`](../../docs/glossary.zh.md)；本表是它们的引用索引，不是替代。
