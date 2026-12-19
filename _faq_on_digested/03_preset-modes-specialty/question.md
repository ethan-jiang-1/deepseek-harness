# FAQ 03 · 五个内置模式（Standard / Chat / PTC / Minimal / Creator）各自特殊在哪？

## 背景与困惑

在 Web 与 Desktop 界面新建任务时，模式选择器里有五个内置选项（按声明顺序 `order 1..5`）：**Standard（标准模式）**、**Chat（简洁聊天）**、**PTC 模式**、**Minimal（极简模式）**与 **Creator（创造模式）**。

表面上看它们只是下拉框里的五个选项，但实际表现差别极大：Chat 用白名单把工具面硬锁在联网搜索与网页抓取上、连日常工作目录提醒都省掉；PTC 连“模型怎么调用工具”都从逐个发 JSON 请求变成了写一段 TypeScript 代码批量执行；Minimal 把长篇系统提示词和仓库 `AGENTS.md` 全清掉了；Creator 甚至能让 Agent 反过来给 DSH 自己写插件、装插件、造新模式。

围绕这些内置模式，有几个最实际的工程疑问：

1. **为什么不用写几套 Agent 循环？** 底层不改一行核心调度代码，只靠五份几十行的 `*.patch.yml` 补丁，是怎么在同一进程里拼出五种截然不同的工作方式、而且不同会话之间还不串台的？
2. **平时干活到底该选哪一个？** 默认的 Standard 冷启动给了哪些常规工具、又按需披露或刻意挡住了哪些能力？什么时候用轻量的 Chat，什么时候切到 PTC 真能省往返和上下文？
3. **Minimal 砍掉了什么，又保留了什么？** 把系统提示词压成一句话、工具收窄到持久终端和读图之后，隐藏在代码循环里的权限沙箱与长任务的上下文压缩还在不在？
4. **Creator 靠什么让 Agent 安全地扩展 DSH 自身？** 它怎么配合只读探查工具 `cordis_inspect`、`plugin_manager` / `plugin_market` 动态条件开关与内置技能 `dsh-doc`、`dsh-upgrade-plugin` 跑通闭环？此外，`preset` 与 `profile`、`minimal` 与 `sdk-minimal`、`Creator` 与 `cordis` 这些容易看串的名字各指什么？

---

直接看完整结论与对比总表，请进 [`answer.md`](./answer.md)。
