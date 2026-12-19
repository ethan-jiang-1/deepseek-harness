# `_digested` — DeepSeek Harness 源码消化

这个目录是对 DeepSeek Harness 源码的**消化分析**：从 TypeScript 源码出发，理解机制、架构和设计意图。它不是用户指南，也不是给 upstream 的补丁。

> **改这个目录之前**：[`CORPUS-CHARTER.md`](./CORPUS-CHARTER.md)（引用形态、基线唯一家、升级时改什么不改什么）；基线值看 [`catalog.json`](./catalog.json)。维护与同步的细节在文末「维护须知」。

## 30 秒看懂

dsh 的进程里运行的是一棵**插件树**：对话循环、读写文件、跑命令、接模型、画 Web 界面，都是树上的插件。本目录按这棵树的主轴切专题，每个专题看它的一个面——所以「插件」不是某个目录的主题，而是所有目录的底座。三个例外：`capability-seams/` 讲同一个能力有多个插件实现时怎么换实现而不改调用方（插件的竞聘位）；`plugin-system/` 把「插件」当成主题本身，分三个轴讲透——有什么（inventory）、怎么变成活树（composition）、怎么走完一生（lifecycle）；`delegation-and-orchestration/` 先给三页入门（五种交付 / 词与平面 / 新手十二问），再按**座位**分轴——驾驶座看原语机制与选择，作者座看组合、合同、终态与观测。

`_digested/` 面向已熟悉 agent harness / plugin 运行时，但尚未建立 DeepSeek Harness 概念体系的读者。这里先抓住思想主轴，再进入源码机制——而不是把 `packages/` 目录平铺成分类货架。

每个专题的 `00-map.md` 是按主干顺序阅读的**概念导读**，只建立职责、关系和阅读入口；同目录编号正文是按问题查找的**机制参考**，记录状态对象、算法、失败行为和源码入口。图放在该专题的 `figures/`。

文件名使用描述性英文短语，保留有阅读顺序意义的编号；名称应写出主题与机制，中文用于正文和图中解释。研究目录用 `00-index.md` / `00-map.md`，避免 `README.md` 触发产品文档的双语配对门禁。

## 与同级目录的关系

| 目录 | 本质 | 受众 |
|------|------|------|
| **`_digested/`** | 源码消化，机制剖析 | 想彻底搞懂背后发生了什么的人 |
| `_dsh_plugin_agent_ready_development/` | 面向 coding agent 的 SDD、GitHub Flow 与 Development Harness 独立教程 | 想理解规格、交付流程和仓库开发 Harness 怎样协作的读者 |
| `_faq_on_digested/` | 跨消化材料的二次研究 | 我自己（产出者） |

本仓库不另做用户手册。官方怎么用、怎么扩展，仍读 `docs/` 和 package README。

## 子目录

专题按 **Harness 自己的主轴** 切，不按 OpenSpec 的 schema / CLI workflow 切。

