# 用户提问通道与阻塞式超时

> **为什么单独有这一页**：工具执行前的一次性权限门禁（`ctx.approval`）只产出「放行 / 拒绝 / 取消 / 不可用」四元裁决，无法承载多选问答、自由文本、计划审阅或带持久化选项的 Computer Use 授权；而如果把「到期必须拒绝的阻塞审批」与「超时后允许模型继续工作、用户稍后补答的前景提问」混进同一条计时器，浏览器休眠或断连就会让无人值守的审批无限悬挂，甚至把高危审批暴露给共享会话的只读观者。本页讲清 `ctx.userQuestions` 为何独立于 `ctx.approval`、如何以 `assertLiveRoot` 拦截受委派子代理、以及 Host 独占的阻塞超时（`QuestionDeadline`）与 Client 接手的前景计时（`TimedQuestionWait`）两条生命周期如何隔离运作。
>
> 源码核验入口：`docs/subsystems/user-questions.md`、`packages/interaction/user-questions/src/index.ts`、`packages/interaction/user-questions/src/question-deadline.ts`、`packages/interaction/user-questions/src/timed-wait.ts`、`packages/interaction/user-questions/src/projection.ts`、`packages/interaction/user-questions/src/types.ts`、`packages/interaction/tool-ask-user/src/index.ts`、`packages/interaction/tool-ask-user/src/timed.ts`、`packages/client/ui-user-questions/src/client/index.ts`、`packages/computer-use/cua/src/config.ts`、`packages/sdk/server/src/user-questions.ts` 与 `.agents/notes/implemented/feature/2026-12-15-blocking-question-deadlines.md`。

本篇与相邻机制的分工：工具管道 `pre-execute` 钩子、`ctx.approval` 审计事件与 `tools/execute` 工具调用超时归 [`02-tool-pipeline-approval-and-timeouts.md`](./02-tool-pipeline-approval-and-timeouts.md)；本页聚焦 `ctx.userQuestions` 能力缝、意图呈现、耐久投影与两类问答超时。

![用户提问入口守门、阻塞超时与前景计时等待](./figures/user-questions-timeout.svg)

## 为什么 `ctx.userQuestions` 独立于 `ctx.approval`

两套交互缝服务于本质不同的决策模型，不共享事件名、载荷词汇或策略投影：

| 维度 | `ctx.approval`（`@deepseek-ai/dsh-user-approval`） | `ctx.userQuestions`（`@deepseek-ai/dsh-user-questions`） |
|---|---|---|
| 核心职责 | 工具管道 `pre-execute` 与沙箱提权的**一次性权限门禁** | 面向人类的**结构化选择、自由文本与富呈现决策通道** |
| 事件与分发 | `approval/request` waterfall | `user-questions/request` Agent-scoped waterfall |
| 响应词汇 | 闭集结果（`allowed-once` / 拒绝 / `cancelled` / `unavailable`），无工具参数与选项列表 | 批量 `AskUserQuestionItem`（选项、多选、`detail`、`intent`）→ `AskUserQuestionAnswer`（`selected` + 可选 `custom`） |
| 策略与持久状态 | 私有 host-only `approvalState` 投影（`ask` / `never` 策略）+ log-only `approval/asked`、`approval/decided` 审计；仅允许在 open turn 内发起 | 公开 `userQuestions` Session 投影（仅追踪计时 `ask_user_question` 调用的 `open` / `continued` / `settled` 状态）；不写独立问答状态文件 |
| 典型调用方 | 工具管道 `ask` 决策、沙箱 bash 提权重试 | `ask_user_question`（`@deepseek-ai/dsh-tool-ask-user`）、`exit_plan_mode`（`@deepseek-ai/dsh-plan-mode`）、CUA 应用与系统输入授权（`@deepseek-ai/dsh-cua`） |

### 呈现意图（`AskUserQuestionIntent`）与协议解耦

`ctx.userQuestions` 允许调用方在问题项上声明 `intent: AskUserQuestionIntent`，让能识别该标签的 UI 切换为专用卡片，但**意图只改变呈现，绝不改变回答协议**——不支持该标签的 UI 仍可按通用选项列表呈现，返回值一律是调用方原有的选项 `label`，授权判定与持久化归调用方自管。`UserQuestionService.ask()` 在分发前强制执行不变量校验，违规即抛 `UserQuestionError`（`BAD_INTENT`）：

