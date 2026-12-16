# 02 · 工具、PTC、LLM 与执行宿主

这一章覆盖模型调用面：工具注册与执行路由、`apply_patch`、文档工具、PTC、`pi-ai` 模型目录、LLM 错误码、以及本轮改名的 **execution host（执行宿主）**。

---

## 1. 工具执行器 → 根工具注册表（P0）

- **变化**（见 `docs/upgrade-guide/v0.2.3-alpha.2/tool-registry-roots/guide.md`）：
  - `@deepseek-ai/dsh-tool-executor-native`、`@deepseek-ai/dsh-tool-executor-ptc` **改名并改义**为 `@deepseek-ai/dsh-tool-registry-native`、`@deepseek-ai/dsh-tool-registry-ptc`——它们现在是 **root tool registry**，`ctx.tools` 路由到它们（`packages/core/tool-registry-native/README.md` 自述："Use this root registry when models should call each visible tool directly. Mount it beside the tool registry…"）。
  - **步骤级 `{ when }` 工具条件被替换**：改为 provider 为每个 Agent 添加工具。
  - 插件自身 `name` 是 `native-tool-registry` / `ptc-tool-registry`，shipped 行 id 是 `tool-registry-native` / `tool-registry-ptc`；`dsh-tools` 不再自己执行工具，**必须另挂 root**。没有可用 root 时 `ctx.tools.get/getAll/execute` 抛 `TOOL_REGISTRY_UNAVAILABLE`（旧码名 `TOOL_EXECUTOR_UNAVAILABLE`），但 `register()` 仍成功。
- **迁移**：
  1. `rg "dsh-tool-executor"` 全部改 `dsh-tool-registry-*`；`cordis.yml` 里的行 id/name 同步；确认至少有一行 root 被启用。
  2. 依赖 `{ when }` 步骤条件的 tool provider 改为 `AgentToolRegistry`（在 `agent/created`、状态变化、`agent-preset/selected` 等时机 `set(agent, names)`）；**旧写法 `ctx.tools.register(tool, { when })` 的第二个参数会被 JS 忽略，工具变成永远可用**，不会抛错。
  3. 直接 import `ToolExecutionPipeline` / `executeToolBatch` 的代码按新注册表 API 重写：`executeToolBatch(input, pipeline)` 去掉 `maxParallel`；`ToolExecutionSource.get()` 变必需；`reject(name, nested)` 改为 `reject(exec)`；`ToolNotFoundError(toolName, callable?)` 的第二个参数改为 callable entry names。
  4. `ToolRegistrationOptions`、`ToolActivationContext`、`ToolActivationError`、`ResolvedToolSet`、`ToolExecutor`、`ToolExecutorUnavailableError`、`ToolModelInput`、`ToolPromptSection` 等导出删除；`setExecutor`→`setRoot`，`definitions()`/`schemas()`/`executable()`/`resolve()` 无替代（用 `getAll()` 或保留自己注册的定义）。
  5. `ToolDefinition.host` 是新增字段：省略即本地工具，在 exec-host 会话中调用会在 policy 前报 `HOST_UNSUPPORTED`；要跑在远端需声明 `'bound'`（或按语义 `'explicit'`/`'independent'`）。
  6. `ToolDefinition.guidance` 是挂在工具上的系统提示段，随工具可见性出现/消失；文件工具（read/write/edit/apply_patch/glob/grep）已经使用它。`ctx.tools.restrict()` 现在会隐藏它，而单独用 `systemPrompt.section()` 注册的说明不会随限制消失。
  7. `tools/change` 现在也覆盖 root 选择/卸载；监听器抛错会被聚合，并使该次注册/选择回滚（见 01 的 Cordis emit 规则）。
- **旧行为不报错地失效**：工具注册仍能通过 `ctx.tools` 工作，但「每步按 `when` 现算工具集」的实现不再被调用。

---

## 2. `tool-fs.applyPatch` 默认跟随 `edit`

