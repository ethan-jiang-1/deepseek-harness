# acp — Agent Client Protocol 自动化服务

## 一句话

`dsh --profile acp` 启动一个常驻 stdio ACP 服务，供进程外程序化客户端（另一个 Harness 实例的 `dsh-subagent-acp`、标准 ACP 客户端）驱动 agent。stdout 是纯协议帧，不能装 logger。

**为什么单独设这一形态**：外部 IDE 或父代理按标准 ACP 协议接入时，需要按会话工作目录隔离和协议化的交互语义，而不是 DSH 自家的 JSON-RPC 原始事件流。单独设立 `acp` profile，让同一套底层 `dsh-base` 能力在组装层切换成 ACP 适配器和静默 stdout，避免把协议差异写进 `agent-loop`。

## 怎么跑

```sh
# 产品 bin（launcher profile）
dsh --profile acp

# 快照回放：由 snapshot harness 驱动，不是 CLI 自己认 DSH_SNAPSHOT
pnpm run test:snapshot
```

回放时 `snapshots/acp/*/snapshot.yml` 声明 `profile: acp`，harness 的 `profileArgs`（`packages/test-support/session-snapshot/src/launcher.ts`）把选中的 replay patch 以 `--patch` 交给 `dsh --profile acp`，并用 `DSH_SNAPSHOT=replay` 在 base patch 与 replay sibling 之间选择；`DSH_SNAPSHOT` 由测试工具读取，`apps/cli/src/bin.ts` 不消费它。

`acp` 是 `PROFILE_TEMPLATES` 中的一个名字（`dsh-base` + `dsh-acp-app`），走 bundle 层叠。

## 组合构成

`dsh-acp-app` bundle 是叠在 `dsh-base` 上的**薄自动化层**，`packages/bundle/acp-app/cordis.patch.yml` 只做四件事：

| 改动 | 内容 |
|------|------|
| `system-prompt` override | 只设 `personaPrefix`（`You are a coding agent powered by the {{model}} model.`）。shipped 组合不设 `personaSuffix`，执行目录由 `ctx.workingDirectory` 与 `working-directory-context` 供给 |
| `session-title-llm` `disabled: true` | stdout 只归 ACP 协议 |
| `hmr` `disabled: true` | 协议开始后不做运行时 patch 重载 |
| `insert` | `acp-app-startup`（`@deepseek-ai/dsh-acp-app`）+ `acp`（`@deepseek-ai/dsh-acp`，bundle `inject: [acpAppStartup]`，插件自身 `inject: ['agents', 'llm', 'sessionPersistence', 'sessions']`，config 定 `provider` / `model`） |

JSONL 持久化（`session-persistence-jsonl`）、`session-data-persisted`、`session-checkpoint-policy`、`session-query-sqlite` 都在 `dsh-base`——`acp-app` 不自持这些服务。

**与 base 不一致的默认模型**：`acp` 行硬编码 `provider: deepseek-official` / `model: deepseek-v4-flash`（`packages/bundle/acp-app/cordis.patch.yml`），而 base 的 `agent-default-model` 用 `deepseek-flash`（`packages/bundle/base/cordis.patch.yml`）。`DEFAULT_MODELS`（`packages/llm/llm-deepseek/src/models.ts`）是两条目：`deepseek-flash`（name `DeepSeek-V4.1-Flash`）与 `deepseek-v4-pro`，`deepseek-v4-flash` **不在默认 catalog 里**——acp 硬编码的 id 仍可用（未列 id 经 passthrough 作 text-only 路由提交，GUI 选择才要求 catalog 条目，`packages/llm/llm-deepseek/README.md`），所以这里是「catalog 条目 + passthrough id」的搭配；同一个仓库里两处默认值不统一，改模型目录时需同时看这两处。官方 endpoint 的 api-key route 默认跟随官方 listing，模型选择器的可选集合由当前 listing 决定，内建两条目只在 listing 不可用时兜底。

## 进程模型