- **通用模型提问（无 `intent`）**：由 `@deepseek-ai/dsh-tool-ask-user` 发起，支持多题批次、单选或多选、`custom` 自由文本（单选时替换 `selected`，多选时可叠加）以及显式跳过（`{ id, selected: [] }` 且无 `custom`）。
- **计划审阅（`intent.kind === 'plan-review'`）**：由 `@deepseek-ai/dsh-plan-mode` 的 `exit_plan_mode` 发起；`ask()` 要求必填 `detail`（待审 Markdown 计划正文）且 `intent.approve` 必须命中该题选项之一，可选附带 `callId` 用于在侧边栏回溯历史计划。Web 端渲染为紧凑审阅卡，「同意执行」回传 `approve` 标签，「要求修改」以 `ASK_CANCELLED` 结束等待并调用 `exec.concludeTurn()` 把输入框交还用户。
- **固定权限审批（`intent.kind === 'approval'`）**：由 `@deepseek-ai/dsh-cua` 的应用访问（`cua-app-access`）与系统输入（`cua-system-input`）授权发起；`ask()` 强制校验**单题批次**（`questions.length === 1`）、**必填 `detail`**、**禁止 `multiSelect`**、**禁止携带 `wait`**，且 `approve`、`reject` 与可选成对持久化动作 `remember: { approve, reject }` 必须互异并与 `options` 逐一精确覆盖（无额外选项、不接受自由文本授权）。`subject`（应用名与图标）仅供人类识别，绝不作为授权身份；`display` 提供本地化文案而保留英文 `label` 作协议值。

### 耐久 `userQuestions` 投影与 LiveShare 权限隔离

`packages/interaction/user-questions/src/projection.ts` 注册了 `userQuestionProjectionDefinition`（`key: 'userQuestions'`，`stateVersion: 2`），从既有 Session 日志事件纯函数折叠出 `UserQuestionProjectionView = { active, settled }`，**不额外持久化倒计时、焦点或接手状态**：

1. **只跟踪计时工具声明**：折叠器读取每个 `request/header` 的工具表，仅当存在带 `timeout` 参数（`TIMED_WAIT_PARAMETER`）的 `ask_user_question` schema 时将 `timed` 置真（`isTimedAskUserQuestionSchema`）。传统阻塞版 `ask_user_question`、`plan-review` 与 CUA `approval` 永远不进入投影。
2. **状态迁移**：计时 schema 下的原生 `tool/call` 将调用加入 `active`（`state: 'open'`）；`tool/result` 若含 `{ pending: true }` 载荷或 Session 恢复修复写入的合成错误 `TOOL_OUTCOME_UNKNOWN` 则转为 `continued`，若含有效回答批次则迁入 `settled`，其余错误直接移除；`run_code` 内的 PTC 子调用在 `tool/ptc-dispatch` 落盘且结果为 pending 时以 `subCallId` 直接进入 `active`（`continued`）。
3. **迟到回复关闭投影**：当迟到回答作为 `user/message`（`source.kind === 'user-question-reply'`）被 Agent 正式接纳时，折叠器从正文解析答案批次并把该调用迁入 `settled`（若正文无法解析则以空数组 `answers: []` 结案）。队列中尚未接纳的消息若被丢弃，不会关闭投影。

**为什么 `approval` 与 `plan-review` 绝对不能进入投影（Watchpoint W2）**：在 `@deepseek-ai/dsh-experimental-liveshare` 的 `packages/experimental/liveshare/src/endpoint-classification.ts` 中，`userQuestions/answer` 与 `userQuestions/attachWait` 归类为 `reader-session-read`（共享会话观者可调用），而 `userQuestions/watchTimeout` 与 `userQuestions/holdTimeout` 严格限定为 `owner-only`。`answer()` 直接把投影的 `continued` 列表当作授权边界——正是因为 `approval` 与 `plan-review` 只能走无 `wait` 的阻塞 `ask()`、永不产生 `pending` 结果、永不入 `userQuestions` 投影，共享观者才无法越权代答审批。

### 为什么拒绝受委派子代理：`assertLiveRoot` 与 `DELEGATED_CALLER`