- **变化**（`docs/upgrade-guide/v0.2.3-alpha.2/apply-patch-default-on/guide.md`）：`tool-fs.applyPatch` 之前默认 `false`，shipped 行也都写 `applyPatch: false`；**现在未设置时取解析后的 `edit` 值**。因此 `headless`、`sdk`、`acp` profile（有无 PTC overlay）、Web/Desktop 的 `standard`/`ptc`/`cordis` preset 都会看到 `apply_patch` 及其引导。`minimal` / `sdk-minimal` 因 `edit: false` 保持没有。
- **迁移**：不要 `apply_patch` 就在 `tool-fs` 行写 `applyPatch: false`（profile 的 `cordis.patch.yml` 或 preset 的 `tool-fs` 行）。用 `dsh --profile <p> --dump-config` 核对——**dump 省略派生值**，要实际看模型请求里的工具列表。
- **默认组合变化**：`dsh-base` 与所有 Web preset 都删除了显式 `applyPatch: false`；`minimal`/`sdk-minimal` 因 `edit: false` 仍不会出现 `apply_patch`。文件工具的 guidance 也会因为 `edit=false`/限制而一起消失。

---

## 3. Office 工具改名（P0）

- **变化**（`docs/upgrade-guide/v0.2.3-alpha.2/office-tools-renamed-document/guide.md`）：`dsh-tool-office` 包与工具 `office_render`、`office_convert`、`office_recalculate` 一起改为 **`dsh-tool-document`** 与 **`document_render`、`document_convert`、`document_recalculate`**。
- **迁移**：改包名、工具名、以及与 `office-single-skill`（0.2.2-rc.5 起 office 技能合并为单一 `office`）相关的 prompt 文本；任何按工具名分支的钩子/守卫都要改。

---

## 4. `working_directory` 工具删除

- **变化**（`docs/upgrade-guide/v0.2.2-rc.3/working-directory-tool-removed/guide.md`）：`working_directory` 模型工具、它的包、以及 subagent 工具的 `cwd` 参数**删除**；只有 Host 操作能移动 Session 的工作目录。
- 模型请求里的「Current working directory」行改由新包 **`@deepseek-ai/dsh-working-directory-context`** 提供（`docs/upgrade-guide/v0.2.3-alpha.4/working-directory-context-plugin/guide.md`）。
- **迁移**：删除对工具的引用；若你的 prompt 片段或 skill 依赖那行文字，改从 context 插件来。

---

## 5. PTC 的协议与默认值（P0）

| 项 | 变化 |
|---|---|
| Node PTC bootstrap 协议 | `v0.2.2-rc.1` 改 3；`v0.2.2-rc.3` 工具结果走 5；**`v0.2.3-alpha.4` 改 6**——`launch.bootstrapPath` 的自定义 bootstrap 必须升级到协议 6（`docs/upgrade-guide/v0.2.3-alpha.4/ptc-bootstrap-protocol/guide.md`）。 |
| 默认执行形态 | 默认改为 **persistent-in-memory + scoped REPL**（非每次函数体）（`docs/upgrade-guide/v0.2.2-rc.5/ptc-default-scoped-repl/guide.md`、`docs/upgrade-guide/v0.2.2-rc.1/ptc-scoped-repl-default/guide.md`） |
| Python PTC | 整个 `ptc-runtime-python` 运行时、外部 provider、SDK renderer 与 Python 绑定 **删除**；迁移到 TS PTC（`docs/upgrade-guide/v0.2.2-rc.2/python-ptc-removal/guide.md`） |
| 状态丢失通知 | 自定义 persistent PTC provider 要报告 state loss，否则 host reset 后模型提醒会丢（`docs/upgrade-guide/v0.2.3-alpha.3/ptc-state-loss/guide.md`） |
| 输出上限 | display output 溢出**截断**而不是失败，执行继续（`docs/upgrade-guide/v0.2.2-rc.3/ptc-output-limit/guide.md`） |
| MCP 图像 | 允许的 MCP image block 带 attachment 引用，到达 PTC 程序是 `Image` 值而非 base64 JSON（`docs/upgrade-guide/v0.2.2-rc.3/ptc-mcp-image-values/guide.md`） |
| 默认执行形态 | **`persistent-in-memory` + scoped REPL**；`per-call` 需要显式配置；`replScoped` 默认 true；`disableNodeApi` 新增 |
| 输出语义 | 最终表达式/返回值不再显示，必须 `inspect(...values)`；`console` 被捕获但模型指令要求不要用；`run_code` 设 `discardCompletion: true` |
| scoped REPL 语义 | 每次调用复制上一轮顶层绑定；`let/const/class` 可重新声明；顶层 `return` 不支持；Promise 完成值不自动等待；`import()` 相对路径按首次 cwd |
| 配额/并发 | `maxSubCallsPerMinute` 默认 1024（按 timeout 计算总调用配额）、`maxParallelSubCalls` 默认 10；超出会中止程序 |
| 状态丢失/初始化 | 自定义 persistent provider 报告 state loss → `ptc-runtime/state-lost`；新增 `registerEnvironmentInitializer(program)`；runtime 必须报告 `language: 'typescript'` |