| 目录 | 聚焦 | 一句话 |
|------|------|--------|
| `system-overview/` | 总体系统专题 | 按下回车之后，这些插件怎么拼成一次能跑的对话——先读这。 |
| `two-tree-runtime/` | 两个运行时 | 同一套 Cordis 在 Node 与浏览器各长一棵插件树，中间是类型化的线：`framework/` 框架本体、`client/` 浏览器那棵树、`remote/` 两棵树之间。写插件、加 slot、加 `@Remote` 方法都从这里进。 |
| `runtime-profiles/` | 运行时配置 | 七个 launcher profile（web / headless / sdk / sdk-preset / sdk-minimal / acp / cua-mcp）与 Electron 应用自有的 desktop profile 各自带哪些插件、差在哪。 |
| `runtime-integrity/` | 插件配置 | 插件 Config 的 Schemastery 解析、Cordis 激活校验及 DSH 消费者的保证范围。 |
| `session-and-loop/` | 会话与驱动 | 对话存在哪、怎么读回来：session log 的格式、世代与投影。 |
| `agent-loop/` | 推进、边界与 Goal 驱动 | 一次对话怎么推进与收尾：turn/step 边界、goal 状态机、自动续轮。 |
| `delegation-and-orchestration/` | 委派与编排（入门三页 + 三类读者，5 个子专题） | **入门层**：`01` 五种交付、`02` 词与三个平面、`03` 新手十二问——不熟 DSH 的读者从这里进。**驾驶座**：DSH 给了哪些把工作拆解、委派、编排、推进到完成的原语（todo → subagent → workflow → ralph → goal → jobs → schedule → agent-teams），各自保证什么、什么时候用哪个。**作者座**：能力面怎么组合与收窄、合同放哪、深度与通知怎么叠加、终态与图怎么观测。子专题：`delegation-primitives/`（机制）、`primitive-selection/`（选择）、`preset-composition-and-contract-placement/`（组合与合同）、`completion-and-observation/`（终态与观测）、`design-perspectives/`（判断）。写「会委派的插件」或组 preset 从这里进。 |
| `capability-seams/` | 可替换能力 | 同一个能力（读文件、跑命令……）有多个插件实现时，怎么换实现而不改调用方——插件的竞聘位。 |
| `plugin-system/` | 插件系统（三轴） | 插件系统的三个面：`composition/` 怎么叠成活树、`lifecycle/` 从打包到卸载的七段、`inventory/` 把现成包按组列成清单（数量以该专题为准）。动手写、要交付、或查「装了为什么没生效」都从这里进。 |
| `experimental/` | 可选能力与原型 | 已评估但未承诺产品支持的实验能力。**实验身份与「可选交付」相互独立**：可选包收编进本组，而非 experimental 的包才需要产品用途或显式分类（`scripts/product-package-policy.ts`）。 |
| `tools-prompt-llm/` | 模型可见面 | 模型每一步看见什么：工具清单、系统提示词、历史投影怎么组装。 |
| `surfaces-entrypoints/` | 人对机器的入口 | 人从哪里进去：CLI、headless、Web、ACP、SDK、桌面六个入口怎么复用同一台运行时。 |
| `test-strategy/` | 测试体系 | DSH 怎么测：测试资产怎么分布、怎么防漏、一个变更怎么选层与算够；外加快照机制、CI 门禁、可靠性纪律与插件项目契约。 |
| `development-flow/` | 决策 SDLC | 一条决定怎么走完全程：提案 → 落地 → 维护 → 忘记 → 回写。`.agents/notes/` 的两轴路径、三生命周期义务、三个 leaf 门禁、状态转换的改写纪律、归档四分法与哈希封印、元环回写与六条可证伪缺口，以及规则的准入判据、阻塞权、逃生舱治理与退役论证。 |
| `_coverage/` | 覆盖矩阵 | 维护索引：每个专题承诺回答什么、最后对到哪个源码 commit。 |
| `harness-idea/` | 消化后的理解与判断 | 判断层：dsh 这种 harness 形态做对了什么、边界与成本在哪。 |
| `canon/` | 词、流程与生态惯例 | 宪章层：每个承重词的 repo 原文与它排除的写法、常规流程的名字与边界、生态做法的证据等级。写页或审页之前先查。 |
| `_change_log/` | 上游同步记录 | 每次 upstream 同步的范围、审计与修复记录。 |
## 术语速查

权威定义在 [`docs/glossary.md`](../docs/glossary.md)；「本卷怎么用这些词」的完整版在 [`canon/`](./canon/00-map.md)。这里只放三条入口，细节不在此重复：

| 你要 | 去哪 |
|---|---|
| 查一个词该写成什么、不要写成什么 | [`canon/GLOSSARY.md`](./canon/GLOSSARY.md) |
| 弄清为什么是这个词（七条设计判断） | [`canon/02-judgements.md`](./canon/02-judgements.md) |
| 查常规流程的名字、或判断一个生态做法能不能借 | [`canon/10-process.md`](./canon/10-process.md)、[`canon/11-ecosystem.md`](./canon/11-ecosystem.md) |

## 阅读路径

![消化阅读主干](./figures/topics.svg)

下面三节分工：**本节**按「你脑子里的问题」找专题；下一节给第一次通读的线性顺序；再下一节按「你要做的事」找入口。