当请求传入 `agent` 时，`UserQuestionService.assertLiveRoot(agent)`（`packages/interaction/user-questions/src/index.ts`）执行两道守门（**Watchpoint W1**）：

1. **精确活体校验**：核对 `ctx.get('agents')?.get(agent.id) === agent`，否则抛 `CALLER_NOT_LIVE`，防止已销毁或伪造的 Agent 引用触达人机通道。
2. **拒绝受委派子代理**：若 `agent.session.header.origin === 'subagent'`，直接抛 `DELEGATED_CALLER`，阻止后台或嵌套子代理抢占主会话的输入框（composer seat），并引导子代理把未决问题或决策写进最终结果（在 CUA 应用授权中，`packages/computer-use/cua/src/application-access.ts` 会捕获 `DELEGATED_CALLER` 并转为 `APP_APPROVAL_UNAVAILABLE`，提示子代理用 `send_message` 请求根 Agent 为共享会话完成授权）。

**负向边界（什么不被拒绝）**：判据是运行时会话来源 `origin === 'subagent'`，**不是**耐久谱系字段 `parentSession`。由普通对话分叉出的历史会话虽然保留 `parentSession` 元数据，但作为独立根会话运行时仍可正常向用户提问。此外，不带 `agent` 的编程式 `ask()` 跳过 `assertLiveRoot`，只派发给未绑定作用域的本地 waterfall 监听器（若无人承接同样以 `NO_PROVIDER` 失败）。

## 阻塞超时 `ask({ timeoutMs })` 与前景计时 `askTimed()` 的分离

`.agents/notes/implemented/feature/2026-12-15-blocking-question-deadlines.md` 确立了核心设计决策：Host 维护**两套独立计时器**——阻塞截止期 `QuestionDeadline`（`question-deadline.ts`）与前景等待 `TimedQuestionWait`（`timed-wait.ts`）——而不把两者揉成一个带策略开关的计时器。原因在于语义互相冲突：前景提问需要「有 Client 接手即暂停 Host 计时、全部断连即恢复原 deadline、超窗后仍允许迟到作答」；而阻塞审批绝不允许因 Client 断连或标签挂起被无限拖延，且一旦过期必须彻底拒收晚到回答。

| 对比项 | 阻塞超时 `ask({ timeoutMs })`（`QuestionDeadline`） | 前景计时 `askTimed()`（`TimedQuestionWait`） |
|---|---|---|
| 类型与线格式互斥 | 载荷携带 `timeout: { id: QuestionTimeoutId }`，静态类型禁止 `wait` | 载荷携带 `wait: { callId: ToolCallId, timed: true }`，静态类型禁止 `timeout` |
| 计时裁决权 | **Host 独占**；Client 仅只读展示倒计时，永远不能本地判定超时 | **双时钟分工**：无接手者时 Host 按原 `deadline` 计时；有 Client 接手后 Host 停表，由 Client 本地倒计时并可在归零时以 `ASK_TIMED_OUT` 结算 |
| Client RPC 与权限 | `watchTimeout`（stream，`owner-only`）与 `holdTimeout`（`owner-only`） | `attachWait`（stream，`reader-session-read`）与 `answer`（`reader-session-read`） |
| 观察 / 断连影响 | 打开或断开 `watchTimeout` **不暂停** Host 计时器 | 打开 `attachWait` 暂停 Host 计时；**最后一条**接手流断开后 Host 立即按原 `deadline` 恢复计时 |
| 暂停语义 | `holdTimeout` 在 Host 确认后对**所有标签页永久取消超时**，仍待显式作答 | 聚焦暂停未编辑卡片的本地倒计时（失焦恢复）；首次编辑或点击 `Take time` 仅把**本浏览器**转为无限等待 |
| 到期结算 | Host 中止 `deadline.signal`，`ask()` 抛 `ASK_TIMED_OUT`（外层 Turn 不中断），彻底关闭该请求 | `askTimed()` 捕获 `ASK_TIMED_OUT` 并返回 `{ pending: true, callId }`（外层 Turn 不中断），调用转为 `continued` |
| 缺少回答器（`NO_PROVIDER`） | **立即**抛出 `NO_PROVIDER` | 挂起等待 `wait.done`，到原 `deadline` 后返回 `{ pending: true, callId }` |
| 进入 `userQuestions` 投影 | **永不进入**；到期不记录拒绝授权 | 进入投影（`open` → `continued` → `settled`），支持重启后迟到补答 |