**迁移**：任何有自定义 `bootstrapPath`、自定义 PTC provider（persistent）或 SDK 里 Python PTC 的插件，按上表逐条改；不改通常表现为 loader 启动期的协议拒绝或 PTC 使用期的 `state loss` 提醒缺失。启用 PTC root 而没有可用的 `ptcRuntime` 会**停止应用启动**；runtime 卸载后 root 保持不可用且不会回退 native。

---

## 6. LLM：错误码、模型目录与请求默认值

- **新错误码**：`INVALID_TOOL_ARGUMENTS` 取代 `MALFORMED_RESPONSE` 表示「工具调用参数非法 JSON / 非对象」；**默认重试策略会重试它**。对 `MALFORMED_RESPONSE` 做分类的代码要加新码；自己设 `retryableCodes` 的 provider `retryPolicy` 要决定是否加（`docs/upgrade-guide/v0.2.3-alpha.2/invalid-tool-arguments-code/guide.md`）。
- **`pi-ai` 1.8.0**：目录删 310 个 model ID、部分容量下调、Qwen Token Plan 端点迁移（`docs/upgrade-guide/v0.2.3-alpha.3/pi-ai-model-catalog/guide.md`）；默认 system role、空工具列表、Anthropic 消息线程、413 分类变化（`docs/upgrade-guide/v0.2.3-alpha.3/pi-ai-request-defaults/guide.md`）。
- **`pi-ai` 1.9.0**：再删 22 个 chat model ID（含三条 Qwen Token Plan 标准路由各 3 个），部分 OpenRouter 容量下调（`docs/upgrade-guide/v0.2.3-alpha.4/pi-ai-1-9-model-catalog/guide.md`）。
- **迁移**：凡硬编码 model id 的配置（profile 的 model 列表、默认模型、测试夹具）逐项对 1.9.0 目录；`LlmError` 构造只接受内置 `BuiltinLlmFailureCode`（沿用 0.2.2 的约束）。
- **pi-ai 兼容开关默认值**：`openai-completions` 非 `api.openai.com` 的 reasoning 模型默认 system role；无工具的 tool history 默认省略 `tools`；`anthropic-messages` on `api.anthropic.com` 默认启用 message threads；HTTP 413 归为 `CONTEXT_WINDOW_EXCEEDED`。新增 `compat.requiresToolsWithToolHistory`、`requiresNonNullAssistantContent`、`promptCacheKeyMode`、`supportsMessageThreads`，`supportsStrictMode` 也适用于 Mistral/Google 协议。路由需要在 `cordis.patch.yml` 里显式覆写。
- **图像请求目标**：`ImageRequestTarget` 的 `maxBytes` 改为 `maxImageBytes` + `imageTargetBytes`；pi 路由的 `requestImageMaxBytes`/`requestImageBudgetCount`（默认 20）/`requestImageMaxDimension` 语义变化；DeepSeek `imageMaxBytes` 改名 `imageTargetBytes`（`docs/upgrade-guide/v0.2.2-rc.5/pi-image-resize-defaults/guide.md`）。自定义 adapter 覆盖 `imageRequestTarget`/`imageRequestPricing` 都要改。
- `LlmAdapter`、`LlmError`、`boundContextSummary`、`createUserMessage` 这些 `dsh-llm` 导出**仍在**（本轮 signature 未变），第三方 provider（如 `dsh-agy-link`）不用改。
- `llm/stream` waterfall、`ctx.llm.stream/listProviders/prepareCall` 的公开形状未变。

---

## 7. 工具调用输入与执行上下文

- **`ToolExecutionInput.parent`** 现在是对象（含外层执行的 token 与 target），不再只是 token（`docs/upgrade-guide/v0.2.3-alpha.3/tool-call-parent/guide.md`）。
- **`ToolExecutionInput` / `PreToolDecision`** 以 `packages/core/tools/src/events.ts` 为准；`tools/pre-execute` 仍是 `(exec, next) => Promise<PreToolDecision>`。
- `ToolExecutionInput.toolSet` 删除，改为 `toolStep`；`exec.definition` 是本次 resolve 到的 definition，`exec.host` 是执行目标（新增 `ToolHostTarget`/`ToolHostId`）。`parent` 同时携带目标 host，子程序调用继承它。
- **`tools/change`** 现在包括 root registry 选择/卸载的通知；listener 失败会被 `AggregateError` 聚合（见 01 的 Cordis emit 规则）。

