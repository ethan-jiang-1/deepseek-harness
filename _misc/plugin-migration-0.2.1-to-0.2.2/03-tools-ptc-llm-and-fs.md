# 03 · 工具、PTC、LLM 与文件系统变更

如果你的插件注册工具、过滤工具/提示词、开发 PTC 运行时扩展、定制 LLM Adapter、操作附件/审批，或者测试里依赖 `write`/`edit` 行为，这一章列出了全部“原有行为已改”的关键点。

---

## 1. 条件工具准入：`system-prompt/assemble` 不再携带 `tools`（极高危）

这是除了 `agent-team` 外**最容易让现有插件静默失效或运行时崩溃**的改动（见 [conditional-tools 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/conditional-tools/guide.zh.md)）：

- **原来（`0.2.1`）**：很多插件喜欢监听 `ctx.on('system-prompt/assemble', (assembly, next) => ...)` 来动态增删 `assembly.tools`，或者从 `assembly.tools` 读取当前可用工具列表来拼提示词。
- **现在（`0.2.2`）**：
  1. `system-prompt/assemble` 的载荷变为 `PromptPresentation`，**彻底移除了 `tools` 字段**。你在监听器里读写 `assembly.tools` 会拿到 `undefined`（直接报错），往返回值塞 `tools` 也会被**静默忽略**！
  2. 条件控制统一前移到工具注册时：**`ctx.tools.register(definition, { when })`**。`AgentLoop` 在组装提示词和 `agent/pre-step` 之前，传入 `{ agent, modelSelection, signal }` 计算一次 `when`，生成该步骤专用的 `ResolvedToolSet`。
  3. **步骤中途重注册会导致工具暂时失效**：模型调用只认该步骤准入阶段拿到的 `ResolvedToolSet`。如果插件热重载、MCP 重连或 Skill 重载在步骤中途重新注册了工具，该步骤里尚未开始的调用会返回 **`UNKNOWN_TOOL`**。
  4. **程序化调用与提示词同步**：
     - 提示词段需要查当前允许的工具时，把 `context.toolSet` 传给 `ctx.tools.get()` / `ctx.tools.schemas()`。
     - 绕过常规 loop 自己执行工具的插件，必须先调 `ctx.tools.resolve({ agent, modelSelection, signal })` 拿到 `toolSet`，并在执行批次结束后释放；不用共享 pipeline 的自定义执行器需用 `ctx.tools.executable(name, agent, toolSet)`。
  5. **`exit_plan_mode` 默认隐藏**：会话首次进入计划模式之前，`exit_plan_mode` 不再出现在工具声明里（影响录制快照期望）。

---

## 2. 工具执行器拆分与 PTC 变更

### 2.1 `@deepseek-ai/dsh-tools` 拆包，拒绝旧配置与环境变量

- **变化**（见 [tool-executor-plugins 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/tool-executor-plugins/guide.zh.md)）：
  - `@deepseek-ai/dsh-tools` **不再接受 `mode` 和 `maxParallelSubCalls` 配置项**（启动加载会直接拒绝）。
  - 执行器拆成独立插件 **`@deepseek-ai/dsh-tool-executor-native`** 与 **`@deepseek-ai/dsh-tool-executor-ptc`**（`dsh-base` 默认启用 native）。
  - 环境变量 **`DSH_TOOLS_MODE` 已废弃不再读取**（改用 `--patch ./ptc.yml` 开关两个执行器插件）。
- **导入路径迁移**（`dsh-tools` 根入口已精简，以下符号必须改导入路径）：
  - `ToolExecutionPipeline`、`executeToolBatch` → `@deepseek-ai/dsh-tools/pipeline`
  - PTC SDK 渲染器、`CodeRunFailedError` → `@deepseek-ai/dsh-tool-executor-ptc`
  - 共享分派事件、`ptc-mode` 消息来源声明 → `@deepseek-ai/dsh-tool-executor-ptc/types`（Client 用 `/client`）
  - `PtcDispatchLog`、`tools/ptc-dispatch-log` → `@deepseek-ai/dsh-tool-executor-ptc`
  - 工具测试夹具 → 新包 `@deepseek-ai/dsh-tool-testkit`

### 2.2 PTC 运行时协议与错误码变化

1. **Script 格式与 `retainsState`**（[ptc-script-format](../../docs/upgrade-guide/v0.2.1-rc.2/ptc-script-format/guide.zh.md)）：`programFormat` 新增 Script 语法，消费方须通过 `retainsState` 判断是否保留跨调用内存状态。
2. **调用方取消错误码改变**（[ptc-caller-cancellation](../../docs/upgrade-guide/v0.2.1-rc.3/ptc-caller-cancellation/guide.zh.md)）：调用方取消 `run_code` 时错误码从 `CODE_RUN_FAILED` 改为 **`ABORTED`**。
3. **保留状态 PTC 超时恢复**（[retained-ptc-timeout](../../docs/upgrade-guide/v0.2.2-alpha.2/retained-ptc-timeout/guide.zh.md)）：超时或取消先协作式停止，确认失败时才强杀进程兜底。

