# 01 · 先看懂再动手：4 个真实多 Agent 运转剧本（从第 1 秒到验收）

[← 返回主回答](./answer.md)

哪怕做过很久 Agent 开发，真正要自己上手指挥多个 Agent 时，脑子里也经常是一团浆糊：
- 派出去的 Agent 到底在后台怎么跑？主 Agent 这时候是卡住干等、不停轮询，还是直接睡着了？
- 两个 Agent 同时改同一个仓库，怎么知道它们有没有互相覆盖？
- 任务板上的依赖解开了，下一个 Agent 会自己醒过来开工吗？
- 它们俩都说“改完了”，怎么防止互相敷衍、联调一跑就崩？

这一篇不讲抽象架构词，直接用 **4 个从第 1 秒演到验收的真实剧本**，把多 Agent 在 DSH 里的运转画面彻底演透。

---

## 剧本 1 · 先学会“克制”：什么时候单兵 + 清零比拉群快得多？

**场景**：要重构一个紧耦合的核心模块，前后要读 30 个文件、改完还要反复跑测试修边界条件。

**为什么别拉 4 个 Agent 建群？**
一线实证反复打脸的一件事是：**紧耦合、强串行的活，强行拆给多个 Agent 往往反而掉分**——A 改了类型签名，B 手里的上下文还是旧的，光互相发消息解释来龙去脉就烧掉一半 token。

**DSH 里的正确打开方式（两选一）**：
1. **怕读太多文件塞爆脑子 → 用 `PTC` 预设（`run_code`）**：让单个 Agent 写一小段 TypeScript 在沙箱里把 30 个文件扫一遍、过滤出真正需要改的 12 个调用点，只把精炼清单带回主对话——**零额外 LLM 上下文、零写冲突**。
2. **聊了 30 轮脑子开始变糊涂、反复在死胡同打转 → 用实验包 `ralph`**（[`tool-ralph`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/tool-ralph/README.md)）：
   - 第 1 轮子代理干完阶段目标，把代码写进工作区，交回一张最多 16 KB 的五字段交接单（状态、摘要、证据、下一步、阻塞点）就销毁；
   - 第 2 轮起一个**完全空白的全新子代理**，不继承上一轮弯弯绕绕的试错废话，只读“不变的目标 + 磁盘上的真实代码 + 上一轮交接单”继续往前推。
   - **唯一要记住的坑**：`ralph` 不会替你跑外部独立裁判——某轮子代理自己上报 `complete` 就停了，所以一定要把“跑过某条确定性测试命令并贴出结果”写进目标要求里。

---

## 剧本 2 · 性价比最高的多 Agent：“主线自己写 + 后台助手查 + 外部大牌审”

**场景**：你正在改一个棘手的鉴权逻辑，同时想搞清另一个目录的历史兼容逻辑，改完后还想找个没看过你思考过程的“陌生人”挑刺。

**从第 1 秒到收尾，画面是这样的**：

