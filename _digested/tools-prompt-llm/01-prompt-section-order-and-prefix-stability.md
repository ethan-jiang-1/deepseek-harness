# Prompt section 顺序与前缀稳定

> **为什么单独有这一页**：写插件时最容易犯的顺手错误，是直接注册一个高优先级 section 把当前路径、Web 端口或动态配置插在 prompt 开头，以为只是多加了两行字。在现代 LLM 推理里，这会**让整段公共前缀的 KV cache 在第一步就分叉作废**，把本来可复用的首段全部拖成每次重算。本页单独讲清 `SystemPrompt` 的 `order` 分段设计——哪些固定身份必须在最前面、为什么环境事实和 `personaSuffix` 被故意压到 `10000+` 尾部、以及动态运行时上下文为什么根本不进 system prompt。
>
> 源码核验入口：`packages/core/system-prompt/src/index.ts`。

模型每一步的 system 文本是注册表当场拼的。顺序就是 KV cache 能不能命中前缀的机械原因。

![section 按 order 升序](./figures/section-order.svg)

## 谁在拼

`SystemPrompt.section` / `context` / tool-schema provider / `variable` 都走 `dsh-scope` 的层。全局层之后按 scope parent chain 从远到近合并：同名 `section` 由最近 scope 内的最新活跃注册胜出（卸载后显露下一条活跃注册），同名 `context` / `variable` 在同一 scope 内重复注册则抛错；非有限 `order` 或全空白 `retirement` 通告均抛错。登记和卸载都会 `emit('system-prompt/change')`（不过滤：全局变化影响每个 scope）。

内置（`SystemPrompt` 构造时注册，与选哪个 loop 无关，均在 `packages/core/system-prompt/src/index.ts`）：

- `harness:identity`，`SECTION_ORDERS.HARNESS_IDENTITY = -1000`（可用 `config.includeHarnessIdentity` 关掉）
- `deployment:persona-prefix`（`PERSONA_PREFIX_SECTION`），`SECTION_ORDERS.DEPLOYMENT_PERSONA_PREFIX = 0`，文本来自 `Volatile<string>` 字段 `config.personaPrefix`（默认空串）
- `deployment:persona-suffix`（`PERSONA_SUFFIX_SECTION`），`SECTION_ORDERS.DEPLOYMENT_PERSONA_SUFFIX = 10200`，文本来自 `Volatile<string>` 字段 `config.personaSuffix`（默认空串）；它刻意排在全部可复用指令之后。仅改这两个 volatile 字段不会重挂插件，而是在下次 assembly 作为普通 section 更新进入 Session

工具包自己登记 `tool:bash` 这类跨调用指导，主体约定 1000–2900：`SECTION_ORDERS` 里 `TOOL_BASH` 1000、`TOOL_PWSH` 1010、…、`TOOL_REPORT` 2900（`packages/core/system-prompt/src/index.ts`）；`tool:bash` 实际经 `getSectionOrder('TOOL_BASH')` 注册（`packages/shell/tool-bash/src/index.ts`）。负 order 只剩 `HARNESS_IDENTITY`（-1000）一个，`DEPLOYMENT_PERSONA_PREFIX` 是 0，500–900 是模式与文件引用等约定（`PLAN_POLICY` 500、`TEAM_POLICY` 600、`PTC_ONLY` 800、`FILE_REFERENCE` 900），从 1000 起是工具指导，其后 `TOOL_COMPUTER_USE` 3000、`MCP_SERVERS` 3100 与 `TOOLS_SDK` 5000、`DELIVERABLE_FILE_REFERENCES` 9000、`STRUCTURED_OUTPUT` 9900 仍是可复用指令；**环境事实（`HARNESS_SOURCE` 10000、`WEB_SURFACE` 10100）与 persona 后缀（10200）刻意排在全部可复用指令之后**，因为它们逐机器/逐用户不同，放在前面会让本可共享的前缀在开头就分叉。

## 为什么前缀要稳

提供方 KV cache 按请求前缀匹配。每步都变的东西（时钟、随机提示）若插到 identity 前面，等于每步作废缓存。约定：

