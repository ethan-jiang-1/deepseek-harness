# Answer 33 · DSH 怎么看 Agent Swarm：先学会怎么选、看懂多 Agent 怎么转，再吃透底层硬货

> **先用三句大白话定调（别被各种 Swarm 名词吓住）**：
> 1. **一线实战的第一铁律不是“多开人”，而是“别把脑子塞满垃圾”**（`Context Efficiency > Parallelism`）：多开 10 个 Agent 很容易，难的是每个人都只看到自己该看的信息、闲着时不乱烧钱、同时改代码不互相覆盖，且干完有人真去跑测试验收。
> 2. **三家产品其实是三种完全不同的脾气**：**Google Antigravity** 像**“精装全包管理体系”**（群规、白板、工位、监工、四道质检全给你配好）；**Claude Code Agent Teams** 像**“极简白板 + 便利贴 + 门禁卡”**（几个本地文件夹当任务板和信箱，加一道测试不通过退出码 `2` 不准下班的硬闸）；**DeepSeek Harness（DSH）** 走的则是第三条路——**“乐高工业工作台”**，不把某一种团队形态写死进核心循环，而是把记账本、对讲机、闹钟、独立隔间、质检门禁、甚至雇外援（Claude Code / Codex）全拆成可插拔零件。
> 3. **所以别只盯着 DSH 的 `agent-team` 开关看**：DSH 应对不同规模的活，实际上有**从轻到重 5 档日常打法（展开共四层八种形态）**——90% 的活根本不用拉群，该单干就单干，该上流水线就上流水线，真到百人并发大重构就把 DSH 退居二线当标准执行引擎塞进外部平台。

---

## 一、先治“头昏脑胀”：60 秒看懂你手头的活到底选哪一档

哪怕很熟悉 Agent 开发，一碰到多 Agent 也容易发怵——不是因为工具太少，而是因为**把五种完全不同的干活方式混成了一锅粥**。

把复杂的架构词先放一边，想象你是**一个研发团队的 Tech Lead**。手头来了一个活，你其实只需要顺着下面 5 个问题从上往下问自己一遍，60 秒就能拍板：

![60 秒多 Agent 选型决策树：先排除伪并发，再按协作关系挑最轻一档](./figures/how-to-choose-in-60s.svg)

### 直接抄作业：按你手头的活对号入座

| 你手头正在干什么活？ | 在 DSH 里直接选什么 | 它实际怎么转（一句话画面） | 最容易踩的 1 个坑 |
|---|---|---|---|
| **活 1：只是要读几十个文件、筛日志、批量改个格式，思路是连贯的** | **别开多 Agent！** 用单会话 **`PTC`（`run_code`）** 或普通 `Standard` + `goal` | 还是一个人干，但自己写一小段脚本在内存里把脏活滤完，只把干货留进大脑 | 把强串行活硬拆给 5 个 Agent，光互相交代背景就能把速度和质量全拖垮 |
| **活 2：长线硬骨头（大重构/修顽固 Bug），聊久了脑子开始变糊涂、反复走老路** | **`ralph`**（实验包 `ralph-bundle`） | 干完一轮把代码落盘、写一张简短交接单，**清空脑子换一个全新 Agent** 接着下一轮 | `ralph` 只听工人自报“我干完了”，**不会自动独立验收**，必须配测试命令自查 |
| **活 3：主线要改代码，但顺手要查 1–2 个复杂模块，或找个“旁观者”审 Diff** | **`subagent`**（可选配只读 `preset`；要交叉审稿还可挂 **`claude-code`/`codex`** 外援） | **主写 + 周边只读助手**：你继续干主线，助手在后台干净上下文里查完/审完交回一份结论 | 别让助手在后台跑着时自己写 `sleep` 死等；**直接结束当前回合**，助手干完会自动叫醒你 |
| **活 4：40 个模块做同一套安全审计、接口迁移扫描，最后汇总成一份报告** | **`workflow`**（沙箱 JS 编排脚本） | **流水线工厂**：脚本一口气铺开几十上百个工位（`pipeline()`/`parallel()`），**工人之间不聊天**，脚本收齐 JSON 自动汇总 | `workflow` 跑在内存里**没有断点日志**，停电或取消要重跑；超长跨天批处理请改用外置队列调 SDK |
| **活 5：前后端 + 测试 3–5 个角色要边改边对表，有先后依赖，还要跨重启不丢进度** | 根会话打开 **Agent teamwork**（`agent-team`）+ 显式补 **Worktree 隔离** 与 **验收 Hook** | **敏捷小项目群**：大家共用一块任务看板（`team_task_*`），靠 `send_message` 互相喊话开工 | **最大误区**：任务依赖解开**绝不会自动叫醒队友**！必须显式 `send_message` 喊人；且默认共享目录，并行写代码请务必各自 `enter_worktree` |
| **活 6：几十上百个 Agent 7×24 同时改一个巨型代码库（Cursor SQLite 级）或跑高合规金融平台（BAMAgent 级）** | **别用单机 Web 硬扛！** 把 DSH 退居二线，用 **`dsh headless --json` / TS & Python SDK / ACP Server** 当标准执行引擎 | **外置大工厂 + DSH 发动机**：外面自建高并发 VCS、Worktree 池、费用熔断与人工审批台，每个具体任务包给 DSH 进程跑 | 千万别拿单机 8 槽池和进程内任务板去硬顶百人并发写 |