### Host 独占的阻塞超时裁决机制

在 `packages/interaction/user-questions/src/index.ts` 与 `packages/interaction/user-questions/src/question-deadline.ts` 中，阻塞超时遵循五条严格机制：

1. **合法范围与句柄签发**：`validateTimeout(timeoutMs)` 要求安全整数且落在 `1..2_147_483_647` ms（32 位有符号平台定时器上限），越界抛 `BAD_TIMEOUT`。校验通过后 Host 生成品牌化 `QuestionTimeoutId`，登记 `this.deadlines.set(id, { agent, deadline })`，将调用方 `signal` 与 `deadline.signal` 合成 `AbortSignal.any(...)` 后派发带 `timeout: { id }` 的事件。
2. **Host 过期竞态守卫（Watchpoint W3）**：
   - `QuestionDeadline.checkExpiry()` 直接比对 `!this.held.signal.aborted && Date.now() >= this.expiresAt`，即便 Node.js 事件循环阻塞导致 `setTimeout` 回调晚触发，也能立即关闭 `closed` 信号。
   - `hold()` 与 `watch()` 入口**先调 `checkExpiry()`**；已过期请求返回 `false` 或空流，绝不允许事后补 hold。
   - `ask()` 用 `Promise.race([cancelled, this.dispatch(...)])` 竞争取消与回答，但**即使 `dispatch` 先返回**（例如某个回答器忽略了 `signal`，或在过期瞬间并发结算），`ask()` 仍在返回前补跑 `deadline.checkExpiry()` 与 `signal.throwIfAborted()`，堵死过期后晚到回答与双结算。`catch` 分支严格区分 `signal.reason === expired`（抛 `ASK_TIMED_OUT`）与调用方取消（抛 `ASK_ABORTED`），确保超窗只拒绝本次提问而不杀掉外层 Turn。
3. **交互触发永久 Hold 确认**：Web 端 `watchTimeout()`（`packages/client/ui-user-questions/src/client/index.ts`）监听到三种明确的人类在场信号时调用 `ctx.remote.userQuestions.holdTimeout(sessionId, id)`：主视图从非当前会话切换至该会话（`retainedBy.mainView` 由 `0` 变正）、鼠标在卡片内移动（`onMouseMove`）、或卡片内获焦/按键（`onFocusCapture` / `onKeyDownCapture`，见 `ApprovalCard.tsx` 与 `FirstUseNotice.tsx`）。Host 校验 `assertLiveRoot(agent)` 与 `entry?.agent === agent` 后执行 `deadline.hold()`（清除定时器并中止 `this.held` 信号），随后所有正在 `watchTimeout` 的标签页以及之后重连的标签页都会收到 `{ held: true }` 帧并清除自动拒绝倒计时。Hold 只停表，绝不授予许可。
4. **流断开后的倒计时保留（Watchpoint W4）**：若 `watchTimeout` 远端流在 `!signal.aborted` 时异常抛错，Client **不立即退出 `try/finally` 清空倒计时**。因为 Host 侧未 hold 的 `expiresAt` 不会漂移，Client 保留已推算的本地展示倒计时和 `hold()` 回调，挂起等待 `ended.promise`：一旦用户手势触发的本端 `holdTimeout` 返回 `{ ok: true, value: true }`，通过 `confirmHold()` 结束等待并清除倒计时；若 `holdTimeout` 失败，则复位 `holding = false` 允许下一次交互重试；若整条提问因到期或作答中止，则由 `signal` 中止触发清理。
5. **本地归零绝不越权结算**：阻塞倒计时 `tick` 到达 `remainingMs === 0` 时仅调用 `clearInterval(timer)` 停止界面刷新，绝不向 waterfall 注入拒绝——唯有 Host 终止请求才决定最终的 `ASK_TIMED_OUT`。

### 前景计时 `askTimed()` 与迟到回复回流

与阻塞超时相对，`askTimed(request, callId, timeoutMs)` 用于「超时后可释放模型继续做独立工作，但问题仍保持可答」的场景：

