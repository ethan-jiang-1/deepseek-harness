# FAQ 33 · 多 Agent 到底怎么配合干活？面对 Frontier Swarm 五维工程与 Antigravity / Claude Code 双路线，DSH 怎么看、怎么选？

## 问题背景

看一线团队分享的多 Agent 实战（Cursor 千提交/秒 Swarm、Google Antigravity、Claude Code Agent Teams、OpenAI Harness、Carlini 16-Agent 编译器、Stripe `Minions`、Balyasny `BAMAgent`），哪怕是有经验的 Agent 开发者，看完也常常一头雾水：

1. **概念太多、抓不住主线**：一会儿说“公共板禁私信”，一会儿说“本地 JSON 邮箱 + 退出码 `2` 钩子”，一会儿又说“Worktree 隔离”“六档编排谱系”——落到自己手头的任务上，**到底该不该开多 Agent？该开几个？谁管谁？**
2. **想象不出多个 Agent 怎么运转**：它们同时改一个仓库不会把代码改炸吗？一个干完了怎么叫醒另一个？闲着的时候会不会一直在烧 token？谁来确认它们不是互相敷衍“口头宣称完成”？
3. **放到 DeepSeek Harness（DSH）里更难一把看清**：DSH 里既有 `PTC`、`goal`、`ralph`，又有 `subagent`、`workflow`、`agent-team`，深挖源码还能翻出 `claude-code`/`codex`/`acp`/`oar` 外部子代理、`worktree`、`auto-review`、`hooks`、`exec-host`、`sdk`、`webhook`、`im`……**DSH 对“Swarm”到底是什么态度？这么多形态之间怎么取舍？**

## 这组文章按“先听懂人话 → 会选会用 → 尾巴吃硬货”回答五个问题

1. **先立直觉与选型（不晕头）**：用“带研发小组干活”的日常直觉讲清多 Agent 的 5 种干活方式，给出一张 60 秒决策图与场景抄作业表——先解决“我手头这个活到底选什么”。
2. **把运转过程演出来（抓得住）**：用 4 个从第 1 秒到验收的真实剧本，一步步摊开每个 Agent 什么时候干活、什么时候休眠、怎么被叫醒、怎么防改炸文件、怎么防假完成。
3. **三家路线说人话对比**：Google Antigravity、Claude Code Agent Teams 和 DSH 分别是什么脾气？DSH 的“第三条路线”赢在哪、代价又在哪？
4. **摸清 DSH 的多种变身形态**：除了 Web 里的 `agent-team` 开关，DSH 还能如何变身为单兵压缩器、跨产品“元包工头”、跨主机隔离工作台，乃至退居二线成为企业大 Swarm 的标准化引擎？
5. **尾巴上的硬核干货与真缺口**：沉入 DSH 一手源码，解剖五维工程（State / Communication / Scheduling / Isolation / Verification）背后的 6 条反直觉设计决策，并毫不粉饰地摊开 DSH 当前的 7 大真缺口与天花板。