### 2.3 工具并发声明：`isConcurrencySafe`（默认排他）

- **变化**（见 [contracts.ts](../../packages/core/tools/src/contracts.ts)、[schema.ts](../../packages/core/tools/src/schema.ts) 与 [pipeline.ts](../../packages/core/tools/src/pipeline.ts)）：
  - `defineTool()` 与 `Tool` 新增可选方法 **`isConcurrencySafe?(args): boolean`**（不会暴露到发给模型的 `schemas()`）。
  - 未声明 `isConcurrencySafe` 的工具在 `ToolExecutionPipeline` 中默认按 `exclusive` 排他顺序执行；内置只读工具（如 `read`、`read_image`、`glob`、`grep`、`web_search`、`web_fetch`、`team_task_list`、`team_task_get`）在 `0.2.2` 已显式返回 `true` 以并发执行。
- **对外部插件的影响**：你自己写的只读工具不加这个字段依然能正确跑（只是串行）；若要享受批量并发加速且确认无副作用，可补充 `isConcurrencySafe: () => true`。

---

## 3. 文件系统工具默认行为反转：`write`/`edit` 不再要求先读

- **变化**（见 [fs-observation-policy-default-off 升级指南](../../docs/upgrade-guide/v0.2.2-alpha.2/fs-observation-policy-default-off/guide.zh.md)）：
  - 在 `0.2.2` 中，`dsh-base` 默认将 `@deepseek-ai/dsh-fs-observation-policy` 设为 **`disabled: true`**。
  - 因此 `write`、`edit` **默认均无条件执行，不再拦截未读或外部改过的文件**（不再触发 `FS_NOT_OBSERVED` / `FS_STALE_VERSION`）；同时 `tool-fs` 拆出结构化 `apply_patch`（`fs-patch`），但在 `dsh-base` 与 Web `standard` preset 中默认显式配置 **`applyPatch: false`**（按需改为 `true` 才会把 `apply_patch` 注入模型工具表）。
- **迁移**：如果你的插件或安全策略强依赖“必须先 `read` 才能 `write`/`edit`”，请在 profile overlay 中显式重新启用它：
  ```yaml
  - id: fs-observation-policy
    disabled: false
  ```

---

## 4. LLM、运行时上下文、附件与审批

| 主题 | `0.2.1` → `0.2.2` 破坏性变化 | 迁移要点 | 参考指南 |
|---|---|---|---|
| **`LlmError` 构造函数** | `new LlmError(msg, code)` 的 `code` 参数类型收窄为 `BuiltinLlmFailureCode`（`LLM_FAILURE_CODES` 键或 `HTTP_<status>`），自定义 code 无法通过 `tsc` | 自定义 code 或透传流失败改用 **`LlmError.fromFailure({ message, code, ...facts }, { cause })`** | [llm-error-builtin-codes](../../docs/upgrade-guide/v0.2.2-alpha.2/llm-error-builtin-codes/guide.zh.md) |
| **辅助 LLM 请求用途** | 不再使用全局固定联合类型 | 改为生产方包通过声明合并自行扩展用途 | [llm-request-purpose-declarations](../../docs/upgrade-guide/v0.2.2-alpha.2/llm-request-purpose-declarations/guide.zh.md) |
| **DeepSeek 内容拒答错误码** | 流式内容拒答错误码从 `MALFORMED_RESPONSE` 改为 **`CONTENT_REFUSED`** | 捕获拒答错误的逻辑同步改用 `CONTENT_REFUSED` | [deepseek-refusal-code](../../docs/upgrade-guide/v0.2.2-rc.3/deepseek-refusal-code/guide.zh.md) |
| **`pi-ai` 1.3.0 升级** | 移除部分模型 ID、调整默认容量与协议回放、超过 **50 张图片**时自动省略历史最老图片 | 检查插件写死的 `pi-ai` 模型 ID、容量假定与多图测试 | [pi-ai-model-catalog](../../docs/upgrade-guide/v0.2.1-rc.2/pi-ai-model-catalog/guide.zh.md) · [pi-ai-default-capacities](../../docs/upgrade-guide/v0.2.1-rc.2/pi-ai-default-capacities/guide.zh.md) · [pi-ai-protocol-replay](../../docs/upgrade-guide/v0.2.1-rc.2/pi-ai-protocol-replay/guide.zh.md) · [pi-ai-request-image-count](../../docs/upgrade-guide/v0.2.2-alpha.2/pi-ai-request-image-count/guide.zh.md) |
| **模型列表刷新 & 切换** | 模型列表首次使用后自动刷新（自定义列表缓存须提供实时配置与变化通知）；自动切换模型要求有效压力预算与成功压缩 | 维护自定义模型列表/切换钩子的插件需适配 | [model-listing-refresh](../../docs/upgrade-guide/v0.2.1-rc.4/model-listing-refresh/guide.zh.md) · [model-switch-compaction](../../docs/upgrade-guide/v0.2.1-alpha.4/model-switch-compaction/guide.zh.md) |
| **`runtime-context` 日志格式** | `source.kind: 'runtime-context'` 的记录文本外部包上 **`<system-reminder>`**，清空标记携带 `form: 'snapshot'` 和 `sections: []` | 按字面文本匹配日志的解析器改用 `source.kind` 与 `source.sections` 判断 | [runtime-context-reminders](../../docs/upgrade-guide/v0.2.2-rc.1/runtime-context-reminders/guide.zh.md) |
| **附件错误码 & 图片读取** | `AttachmentError` 改继承 `HarnessError`（错误码不再被吞成 `UNKNOWN`）；图片读取需携带完整附件引用且不再校验 Session 关联 | 捕获附件失败或构造图片读取 URL 的插件需适配 | [attachment-error-codes](../../docs/upgrade-guide/v0.2.2-rc.1/attachment-error-codes/guide.zh.md) · [attachment-read-access](../../docs/upgrade-guide/v0.2.1-rc.3/attachment-read-access/guide.zh.md) |
| **`ApprovalService` 依赖** | 强依赖 `sessionProjections` 且必须在激活时完成注册，不能用 `new ApprovalService()` 直接构造 | 自定义组合先挂 `sessionProjections`，并通过 `await ctx.plugin(ApprovalService)` 挂载 | [approval-projection-dependency](../../docs/upgrade-guide/v0.2.1-rc.2/approval-projection-dependency/guide.zh.md) |
| **Agent 指令链预算** | `agent-instructions` 的 `maxBytes` 改为**分别限制每条指令链**，两条链合计上限可达配置值的两倍 | 依赖精确 byte 上限断言的配置/测试需知晓 | [agent-instructions-chain-budgets](../../docs/upgrade-guide/v0.2.1-rc.1/agent-instructions-chain-budgets/guide.zh.md) |