- **`attachWait` 接手与双时钟**：`TimedQuestionWait`（`packages/interaction/user-questions/src/timed-wait.ts`）保存原始 `deadline` 与活跃接手集合 `claims`。无接手者时 Host 启动定时器；Client 收到 `wait: { callId, timed: true }` 后先打开 `attachWait` 业务流，Host 暂停自身定时器并推送一帧 `{ remainingMs }`，Client 据此在本地时钟倒计时（未编辑时聚焦暂停、失焦续算；首次编辑或 `Take time` 转为本地无限等；卡片隐藏不释放接手）。本地归零时 `PendingQuestion.timeout()` 以 `ASK_TIMED_OUT` 拒绝 waterfall，`askTimed()` 将其转译为 `{ pending: true, callId }`。若所有接手流断开，Host 在 `release()` 中立即恢复原 `deadline` 计时。
- **缺回答器不立刻报错**：与阻塞 `ask()` 不同，`askTimed()` 捕获 `NO_PROVIDER` 后并不外抛，而是等待 `wait.done` 直至原 `deadline` 到期再返回 `{ pending: true, callId }`，让离线或暂未连入的会话仍能把问题保留在日志中。
- **迟到回复经 `answer()` 注入 Inbox**：调用转为 `continued` 后（无截止期），Client 改经 `ctx.remote.userQuestions.answer(agent, callId, answer)` 提交答案。Host 核对活体根 Agent、确认 `callId` 处于投影 `continued` 集合、拒绝已有排队回复的重复提交（`REPLY_QUEUED`，同时检查进程内 `queuedReplies` 与 `agent.inbox.nextTurn` / `nextStep` 以防重启竞态）、校验每题恰好作答一次（否则 `BAD_ANSWER`），最后调用 `agent.steer()` 注入 `source: { kind: 'user-question-reply', callId, outcome: 'answered' }` 且正文含 `kind: 'answer_to_pending_question'` JSON 的 `user/message`。若原会话已关闭，Remote 层先恢复其根 Agent 再入队开启新 Turn。
- **关闭面板与无限期卡片键控**：`tool-ask-user` 在 `mode: 'timed'` 且 `timeout: -1` 时调用 `ask({ ...request, wait: { callId } })`（不设 `timed: true`），保持无限阻塞等待但仍按 `callId` 键控卡片。任何携带 `callId` 的卡片点击关闭仅执行 `hide()` 撤离输入框席位、保留待答请求并可由聊天区 `ask_user_question` 工具行重新唤出；只有不带 `callId` 的旧式阻塞请求关闭时才以 `ASK_CANCELLED` 拒绝整个等待。

## 多形态承载面行为

### Web 与 Desktop（CUA `approvalTimeoutMs` 与 `tool-ask-user`）

- **CUA 30 秒阻塞审批超时**：`CuaConfigFields.approvalTimeoutMs`（`packages/computer-use/cua/src/config.ts`）默认 `30_000` ms，支持配置其他正整数（至 `2 ** 31 - 1`）或设为 `false` 禁用超时。关键门控在于 `resolveApprovalTimeoutMs()`（`packages/computer-use/cua/src/index.ts`）：仅当 `approvalTimeoutMs !== false` 且上下文存在 `cuaInputPreference`（即挂载了 `ui-cua` 的 Web / Desktop profile，`packages/bundle/web-app/cua.patch.yml`）时才启用超时；未挂载 `ui-cua` 的组合一律视为 `undefined`（无限等待），避免没有倒计时 UI 与 hold 能力的宿主发生「看不见的超时」。
- **三类 CUA 阻塞提示的超时语义**：
  - **应用访问审批**（`application-access.ts`，`id: 'cua-app-access'`）：`ApplicationApproval.tsx` 复用 `ApprovalCard.tsx` 在「拒绝」按钮显示倒计时；到期后 `ASK_TIMED_OUT` 映射为 `NativeError('APP_ACCESS_TIMED_OUT')`，不保存也不缓存拒绝记录。
  - **系统输入审批**（`system-input.ts`，`id: 'cua-system-input'`）：同用「拒绝」按钮倒计时；到期清除会话 `asking` 态并映射为 `NativeError('SYSTEM_INPUT_APPROVAL_TIMED_OUT')`。
  - **一次性首次使用提示**（`application-access.ts` 的 `confirmFirstUse`、`FirstUseNotice.tsx`）：倒计时显示在「知道了」按钮上；到期静默关闭且**不保存** `firstUseDismissed`，下次选择应用再次提示；若用户手动关闭该提示，同次调用随后的应用访问审批获传 `attended = true` 从而不再设超时。