- **熟悉 agent / plugin 运行时，但不熟 dsh** → [`system-overview/00-map.md`](./system-overview/00-map.md)
- **想先搞懂 Cordis 在这棵树里到底是什么** → [`two-tree-runtime/framework/00-map.md`](./two-tree-runtime/framework/00-map.md)；两棵树怎么分工见 [`two-tree-runtime/00-map.md`](./two-tree-runtime/00-map.md)，官方入门仍是 [`docs/cordis-primer.md`](../docs/cordis-primer.md)
- **想搞懂 `dsh --profile web` 怎么变成进程的** → [`runtime-profiles/00-map.md`](./runtime-profiles/00-map.md)
- **想写或诊断插件 Config、判断 dump/schema/UI 分别证明什么** → [`runtime-integrity/00-index.md`](./runtime-integrity/00-index.md) → [`plugin-system/lifecycle/09-configuration-and-settings.md`](./plugin-system/lifecycle/09-configuration-and-settings.md)
- **想搞懂插件系统本身（怎么成树、怎么走完一生、现成有什么）** → [`plugin-system/00-map.md`](./plugin-system/00-map.md)
- **要确认一个词 DSH 到底怎么讲，或动笔前对一遍引用纪律** → [`canon/00-map.md`](./canon/00-map.md)
- **想搞懂一轮对话怎么跑** → [`session-and-loop/00-map.md`](./session-and-loop/00-map.md)
- **想搞懂 idle 之后谁在推进、goal 为什么自动续轮** → [`agent-loop/00-map.md`](./agent-loop/00-map.md)
- **第一次接触委派工具、连术语都不熟** → [`delegation-and-orchestration/01-one-task-five-ways.md`](./delegation-and-orchestration/01-one-task-five-ways.md) → [`02` 词与平面](./delegation-and-orchestration/02-terms-and-planes.md) → [`03` 新手十二问](./delegation-and-orchestration/03-newcomer-questions.md)
- **想搞懂 DSH 给了哪些工作编排原语、什么时候用哪个** → [`delegation-and-orchestration/00-map.md`](./delegation-and-orchestration/00-map.md) 的「四条读法」
- **要写一个会委派/会组合的插件、或想知道一条链为什么会断/怎么证明** → [`delegation-and-orchestration/00-map.md`](./delegation-and-orchestration/00-map.md) 的「症状 → 页」与作者座两个子专题
- **想搞懂磁盘上的 session 文件怎么跨格式世代读** → [`session-and-loop/04-session-format-generations-and-migrations.md`](./session-and-loop/04-session-format-generations-and-migrations.md)
- **想加能力或换后端** → [`capability-seams/00-map.md`](./capability-seams/00-map.md)
- **想研究实验与可选能力** → [`experimental/00-map.md`](./experimental/00-map.md)
- **想搞懂模型看见什么** → [`tools-prompt-llm/00-map.md`](./tools-prompt-llm/00-map.md)
- **想搞懂 CLI / headless / Web / 桌面 / ACP / SDK 怎么复用同一套 runtime spine** → [`surfaces-entrypoints/00-map.md`](./surfaces-entrypoints/00-map.md)
- **想给 Web UI 加功能、或新增一个 `packages/client/*` 插件包** → [`two-tree-runtime/client/00-map.md`](./two-tree-runtime/client/00-map.md)
- **想搞懂一个 `@Remote` 方法怎么变成 `ctx.remote.<ns>` 上的类型化 stub** → [`two-tree-runtime/remote/00-map.md`](./two-tree-runtime/remote/00-map.md)
- **想搞懂 DSH 自己怎么测试（资产分布、防漏、选层判据、快照、门禁、可靠性）** → [`test-strategy/00-map.md`](./test-strategy/00-map.md)
- **想搞懂 dsh 为什么对读者友好（harness 思想）** → [`harness-idea/00-map.md`](./harness-idea/00-map.md)

## 第一次通读：按概念依赖的主干

专题不是并列的货架：每个专题都假设读者已经建立前一步的心智模型。第一次读按这张表走，**只读每个专题的 `00-map.md`**（概念导读），遇到具体机制再进编号正文：