```text
dsh --profile acp
  → runProfile → composeProfile → boot()
  → acp-app 组合 apply
    → mount dsh-base → acp-app-startup → acp
  → ACP 插件经 @agentclientprotocol/sdk 接线 stdio：createAcpAgentApp + ndJsonStream(Writable.toWeb(process.stdout), Readable.toWeb(process.stdin))（packages/acp/acp/src/index.ts）
  → 等待客户端连接
  → initialize: 返回 protocolVersion、agentCapabilities（图像能力取决于精确 route 与 attachment store）
  → session/new: 创建新鲜 agent（绝对 cwd，校验并挂载 mcpServers）
  → session/prompt: 准入 → 写入 inbox → 等到 idle、后代完成与有序输出静默 → 返回 stopReason
  → session/update: 推送 committed 语义更新（文本 / 图像块、reasoning、tool 生命周期、usage、config_option_update）
  → session/request_permission: 一次性 allow/reject
  → stdin end / dispose: 排空所有 session → 退出
```

## 与 SDK 的核心差异

- **与 SDK 的核心差异**：面向调用方的差异（prompt 返回、线上内容、取消、审批、用户提问、图像）见 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md) 的正文与对照表；本页只记组合后果：两者都是 `dsh-base` 上的协议层，都 override `system-prompt` 的 `personaPrefix` 并关掉 `session-title-llm` 与 `hmr`。`dsh-acp-app` 另硬编码默认 model（`deepseek-official` / `deepseek-v4-flash`），`dsh-sdk-app` 另开启 `tool-plugin-manager` 并插装推荐卡片、Office（`office-kit`、`tool-document`、`workspace-dependencies`、`skill-office`）、桌面同款无 Web 行、`cordis-host-runner` + `tool-cordis` 与 `mcp-manager`。

## 独特之处

- **标准化协议**：ACP 是 Agent Client Protocol 标准实现，为跨平台 agent 互操作设计。
- **只投递 committed 事实**：ACP 语义更新、图像准入与 raw delta 边界的单点在 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)；本页只记它是 `acp-app` 的组合后果。
- **每会话一个 in-flight prompt**：`session/prompt` 排他，不能同时有两个 prompt 互窜。
- **图像处理**：支持 PNG / JPEG / WebP / GIF，inline base64 准入后丢弃，日志只留 attachment 引用。assistant 图像投递前再读并校验完整性。
- **审批转发**：`approval/request` 事件转发为 `session/request_permission` 到客户端，客户端可自动答。
- **startup-only 重载**：协议开始后不能在运行时重载 patch。
- **stdout 是纯数据管道**：任何 stdout logger 都会污染 ACP 协议帧。判据不是警告/信息级别，而是写 `console` 的哪个方法——`console.info` / `console.log` 落 stdout，`console.warn` / `console.error` 落 stderr。`llm-deepseek-account` 的目录诊断走 `console.warn`（`packages/llm/llm-deepseek-account/src/index.ts` 的 `LOG_TAG` 注释指出产品 profile 不挂 `ctx.logger` 控制台导出器）；`mcp-client` 的 resources 列表在未声明 capability 时直接返回空页而不调 SDK——SDK 的 fallback 会写 `console.debug`（详见 [`capability-seams/integration/02-external-ecosystem.md`](../capability-seams/integration/02-external-ecosystem.md)）。回归见 `apps/cli/tests/profiles/acp/tests/stdout.expected.e2e.ts`。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/acp/acp/src/index.ts` | ACP 桥插件（`createAcpAgentApp`、`ndJsonStream`、会话管理与审批转发） |
| `packages/acp/acp/src/content.ts` | 内容准入（`admitAcpPrompt`、`assistantBlockToAcp`、`supportsAcpImagePrompts`） |
| `packages/acp/acp/src/codec.ts` | turn 结局到 ACP stopReason 编解码（`turnEndToStopReason`） |
| `packages/acp/acp/src/updates.ts` | `agent_message_chunk` / `agent_thought_chunk` / `tool_call_update` / `usage_update` 投影 |
| `packages/bundle/acp-app/cordis.patch.yml` | ACP 应用的 bundle 组合 |
| `packages/test-support/session-snapshot/src/launcher.ts` | 快照回放参数组装（`profileArgs`、`DSH_SNAPSHOT`） |
| `_digested/surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md` | ACP vs JSON-RPC 协议保证详细对照 |