- **`tool-ask-user` 默认与选配**：随仓 Web 与 SDK preset 均默认加载 `mode: 'legacy'`（阻塞 schema，不进 `userQuestions` 投影）；在活跃 preset 的 `tool-ask-user` 插件行显式配置 `mode: timed`（默认 `timeout: 120` 秒，单次可传 `-1` 退回无限等待）后才暴露带 `timeout` 参数的计时 schema。

### SDK 协议桥（`user-question/ask` 与 `user-question.cancelled`）

- **能力声明与作用域归属**：SDK 宿主在 `initialize` 握手中声明 `capabilities.userQuestions: true`（TypeScript `@deepseek-ai/dsh-sdk-client` 配置 `onUserQuestion`，Python `deepseek_harness.client` 配置 `on_user_question`）后，激活 `SdkUserQuestionBridge`（`packages/sdk/server/src/user-questions.ts`）。桥接器仅承接该 SDK server 拥有的确切根 Agent；未声明能力或外部 Agent 的请求经 `next()` 委派给原有进程内回答方。
- **线协议与强校验**：服务端把 `user-questions/request` 转为 server→client JSON-RPC 请求 `user-question/ask`，携带 `{ requestId, sessionId, questions }`（完整保留 `id`、`options`、`detail` 与 `intent`，无需 GUI）。`parseHostAnswer()` 严格校验宿主返回值：合法 `{ answers }` 须覆盖每个 `question.id` 恰好一次，显式关闭须返回单字段 `{ cancelled: true }`（映射为 `ASK_CANCELLED`，绝不视为批准或运行时取消）；畸形载荷抛 `BAD_ANSWER`，宿主或传输错误抛 `PROVIDER_ERROR`。
- **取消联动**：无论是 Turn 取消、Host 阻塞超时还是 `SdkUserQuestionBridge.close()` 关闭服务端，只要合成 `signal` 中止，服务端立即发送 `user-question.cancelled`（`{ requestId, sessionId }`）通知并放弃待决 RPC、忽略晚到响应；TS 客户端据此中止每请求 `AbortController`，Python 客户端据此触发每请求 `threading.Event`。

### Headless 与无 GUI 组合（Fail-Closed）

- `@deepseek-ai/dsh-base` 挂载 `@deepseek-ai/dsh-user-questions`，但 `@deepseek-ai/dsh-headless`（`packages/bundle/headless/cordis.patch.yml`）不挂载 Web UI、TUI 或 SDK 回答器。
- 在无人类回答器的组合中，任何阻塞式 `ask()`（包括默认 `ask_user_question`、`plan-review` 与 CUA 审批）触底 `noAnswerer` 立即以 `NO_PROVIDER` **失败关闭**；有限时长的 `askTimed()` 则在无人接手窗口期满后返回 `{ pending: true, callId }`，把未答问题留存到 Session 日志中供后续交互恢复。
- 面向独立 MCP 宿主的 `@deepseek-ai/dsh-cua-mcp`（`packages/computer-use/cua-mcp/src/consent.ts`）另在连接级安装 `createConsentAnswerer`：在 `elicit` 模式下把提问转成 MCP form elicitation（缺少能力即报错失败），仅在显式配置 `allow` 模式时自动批准 `intent.kind === 'approval'` 请求。

## 诊断与症状导航