- `-1000` 附近：产品身份，几乎不变。
- `0`：部署 persona 前缀，随 profile 变，不随每一步变；`10200` 的 persona 后缀也随 profile 变，但刻意排在环境事实之后。
- `1000–2900`（另有 `TOOLS_SDK` 5000、`DELIVERABLE_FILE_REFERENCES` 9000、`STRUCTURED_OUTPUT` 9900）：工具指导，随 **restrict / 本 agent 可见工具集** 变——换工具集本来就会换前缀。
- `10000+`：环境事实。`HARNESS_SOURCE` 10000（Harness checkout 路径）、`WEB_SURFACE` 10100（本机 Web URL）逐机器不同，`DEPLOYMENT_PERSONA_SUFFIX` 10200 逐 profile 不同，放在可复用指令之后，避免本来可共享的前缀在开头就分叉。
- `systemPrompt.context()`（如 `WORKING_DIRECTORY` 100、`SANDBOX_POLICY` 110、`APPROVAL_POLICY` 115、`SUBAGENT_DELEGATION` 120）**不进 system 前缀**。loop 的 `RuntimeContextProjection`（`packages/core/agent-loop/src/runtime-context.ts`）把 `renderContextSections` 收成 `<system-reminder>` 包裹的 `user/message` 快照（`source: { kind: 'runtime-context', form: 'snapshot', sections }`），拼进下一次获准 enter；政策切换因此不打乱 KV 前缀。这不是 `agent.inject()`。

`config.toolOrder` 排 schema 名字；未列出的走保留名 `TOOL_ORDER_REST`。provider 返回这个保留名会让 assembly 失败。

**环境事实的活样本**：`packages/context/harness-dev-context/src/index.ts` 的 `apply()` 注册 `harness:source`（`HARNESS_SOURCE` 10000）与 `app:web-surface`（`WEB_SURFACE` 10100）两条 section，文本是**去值**的固定指引，checkout 路径与 Web GUI URL 只经 `systemPrompt.context()` 出现在 `HARNESS_SOURCE` 200 / `WEB_SURFACE` 210 两条 runtime context 里（`inject = ['systemPrompt', 'sessionProjections', 'webApp']`）。因此换 checkout、换端口或换安装都不改写 system prompt 前缀。该包另注册 `harnessDevLegacyPrompt` projection（`stateVersion: 2`，`foldLegacyPrompt`）记住本 Session 已准入的含值段落，section 文本优先复用它们，升级后 resume 也不会重写已记录的 prompt。

## `complete` 与 waterfall

`system-prompt/assemble` 是 waterfall，返回值是权威的。但带 `complete: true` 的 section：assembly 仍跑完 waterfall（好让 tools / contexts / variables 被解析），然后**恢复**这一段为唯一 prompt section。监听器加不进、也换不掉该 scope 的系统提示词本体。多于一个有效 complete → assembly 失败。

`complete` 限定系统提示词 section，不会移除已解析的工具定义。`includeRuntimeContext: false` 抑制普通 runtime context，但标为 `required` 的上下文仍会进入请求；例如 minimal 组合仍保留工作目录。最终输入要同时检查 system、tools、contexts 与历史，不能只比较 persona 字符串（`packages/core/system-prompt/src/index.ts` 的 `assemble`；`apps/web/tests/minimal-preset.snapshot.ts`）。

信号只控制这一次显式 assembly，监听器不得留下来控制后续 turn。

## 和模型可见不变量的交接

首次获准提交的 system 内容落为 surface 节点 0（事件 `system/message`），完整 tool schemas 与生效的模型配置写进 `request/header`。重建某次历史请求时，在该请求开始流出前的日志前缀中取最后一份完整快照，不需要重新运行当时的插件树；消息历史仍由同一前缀的 surface 投影。header 的 `reason` 集合为 `'initial' | 'resume' | 'change' | 'series'`，其中 `change` 只意味着 config 或 tools 变了：Session 侧的系统提示词变更统一由 `SystemPrompt.systemUpdates()` 以按 section 归属的增量 `system/message` 追加（不写 `request/header`），无论目标路由是否声明 `systemPromptUpdate: 'in-history'`；仅当 `compaction/summary`（或缺少 `source.sections` 的历史/导入 `system/message`）标记需要重建时，才在下一次模型尝试清空后继并重建 head；新 loop 实例面对已有 header 事件时记 `'resume'`。section 可以在每次 assembly 时重新计算，但进入模型的结果必须先落进 surface 与 header 这份可重建表示。细节见 [`03-system-prompts-as-session-surface-nodes.md`](./03-system-prompts-as-session-surface-nodes.md) 与 [`04-in-history-system-prompt-updates.md`](./04-in-history-system-prompt-updates.md)。