> **还没画面感？** 强烈建议先花 3 分钟看分篇 [`01 · 先看懂再动手：4 个真实多 Agent 运转剧本`](./01-mental-model-and-playbooks.md)——它像电影分镜一样把“谁启动谁、什么时候睡着不花钱、怎么被叫醒、两个人同时改文件怎么不炸”一步步演了出来。

---

## 二、说人话对比：Antigravity、Claude Code 和 DSH 到底差在哪？

业界现在讨论最热的两套原生多 Agent 产品是 Google Antigravity 和 Claude Code Agent Teams。把 DSH 摆在它们旁边，不要一上来记九个维度的专业术语，先记住**三家最根本的性格差异**：

- **Google Antigravity = “精装全包管理体系”**
  它替你把经过验证的组织纪律直接做成了产品：按任务大小分好档（`Subagents` / `/boost` / `/swarm` / `/teamwork`）；强制所有人把话说在**透明公共板**上用 `@mention` 沟通、**明令禁止私信**（防私聊塞爆协调者）；自带 `@monitor` 盯停滞、自带独立工作副本、自带四道对抗验收角色，连谁卡住了谁都有可回放的通信图。**好处是省心、规矩严；代价是强绑定这套预设管理模板。**
- **Claude Code Agent Teams = “极简白板 + 便利贴 + 门禁卡”**
  它不造重型平台，只在本地落几个文件夹当共享任务板和 JSON 邮箱，让 3–5 个 Claude Code 会话横向配合；最狠的一招是**确定性退出码 `2` 门禁**（队友想把任务标为完成时，Hook 自动跑联调测试，不过返回退出码 `2` 直接硬打回继续修），外加 `auto mode` 下防同伴伪造“用户已批准”提权。**好处是极轻、把自由度还给模型；代价是官方坦承仅限交互式、不适合多人同改一文件、不支持嵌套。**
- **DeepSeek Harness（DSH）= “乐高底板 + 可换零件的工业工作台”**
  DSH 的判断很清醒：**今天还没有哪一种 Swarm 拓扑通吃所有工程场景**。因此它拒绝把“公共板”“自动 DAG 派单”或“强制 Worktree”写死在核心循环 `agent-loop` 里，而是把状态、通信、调度、隔离、验收全部拆成独立的可替换接缝（`seam`）。

落到实战选型，三家的核心差异就这 6 件事：