| 症状 | 核对位置与诊断路径 |
|---|---|
| 子 Agent 调用 `ask_user_question` 或 CUA 授权失败，报 `DELEGATED_CALLER` / `APP_APPROVAL_UNAVAILABLE` | 核对 `agent.session.header.origin === 'subagent'`（Watchpoint W1）：子代理不得直连人类输入框，应在结果或 `send_message` 中请根 Agent 发起提问/授权 |
| 历史分叉会话能否向用户提问？ | 可以：`assertLiveRoot` 只按 `origin === 'subagent'` 拒问，不按 `parentSession` 拒问 |
| CUA 审批在非 Web/Desktop 组合没有 30 秒倒计时，而是无限等待 | 查 `resolveApprovalTimeoutMs`（`packages/computer-use/cua/src/index.ts`）：缺少 `ui-cua`（`cuaInputPreference`）或配置了 `approvalTimeoutMs: false` 时有意关闭阻塞超时 |
| 鼠标移入审批卡后倒计时仍在走，或偶发 `watchTimeout` 断流 | 核对 `watchTimeout` 异常保留逻辑（Watchpoint W4）：流断开时不自动清除本地倒计时，需等待本端 `holdTimeout` RPC 返回 `{ ok: true, value: true }`；失败会自动释放锁供下次交互重试 |
| 审批到期瞬间用户点下「允许」，结果仍报 `ASK_TIMED_OUT` | 符合设计（Watchpoint W3）：`ask()` 在 `Promise.race` 后仍复查 `deadline.checkExpiry()` 与 `signal.throwIfAborted()`，严禁过期审批被晚答放行 |
| LiveShare 观者能否代答 CUA 审批或计划评审？ | 不能（Watchpoint W2）：`watchTimeout`/`holdTimeout` 为 `owner-only`；`approval`/`plan-review` 不带 `wait` 且不进入 `userQuestions` 投影，`answer()` 返回 `false` |
| 计时 `ask_user_question` 重复提交报 `REPLY_QUEUED` 或无法重开卡片 | 查 `queuedReplies` 与 `agent.inbox`（`user-questions/src/index.ts`）：已有待接纳回复时禁止双发；若该回复被丢弃则恢复可答；传统 `mode: 'legacy'` 调用无 `callId` 且不入投影，关闭即 `ASK_CANCELLED` |

## 源码与测试入口

本地实现与回归测试：

- [子系统契约文档](../../docs/subsystems/user-questions.md)
- [阻塞提问超时设计笔记](../../.agents/notes/implemented/feature/2026-12-15-blocking-question-deadlines.md)
- [`UserQuestionService`、校验与超时编排](../../packages/interaction/user-questions/src/index.ts)
- [阻塞截止期 `QuestionDeadline`](../../packages/interaction/user-questions/src/question-deadline.ts)
- [前景等待 `TimedQuestionWait`](../../packages/interaction/user-questions/src/timed-wait.ts)
- [`userQuestions` Session 投影](../../packages/interaction/user-questions/src/projection.ts)
- [模型提问工具（阻塞默认与选配计时）](../../packages/interaction/tool-ask-user/src/index.ts) · [计时工具实现](../../packages/interaction/tool-ask-user/src/timed.ts)
- [Web 客户端卡片、倒计时观察与续答协调](../../packages/client/ui-user-questions/src/client/index.ts) · [CUA 审批配置与倒计时门控](../../packages/computer-use/cua/src/config.ts)
- [SDK `user-question/ask` 服务端桥接](../../packages/sdk/server/src/user-questions.ts) · [LiveShare 端点权限分类](../../packages/experimental/liveshare/src/endpoint-classification.ts)
- 回归测试：[`user-questions.spec.ts`](../../packages/interaction/user-questions/tests/user-questions.spec.ts)、[`question-deadline.spec.ts`](../../packages/interaction/user-questions/tests/question-deadline.spec.ts)、[`timed-wait.spec.ts`](../../packages/interaction/user-questions/tests/timed-wait.spec.ts)、[`projection.spec.ts`](../../packages/interaction/user-questions/tests/projection.spec.ts)、[`tool-ask-user.spec.ts`](../../packages/interaction/tool-ask-user/tests/tool-ask-user.spec.ts)

上游源码（跟踪 `master`）：[user-questions subsystem doc](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/user-questions.md)、[UserQuestionService](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/user-questions/src/index.ts)、[QuestionDeadline](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/user-questions/src/question-deadline.ts)、[TimedQuestionWait](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/user-questions/src/timed-wait.ts)、[projection](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/user-questions/src/projection.ts)、[tool-ask-user](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/interaction/tool-ask-user/src/index.ts)、[ui-user-questions client](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-user-questions/src/client/index.ts)、[cua config](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/computer-use/cua/src/config.ts)、[sdk user-questions bridge](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/sdk/server/src/user-questions.ts)。

---
> 承重词按 `canon/GLOSSARY.md` 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