| 步 | 读 | 读完之后你应该能回答 |
|---|---|---|
| L0 | [`canon/00-map.md`](./canon/00-map.md) | DSH 的三个承重词群（组合 / 时间 / 能力）分别指什么、彼此什么关系 |
| L1 | [`system-overview/00-map.md`](./system-overview/00-map.md) | 这台机器是「插件树 + 事件流」，loop 只是树上的一个插件 |
| L2 | [`plugin-system/`](./plugin-system/00-map.md) → [`plugin-system/composition/`](./plugin-system/composition/00-map.md) → [`runtime-profiles/`](./runtime-profiles/00-map.md) | profile 怎么叠成树、七个 profile 各装什么 |
| L3 | [`capability-seams/00-map.md`](./capability-seams/00-map.md) | 一项能力怎么做到「换后端不改调用方」 |
| L4 | [`session-and-loop/00-map.md`](./session-and-loop/00-map.md) | 事实存在哪（session log）、什么是 surface、turn/step 怎么划分 |
| L5 | [`agent-loop/00-map.md`](./agent-loop/00-map.md) | idle 之后谁在推进、四层结束边界的区别 |
| L6 | [`tools-prompt-llm/00-map.md`](./tools-prompt-llm/00-map.md) | 模型每一步看见什么、工具调用走哪条管道 |
| L7 | [`two-tree-runtime/00-map.md`](./two-tree-runtime/00-map.md) | Web 为什么是两棵树、状态归谁 |
| L8 | [`surfaces-entrypoints/00-map.md`](./surfaces-entrypoints/00-map.md) | 人从六个入口进来时，共用的是哪一套运行时 |
| L9 | [`delegation-and-orchestration/00-map.md`](./delegation-and-orchestration/00-map.md) | 拆解/委派/编排有哪些原语、什么时候用哪个 |
| L10 | [`experimental/00-map.md`](./experimental/00-map.md) | 「实验合同」是什么、为什么有些能力默认关 |
| L11 | [`test-strategy/00-map.md`](./test-strategy/00-map.md) → [`development-flow/00-map.md`](./development-flow/00-map.md) | DSH 怎么证明自己没坏、一条决定怎么走完全程 |
| L12 | [`harness-idea/00-map.md`](./harness-idea/00-map.md) | 这套形状为什么对参与者友好、代价在哪 |

同一层内多个条目按箭头顺序读。`canon` 之后的每一步都可以回头查 canon 的词表。专题承诺的核验范围以 [`_coverage/00-index.md`](./_coverage/00-index.md) 为准；未列问题不隐含完整覆盖。跨专题研究放在 `_faq_on_digested/`。

## 按任务找

已经知道要做什么时，从这张表直接进：

| 你要做的事 | 从哪进 |
|---|---|
| 给插件加一条委派能力（谁来干、能不能再委派） | [`delegation-and-orchestration/preset-composition-and-contract-placement/`](./delegation-and-orchestration/preset-composition-and-contract-placement/00-map.md) |
| 决定用哪个原语（subagent / workflow / goal / team / jobs） | [`delegation-and-orchestration/primitive-selection/`](./delegation-and-orchestration/primitive-selection/00-map.md) |
| 第一次接触委派工具，想先看懂它在干什么 | [`delegation-and-orchestration/01-one-task-five-ways.md`](./delegation-and-orchestration/01-one-task-five-ways.md) |
| 把一条链的状态看见、画出来、证明它真的跑通 | [`delegation-and-orchestration/completion-and-observation/`](./delegation-and-orchestration/completion-and-observation/00-map.md) |
| 写一个新插件包、接进组合、走完发布 | [`plugin-system/`](./plugin-system/00-map.md) |
| 换掉一个能力的实现（文件、命令、模型、浏览器） | [`capability-seams/`](./capability-seams/00-map.md) |
| 加 Web UI / 客户端投影 | [`two-tree-runtime/client/`](./two-tree-runtime/client/00-map.md) |
| 决定模型每一步看见什么 | [`tools-prompt-llm/`](./tools-prompt-llm/00-map.md) |

## 遇到难点先看图

这些图用具体输入、状态变化与诊断点解释机制；进入对应页面后再查完整规则和源码：

| 容易混淆的问题 | 图文入口 |
|---|---|
| 插件已挂载，为什么还没有解析 Config？ | [依赖等待与激活校验](./runtime-integrity/01-schemastery-configuration-and-usage.md) |
| 缺省、null、错类型和未知键分别怎样处理？ | [精确解析路径](./runtime-integrity/02-coercion-and-fail-fast-mechanisms.md) |
| intersect、union 与 transform 会怎样共享输入？ | [组合结果与输入回写](./runtime-integrity/04-advanced-algebraic-patterns.md) |
| 日志只追加，模型历史为什么能被替换？ | [当前 surface 的替换示例](./session-and-loop/01-session-event-map.md) |
| 同一次工具增删，为什么不同模型收到的输入不同？ | [工具更新的路由投影](./tools-prompt-llm/02-tool-pipeline-approval-and-timeouts.md) |
| 上传了文件或图像，模型实际收到什么？ | [附件到请求的投影与卸载](./tools-prompt-llm/06-file-and-image-content-projection.md) |
| 同一个 preset id，为什么父子 Agent 与新 Agent 的组合不同？ | [修订保留与释放时间图](./delegation-and-orchestration/preset-composition-and-contract-placement/02-preset-composition-as-a-static-self-contained-model.md) |
| 只改一个设置，为什么以后不再跟随 bundle 默认值？ | [完整覆盖与 reset 的结果](./plugin-system/lifecycle/09-configuration-and-settings.md) |