| 你最关心的事 | Google Antigravity | Claude Code Agent Teams | DeepSeek Harness（DSH） |
|---|---|---|---|
| **开箱省心度** | **最高**：公共板、独立副本、对抗验收一键配齐 | **中等**：开开关即用，但文件冲突与编排靠模型自觉 | **轻活开箱即用，重活需拼乐高**：档 1–3 开箱顺手；档 4 并行写团队需显式挂 Worktree + 验收 Hook |
| **成员怎么聊天** | **强制透明公共板 `@mention`，禁止私信** | 本地 JSON 邮箱（可点对点、可广播） | 统一走 `subagent` 树 `send_message` 点对点 Steer（冷成员自动拉起），**无强制公共板**；`workflow` 工人互不聊天 |
| **谁来叫醒开工** | 空闲零输出休眠，被 `@mention` 唤醒 + `@monitor` 盯停滞 | 共享任务板依赖解锁后开放自认领 | 结束回合即零输出休眠，收消息唤醒；**刻意不在任务解锁时自动开工**（防改计划误拉人空烧钱），须显式发消息喊人 |
| **多人写代码防冲突** | 内置独立工作副本 + `/teamwork` 独占文件所有权 | 共享目录（官方警示避免多人改同文件） | 默认共享目录 + OS 写沙箱 + 建议性 `writeScopes`；可叠加实验包 **`worktree` + `sandbox-policy-git`** 或远端 `ssh`/`exec-host` 物理隔离 |
| **怎么防“口头完成”** | 内置 `@verifier` 与 `/teamwork` 四道对抗审核 | `TaskCompleted` 退出码 `2` Hook 硬拦截 | 原生强类型拦截插件 + 兼容退出码 `2` 的 `hooks` 桥 + 防提权 `auto-review` + `outputSchema` 强校验；**无一键内置对抗验收管线** |
| **独有长板** | 组织形态产品化 + 可回放通信权重 `Graph` | 极简本地原语 + 退出码 `2` 门禁直觉极好 | **① 异构元底座**：能把 Claude Code、Codex、ACP、独立进程 DSH 统统纳编进同一棵树做跨模型评审；**② 一等无头/SDK/Webhook/IM**，天然可嵌入企业大平台 |

---

## 三、别把 DSH 看窄了：它不是一个功能，而是四种“变身角色”

很多人以为 DSH 处理多 Agent 就只有“开 `agent-team` 开关”这一招。实际上，把整个 DSH 仓库翻透之后，你会发现它能按任务量级**切换 4 个完全不同的角色位**（细拆为 8 种实战形态，完整组合与配置见 [`02 · DSH 的四层八种实战形态`](./02-dsh-multiple-forms-for-swarm.md)）：

1. **角色 1 · 极致省上下文的单兵（先别急着拉群）**
   用 `PTC`（`run_code`）把几十次读写过滤消化在沙箱内存里，配合 `spill`（大结果自动落盘留指针）与 `compaction`（剪枝+压缩）；实在聊太久脑子发糊，再用实验包 `ralph` 每轮换全新空上下文子代理接力。
2. **角色 2 · 单机里的灵活小队长（轻协作 + 流水线）**
   - 派 1–2 个助手用 `subagent` / `subagent_fork`（可给助手指定只读 `preset` 和更便宜/更强的模型）；
   - 派 5–1000 个同构工位用 `workflow`（写 JS 脚本跑 `pipeline()`/`parallel()`，像 Stripe `Minions` 一样用确定性代码包裹概率 Agent）；
   - 3–8 人长期协作就在根会话打开 **Agent teamwork** 启用共享任务板，随时开关且**可与 `workflow` 叠用**。
3. **角色 3 · 跨产品的“元包工头”（Meta-Harness —— DSH 独有杀手锏）**
   同一套 `ctx.subagents` 接口下面，除了进程内子代理，DSH 还直接支持挂载 **5 类跨进程/外部产品 Provider**：`subagent-dsh-sdk`（独立进程完整子 Harness）、**`subagent-claude-code`**、**`subagent-codex`**、`subagent-acp`（任意 ACP Agent）以及实验包 **`subagent-oar`**。
   这意味着你可以让 DSH 当总指挥，顺手把不同厂商的真实 Coding Agent 请进来做**“多模型去相关交叉评审”**（Cursor SQLite Swarm 与 Balyasny `BAMAgent` 都反复印证这招对压低盲区和代码膨胀极有效），而且所有外援共享同一套容量池、取消机制与安全诊断契约。再叠加 `worktree`、`ssh` 三件套或 `exec-host`，还能把执行世界整体搬到独立分支或远端主机。