---

## 8. 执行宿主（exec-host）改名（P0）

- **变化**（`docs/upgrade-guide/v0.2.3-alpha.4/exec-host-rename/guide.md`）：工具执行环境包、Cordis 服务、持久化的 `workspace-root/change` 字段、默认远端 SSH daemon 路径统一改名为 **execution host（`exec-host`）** 与 **`daemon`**。**对直接从 rc.5 升级的人**：`dsh-environment*` 等旧包在 rc.5 并不存在（README 里写的改名对象是中间 0.2.3 alpha 线的 API）；真正的迁移重点是新增服务/行和工具 `host` 语义，不是改旧包名。
  - 包：`dsh-exec-host`、`dsh-exec-host-local`、`dsh-exec-host-ssh`、`dsh-exec-host-ssh-config`、`dsh-fs-exec-host`、`dsh-tool-exec-host`。
  - 服务：`ctx.execHosts`（seam）、`ctx.execHostOption`、`ctx.toolExecHosts`。
- **相关迁移**：
  - SSH exec host 顶层 ripgrep 下载设置移到 `bootstrap` 下（`docs/upgrade-guide/v0.2.3-alpha.4/exec-host-ssh-bootstrap-settings/guide.md`）。
  - SSH exec host 默认会 provision 一个托管 Node，除非配了 destination executable（`docs/upgrade-guide/v0.2.3-alpha.4/exec-host-ssh-node-runtime/guide.md`）。
  - 执行环境线协议 1.0，SSH daemon 装在按协议 major 命名的路径下；整数协议 3 的 daemon 会被拒而不是被替换（`docs/upgrade-guide/v0.2.3-alpha.3/environment-protocol-1/guide.md`）。
- **迁移**：`rg "workspace-root|remote-ssh|exec-host"` 逐项改；profile 里的行名与设置名都变。持久化字段改名意味着旧 Session 里的 `workspace-root/change` 与新事件可能并存——升级后不要混跑。
- **工具侧**：`ToolDefinition.host` 默认本地；`'bound'` 工具在 calls 目标 host 执行；`'explicit'`/`'independent'` 不接收目标 host。`ctx.tools.setHosts(registry)` 选择 host registry，`ctx.execHosts`/`ctx.toolExecHosts`/`ctx.execHostOption` 是服务；`workingDirectory.host(session)`/`workingDirectoryHost` 投影读取最后选择。未声明 `host` 的工具在远端会话会在 policy 前以 `HOST_UNSUPPORTED` 失败，而不是回退本地。
- **旧目录事件**：执行宿主选择写入 `workspace-root/change` 的 `host` 字段；旧 `working-directory/change` 仍被忽略。`data.environment` 只在中间 alpha 版本出现过，新版仅认 `host`，只有 `environment` 的旧记录按本地处理。

---

## 9. 默认值与其它小项

- `workspace-changes.timeoutMs` 默认 **3000**（原 30000）：超过 3 秒的 git 命令不会有 changed-files 卡（`docs/upgrade-guide/v0.2.3-alpha.2/workspace-changes-timeout/guide.md`）。
- `list_agents` 返回 `{ capacity, agents }` 而非裸数组（`docs/upgrade-guide/v0.2.2-rc.5/list-agents-capacity/guide.md`）——钩子/快照按旧形状解析的会错。
- 时间上下文日志文本加 `system-reminder` 包裹（`docs/upgrade-guide/v0.2.3-alpha.2/time-context-reminder/guide.md`）；`system-message` 消费者要累计 section 更新、识别带来源的 notice（`docs/upgrade-guide/v0.2.2-rc.5/system-prompt-integrations/guide.md`）。
- `bash`/`pwsh` 把未公开的 `sandbox_permissions`、`run_in_background` 作为 `ToolArgsError` 报；`JOB_BACKGROUND_DISABLED` 删除；`read_image` 改报 `MODEL_DOES_NOT_SUPPORT_IMAGES`（`docs/upgrade-guide/v0.2.2-rc.2/shell-fs-tool-error-codes/guide.md`）。