---

## 下游 Agent 必读源码与参考索引

- **工具、执行器与测试包**：
  - [packages/core/tools/README.zh.md](../../packages/core/tools/README.zh.md) · [子系统 tools.zh.md](../../docs/subsystems/tools.zh.md) · [tool-catalog.zh.md](../../docs/tool-catalog.zh.md)
  - [packages/core/tool-registry-native/README.zh.md](../../packages/core/tool-registry-native/README.zh.md) · [packages/core/tool-registry-ptc/README.zh.md](../../packages/core/tool-registry-ptc/README.zh.md)（0.3.0 改名） · [子系统 ptc-runtime.zh.md](../../docs/subsystems/ptc-runtime.zh.md)
  - [packages/core/agent-loop/README.zh.md](../../packages/core/agent-loop/README.zh.md)
- **LLM、FS、附件与审批**：
  - [子系统 llm-streaming.zh.md](../../docs/subsystems/llm-streaming.zh.md) · [子系统 filesystem.zh.md](../../docs/subsystems/filesystem.zh.md) · [子系统 attachment.zh.md](../../docs/subsystems/attachment.zh.md) · [子系统 approval.zh.md](../../docs/subsystems/approval.zh.md)
  - [dsh-fs-observation-policy 源码/包目录](../../packages/fs/fs-observation-policy/README.zh.md) · [dsh-fs-patch](../../packages/fs/fs-patch/README.zh.md)
- **所有相关升级指南**：
  - [conditional-tools](../../docs/upgrade-guide/v0.2.1-rc.2/conditional-tools/guide.zh.md) · [tool-executor-plugins](../../docs/upgrade-guide/v0.2.1-rc.2/tool-executor-plugins/guide.zh.md) · [ptc-script-format](../../docs/upgrade-guide/v0.2.1-rc.2/ptc-script-format/guide.zh.md) · [ptc-caller-cancellation](../../docs/upgrade-guide/v0.2.1-rc.3/ptc-caller-cancellation/guide.zh.md) · [retained-ptc-timeout](../../docs/upgrade-guide/v0.2.2-alpha.2/retained-ptc-timeout/guide.zh.md) · [fs-observation-policy-default-off](../../docs/upgrade-guide/v0.2.2-alpha.2/fs-observation-policy-default-off/guide.zh.md) · [llm-error-builtin-codes](../../docs/upgrade-guide/v0.2.2-alpha.2/llm-error-builtin-codes/guide.zh.md) · [runtime-context-reminders](../../docs/upgrade-guide/v0.2.2-rc.1/runtime-context-reminders/guide.zh.md) · [approval-projection-dependency](../../docs/upgrade-guide/v0.2.1-rc.2/approval-projection-dependency/guide.zh.md)