4. **角色 4 · 退居二线的标准发动机（嵌入企业大 Swarm / 7×24 平台）**
   面对百人并发写或高合规企业场景，DSH 提供一等非交互载体：`dsh headless --json`、TypeScript / Python SDK、ACP Server，外加 `webhook`（GitHub 事件直启会话）、`im`（飞书/QQ 多会话宿主）、`schedule` 与 `session-auto-resume`（崩溃自愈）。外层平台专心管高并发 VCS、Worktree 池、费用熔断和人工审批，DSH 专心把每一个沙箱里的 Agent 回合跑稳。

---

## 四、尾巴上的硬货：DSH 源码里最值钱的 6 条硬核设计，与 7 个绝不粉饰的真缺口

前面讲清了“怎么想、怎么选”。如果你是架构师或要亲手基于 DSH 搭多 Agent 平台，下面这两份硬货账单才是最值钱的部分（逐行源码出处与细节展开见 [`03 · 硬核源码拆解`](./03-hardcore-internals-five-subproblems.md) 与 [`04 · 工业标杆拷问与真缺口`](./04-industrial-gaps-and-selection-guide.md)）。

### 1. 源码里藏着的 6 条老手级硬核设计

1. **为什么 `agent-team` 主动砍掉了自己的“成员名录”和“团队邮箱”？**
   早期 DSH 的 Team 确实维护过 `team/member` 与 `team/message/*`（很像 Claude Code 的独立 Team 运行态）。但在 [`2026-10-29-team-task-only-projection.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/simplification/2026-10-29-team-task-only-projection.md) 中，DSH 主动做了大减法：Checkpoint 升到 v7 直接忽略历史名录和邮箱，把成员发现与消息彻底折叠回普通 `subagent` 树——**消灭两套身份源打架，让 Team 只专心守好“带 CAS `revision` 的无环任务板”这一件事**。
2. **为什么并发槽位 `maxActiveSubagents = 8` 满额时“直接报错拒绝”，绝不排队？**
   在 [`packages/subagent/subagent/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent/README.md#activation-capacity) 里写得一针见血：*父代理如果占着依赖链等子代理、子代理又在排队等槽位释放，立刻形成经典线程池死锁*。所以满槽直接报 `ACTIVATION_LIMIT_REACHED`，倒逼父代理等现有子代理收尾或复用已有成员。
3. **为了死保父子 KV Cache 命中率，DSH 怎么藏“身份和权限”？**
   - 成员身份（“你是 `reviewer`，你由 `lead` 派发”）走运行期上下文 `subagent:identity` 注入，**不改系统提示词和工具表**（[`2026-10-22-subagent-tool-owned-communication.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-10-22-subagent-tool-owned-communication.md)），让 `subagent_fork` 直接命中父代理前缀缓存；
   - `tool-agent-team` 故意给 Lead 和所有队友发**逐字相同的 `team:policy` 与四把工具 schema**，谁能重分配任务放到执行期鉴权，绝不靠改提示词区分角色。
4. **怎么防止 Agent 伪造 `.git` 指针文件骗取沙箱写权？**
   Linked Worktree 需要写共享 `.git` 目录，但工作区里的 `.git` 文件本身是 Agent 可写的！[`sandbox-policy-git`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/sandbox-policy-git/README.md) 设了 **6 条双向布局校验**（不仅顺查 `.git -> worktrees/<name> -> commondir`，还反查 `gitdir` 是否指回自己，且目标管理目录不得位于已有可写目录内），堵死借 Worktree 越狱逃逸。
5. **怎么防止同伴或恶意文件在自动审批模式下“假传圣旨”提权？**
   [`experimental/auto-review`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/auto-review/README.md) 明确划分信任源：**只有 `source.kind: 'user'` 的真实人类指令与直系父委派具备授权效力**；仓库文件、工具输出、Checkpoint 与旁路会话全当普通事实，绝不可授权高危动作；且进程内子代理锁定 `approvalPolicy: 'never'`（被拒即终局不绕过）。
6. **怎么防止进程崩溃重启后“所有中断会话同时续跑把机器再次打挂”？**
   [`session-auto-resume`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/session-auto-resume/README.md) 用 `settleMs = 60000` 区分正常重启与崩溃循环：上次进程跑满 60 秒才停 → 自动续跑；刚起就崩 → 立刻降级为弹窗人工勾选，且刻意不自动续跑子代理，把重派决策还给父会话。

### 2. 毫不粉饰的 7 个真实缺口（决定你什么时候必须“加外挂”或“换架构”）

| 序号 | 真实缺口 | 工程影响与绕行/补齐办法 |
|---|---|---|
| **1** | **无高并发 VCS，且模型侧 `tool-subagent` 无 `cwd` 入参** | 子代理默认共享父目录，`writeScopes` 只是警告不是锁且 Bash 可绕过 → 3–8 人并发写靠 `enter_worktree` 或 Host/SDK 传 `cwd`；百人并发写必须上移到外置 VCS 调度平台 |
| **2** | **无强制公共板禁私信，也缺跨成员通信权重图回放** | `ui-agent-team` 不显示消息时间线，`@` 仅插纯文本 → 单成员内部靠 `ui-trajectory` 看得很细，但跨成员复盘需靠提示词纪律或外挂日志分析 |
| **3** | **无一键内置的独立验收驱动闭环** | `ralph` 明确为 Worker 自报完成，`agent-team` 标 `completed` 不自带硬测试拦截 → 必须自己挂 `hooks-claude-code`（退出码 `2`）或写 `agent/turn-stopping` 插件 |
| **4** | **`workflow-ptc` 纯内存态，无断点日志（Journal）** | 崩溃或取消整批重跑 → 几十分钟内同轮批处理很好用，跨小时/跨天任务用外部持久队列调 DSH SDK |
| **5** | **无自动任务派单、无 `@monitor`、失败不自动释放任务所有权** | 队友失败或中断后任务会一直挂在 `in_progress` 堵住下游 → 需 Lead 显式检查并重分配，或自写巡检插件 |
| **6** | **单 Host 进程边界 + 无原生跨组织 A2A 协议** | 槽池、Team、IM 存储均为单进程所有；协议面覆盖 MCP 与 ACP，无原生 A2A → 跨组织互联需外接网关适配器 |
| **7** | **缺累计 token/费用熔断，且外部子代理无进程池** | `maxActiveSubagents` 只限并发数不限总花费；`dsh-sdk`/`claude-code`/`codex`/`acp` 每次委派冷启完整进程 → 生产规模需在外层加预算熔断 |

---

## 分篇导读（按你需要深入的深度往下翻）

| 你现在最想看什么 | 跳到这一篇 |
|---|---|
| **想彻底搞懂“多个 Agent 到底怎么一步步运转”**（4 个真实分镜剧本 + 新手必避的 5 条反直觉铁律） | [`01 · 先看懂再动手：4 个真实多 Agent 运转剧本`](./01-mental-model-and-playbooks.md) |
| **想看清 DSH 全部 4 层 8 种变身形态**（含把 Claude Code / Codex / ACP 纳编进来的 Meta-Harness 与跨主机/无头底座） | [`02 · 不止 agent-team：DSH 的四层八种实战形态`](./02-dsh-multiple-forms-for-swarm.md) |
| **想啃底层硬货源码**（五维工程子问题源码对位 + 6 条反直觉底层机制全拆） | [`03 · 硬核源码拆解：五维工程与 6 条底层不变量`](./03-hardcore-internals-five-subproblems.md) |
| **想拿 Cursor / OpenAI / Carlini / Stripe / BAMAgent 拷问 DSH**（仓内自践 + 7 大真缺口 + 四类团队落地配方） | [`04 · 工业标杆拷问：仓内自践、七大缺口与落地路线`](./04-industrial-gaps-and-selection-guide.md) |
| **想查触发背景与全部一手源码核验链接** | [`research.md`](./research.md) |
| **兄弟 FAQ 速查** | [FAQ 27 · 运行时编排选型](../27_runtime-orchestration-choice/answer.md) · [FAQ 02 · Hooks 对比](../02_hooks-vs-claude-code-codex/answer.md) · [FAQ 32 · 质量门禁边界](../32_quality-gates-limits-and-bypass/answer.md) |

> 核验状态见 [核验基线登记](../00-baseline.md)。