1. **T0（并行发起，不阻塞）**：主 Agent（名字叫 `lead`）在同一条回复里同时派出两个后台助手：`subagent(name: "investigator", preset: "read-only")` 去摸清旧逻辑，自己继续改手头能先动的代码。调用立刻返回 `started subagent investigator`，**不会卡死主线**。
2. **T1（零输出休眠，严禁 `sleep` 轮询）**：主 Agent 把手头能做的做完了，只剩等 `investigator` 的结果。此时它**直接结束当前回合（turn）**——注意，DSH 在 [`tool-subagent`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/tool-subagent/src/index.ts#L225) 的提示词里明文写死了“严禁 `sleep` 或轮询，直接结束本轮”。主 Agent 睡着期间**消耗 0 个输出 token**。
3. **T2（自动唤醒）**：`investigator` 读完十几个文件（这些脏噪音全留在它自己的短命上下文里，**绝不污染主会话**），结算退出。DSH 管理器把它的最终结论包成一条带 `SubagentSettledMessageSource` 标记的结算通知，投进主 Agent 的 inbox，**自动叫醒主 Agent 开新回合**。
4. **T3（异构交叉评审——DSH 的独门招）**：主 Agent 写完代码并跑过单测后，如果 Profile 里挂载了 [`subagent-claude-code`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-claude-code/README.md) 或 [`subagent-codex`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/subagent/subagent-codex/README.md)，它可以顺手派一条只读评审任务给另一个厂商的真实 Coding Agent（独立进程、干净视角、零偏见），让对方只看 `git diff` 找漏洞，拿到反馈修完收工。

> **为什么这招最稳？** 写代码的人始终只有 1 个（彻底消除并发写冲突），查资料和挑刺的人全是只读且独立上下文（既省主会话 token，又能打破单模型盲区）。

---

## 剧本 3 · 工厂流水线：40 个模块批量审计与汇总（`workflow`）

**场景**：仓库里有 40 个包，每个包都要做两步：① 扫一遍有没有违规调用；② 针对扫出问题的包生成结构化修复建议，最后合并成一份总清单。

**如果傻傻地拉群建 40 人 Team 会怎样？** 上下文和消息立刻爆炸，而且单树活跃上限默认只有 8 槽。

**用 `workflow` 沙箱 JS 脚本的真实运转过程**：

1. **脚本接管控制权**：主 Agent 调一次 `workflow` 工具，交出一段 JS 代码。DSH 在受限 Node 沙箱里启动这段脚本，主会话本身只看到一个折叠的 `workflow-run` 阶段进度卡，**40 个工人的中间过程零泄露进主对话**。
2. **用 `pipeline()` 消除木桶短板**：
   - 如果用两次 `parallel()`，第 1 批 39 个包 10 秒就扫完了，全得干等第 40 个大包跑满 3 分钟，才能一起进第 2 步；
   - 换成 **`pipeline(packages, stage1Scan, stage2Suggest)`**，每个包跑完第 1 步立刻进入第 2 步，**没有跨阶段屏障**，整条流水线像工厂传送带一样满载流动。
3. **工人互不聊天 + 结构化封口**：每个工位通过 `agent({ prompt, outputSchema })` 派出，只认剧本发给它的输入，**彼此完全看不见对方**；拿到符合 JSON Schema 的结构化结果后立即封口关闭输入，避免多嘴。
4. **容错清晰**：假设有 2 个包因为模型超时失败了，`pipeline()` 只把那 2 项折成 `null`，其余 38 个结果照常汇总；但如果你的脚本写错了参数名、或者触碰到 `maxTotalAgents = 1000` 熔断上限，引擎抛出 `fatal` 错误立刻中断全盘，绝不默默吞错。

---

## 剧本 4 · 3 人敏捷小队协同改前后端 + 联调验收（`agent-team` + `worktree` + Hook）

这是大家最容易抓不住、也最容易踩坑的场景。看下面这张真实时序图，一步步走完：

![3 人协作小队真实运转时序：任务板、休眠唤醒、Worktree 隔离与退出码 2 硬验收](./figures/multi-agent-lifecycle-playbook.svg)

1. **T0 · 开团队开关 & 建看板**：在根会话菜单开启 **Agent teamwork**（无头/SDK 则配 `defaultEnabled: true`）。`lead` 用 `team_task_create` 建 3 张任务卡：
   - `task-1`：改后端 API（`writeScopes: ["packages/api/"]`）
   - `task-2`：改前端调用（`blockedBy: ["task-1"]`，`writeScopes: ["packages/web/"]`）
   - `task-3`：跑端到端联调测试（`blockedBy: ["task-1", "task-2"]`）
   然后派生 `backend` 和 `frontend` 两个具名子代理（如果同时要改代码，提前安装启用了 [`worktree`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/worktrees.md) + `sandbox-policy-git`，要求它们各自先调 `enter_worktree` 进入独立分支目录，把写沙箱根物理隔开）。
2. **T1 · 领任务与并行干活**：`backend` 调 `team_task_update(claim, expectedRevision: 1)` 抢下 `task-1` 开干。注意 `expectedRevision` 是乐观锁（CAS），要是两个队友同时抢同一张卡，后到的立刻报 `TEAM_TASK_STALE_REVISION`，不会默默互相覆写。此时 `frontend` 因为 `task-2` 被阻塞，直接结束回合进入**零输出休眠**（甚至可以冷退出释放内存）。
3. **T2 · 最关键的反直觉停顿点！**：`backend` 改完后端并把 `task-1` 标为 `completed`。此时 `task-2` 在看板上的 `ready` 字段变成了 `true`——**但千万注意：DSH 刻意不会在此时自动叫醒 `frontend`！** 如果谁也不说话，`frontend` 会一直睡下去。
4. **T3 · 显式发消息叫醒（支持冷恢复）**：`backend`（或 `lead`）调 `send_message({ agent: "frontend", message: "task-1 已完成，新字段是 xxx，请认领 task-2 开工" })`。
   - 如果 `frontend` 正在干别的活，这条消息作为 **Steer** 插进它下一步；
   - 如果 `frontend` 正睡着，它立刻被叫醒开新回合；
   - 哪怕 `frontend` 早就冷退出了，DSH 管理器也会在活体 Root 下把它**冷恢复**出来（只要 8 槽池还有空位）。
5. **T4 · 确定性硬门禁拦住“口头完成”**：`frontend` 改完代码，准备把 `task-2` 标完成或结束回合。如果仓库挂了 [`hooks-claude-code`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/experimental/hooks-claude-code/README.md)（或自写的 `agent/turn-stopping` 插件），脚本会自动跑一轮类型检查/联调测试——一旦测试挂了返回**退出码 `2`**，DSH 直接硬阻断放行，把 `stderr` 报错原样拍回给 `frontend` 继续修，直到真过测才放行。
6. **T5 · 集成与收尾**：`lead` 汇总各分支（若用了 worktree 则合并分支并跑全量回归测试），确认无误后再给人类交出最终答案。

---

## 贴在屏幕边：操控多 Agent 最易踩爆的 5 条反直觉铁律

把这 5 句话背下来，你能避开 80% 的多 Agent 翻车现场：

| 反直觉铁律 | 脑子里容易有的错觉 | DSH 里的真实行为 |
|---|---|---|
| **1. 发完 `send_message` ≠ 等到回复** | “我给队友发消息问个问题，这把工具返回应该带着对方回答吧？” | **错！** `send_message` 成功只代表“信塞进对方信箱了”（返回 `messageId`）。想等回复，请直接结束回合等对方发信叫醒你（或在脚本里用 `wait_agent`）。 |
| **2. 任务解锁 ≠ 自动拉人开工** | “`task-1` 完成了，`blockedBy` 解开了，负责 `task-2` 的队友应该会自动开始干吧？” | **错！** 任务板更新绝不唤醒任何 Agent（刻意防改计划时误拉人空烧钱）。必须显式调 `send_message` 喊人。 |
| **3. 千万别写 `sleep` 或死循环问进度** | “子代理在后台跑着，我 `sleep 10` 再 `list_agents` 看一眼好不好？” | **错！** 忙等既白烧模型步数又拖慢响应。只剩等待时直接结束本轮 turn，子代理结算或队友来信会自动触发新一轮。 |
| **4. `writeScopes` 不是文件锁** | “我在任务里写了 `writeScopes: ['src/a']`，别人应该改不了我的文件吧？” | **错！** `writeScopes` 只是重叠警告标签；只要共享目录，Bash、格式化器和外部脚本照样能覆写。真要并发写代码，必须靠 `enter_worktree` 或不同 `cwd` 物理隔开。 |
| **5. “跑完了 / 标 `completed`” ≠ “做对了”** | “子代理返回 `completed`、任务板全绿、或者 `ralph` 报告完成，就可以交差了吧？” | **错！** 这些只代表流程走到了终点，不代表业务正确。验收必须靠外部测试命令、退出码 `2` Hook 或独立的只读/异构审查者核实。 |

> 核验状态见 [核验基线登记](../00-baseline.md)。