## 验证

修改本目录后运行：

```sh
node _digested/render-indexes.mjs   # 从 catalog.json 重生成覆盖矩阵
node _digested/verify.mjs
```

`verify.mjs` 校验：Markdown / SVG / 校验脚本的严格 UTF-8 与单个结尾换行、Markdown 相对链接和锚点、SVG 的 XML 结构与实体、外部链接近 `master`、`catalog.json` 与文件树双向一致、覆盖矩阵与 catalog 渲染一致、Markdown 表列数与表头一致、四份宪章副本逐字一致、canon 标注引文与所引 repo 文件逐字一致，以及 `claims.json` 的 claim 与计数指标。

宿主门禁的关系：仓库根的 `verify-repository-references`（`scripts/verify-repository-references.ts`）拒绝维护文件里出现真实 commit 标识符，其 `excludedPrefixes` 仅排除 `vendor/` 与 `.agents/notes/archived/`，**不豁免**本地 4 个下划线研究语料目录。由于本语料按设计在 `_change_log/` 与证据出处里引用历史 commit，运行 `pnpm run verify-repository-references` 对本地语料**预期为红**（上游脚本自带单测 `pnpm exec vitest run scripts/verify-repository-references.spec.ts` 必须保持为**绿**）。本目录的权威校验器是上面的 `node _digested/verify.mjs`。

## 维护须知

这一节是给维护者的，不是阅读入口。

## 分支纪律

| 分支 | 上面有什么 |
|------|------------|
| `master` | 干净的 upstream 镜像。不放研究材料，不改产品代码。 |
| `ethan` | 研究分支。源码整树照搬 upstream tag；研究材料位于 `_digested/`、`_dsh_plugin_agent_ready_development/`、`_faq_on_digested/` 与 `_misc/`。 |
| `ethan2` | `ethan` 的工作副本，两者在每次同步后保持指向同一提交。 |

同步方式（权威口径见 [`_change_log/00-index.md`](./_change_log/00-index.md) 的「同步操作手册」）：把产品源码**整树对齐到当前发布版本的 release tag**（取 [`catalog.json`](./catalog.json) 的 `baseline.tag`；不做内容合并、不跟 master 分支头、除 4 个本地独有研究语料目录外不留任何本地源码补丁），再按 `_change_log/` 审计过期结论；完成后把另一条分支快进到同一提交。旧口径「非快进 merge + 逐冲突解决」在 0008 退役。**不要读成「跟 master 分支头」**——master 上未发版的提交不属于目标版本；具体领先量记在当轮 `_change_log`。

> **产品源码审计基线**：以 [`catalog.json`](./catalog.json) 的 `baseline` 为准；当前渲染值见 [`_coverage/00-index.md`](./_coverage/00-index.md)。每次同步产品源码后，在 [`_change_log/`](./_change_log/00-index.md) 记录范围，并按 [`_coverage/`](./_coverage/00-index.md) 逐页复核。合入记录与**执行口径与可照做的同步操作手册**的唯一权威在 [`_change_log/00-index.md`](./_change_log/00-index.md)（`ethan` = 目标 release tag 的原样 + 4 个本地独有研究语料目录，按内容级而非路径级验收，没有 merge 这回事）。0008 轮语料维护的**独立复核**见 [`_change_log/0008-independent-recheck.md`](./_change_log/0008-independent-recheck.md)；0009 轮的**独立反查**见 [`_change_log/0009-independent-recheck.md`](./_change_log/0009-independent-recheck.md)。本地跟踪的独有内容仅限于 `_digested/`、`_faq_on_digested/`、`_dsh_plugin_agent_ready_development/`、`_misc/` 四个下划线语料目录（另加 `_misc/` 下**不入库**的 `_model_vendors/`，忽略规则写在 `_misc/.gitignore`；个人 `.pi/` 本地文件改由不入库的 `.git/info/exclude` 消化，产品树与 `scripts/` 逐字节取 tag 原样）。`_misc` 为低重要性杂项：`_references` 冻结存档只随轮更新基线行，`_scratch` 不跟踪内容。

语料自身的维护轮次（读者反馈驱动的重写、redesign 波次、门禁新增）记在 [`_coverage/00-corpus-maintenance.md`](./_coverage/00-corpus-maintenance.md)；本目录的结构目标与执行顺序见 [`REDESIGN.md`](./REDESIGN.md)。
