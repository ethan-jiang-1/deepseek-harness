# sdk — JSON-RPC SDK 服务

## 一句话

`dsh --profile sdk` 启动一个常驻 stdio JSON-RPC 服务，供进程外 SDK 客户端（TypeScript、Python）以固定 Host 平面工具集驱动 Harness agent。stdout 是纯协议帧，不能装 logger。

**为什么单独设这一形态**：把 agent 嵌进外部 TypeScript 或 Python 应用时，调用方既不要浏览器 UI，也接受不了文本 log 污染 stdio 协议管道，但仍希望保留完整耐久事件流和桌面同款工具能力。`sdk` 因此单独隔离出一条 `dsh-base + dsh-sdk-app` 组合：关闭冲突的标题/HMR 行、打开面向程序化调用方的 JSON-RPC 服务，与面向会话级预设组合的 [`sdk-preset`](./07-sdk-preset.md) 以及面向标准化代理协议的 [`acp`](./05-acp.md) 各司其职。

## 怎么跑

```sh
# 产品 bin（launcher profile）
dsh --profile sdk
```

`sdk` 是 `PROFILE_TEMPLATES` 中的一个名字（`dsh-base` + `dsh-sdk-app`），走 bundle 层叠；源码启动走 `pnpm dsh --profile sdk`。若 SDK 调用方需要与 Web 相同的 5 套会话级 Agent Preset 及实时 HMR，改用 [`sdk-preset`](./07-sdk-preset.md)。

协议方法面与对调用方的保证见 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)；本页只写 profile 组合与启动。

## 组合构成

`dsh-sdk-app` bundle 是叠在 `dsh-base` 上的协议扩展层，`packages/bundle/sdk-app/cordis.patch.yml` 在调整基础行为的同时补齐推荐卡片、Office、桌面同款工具、运行时检视与共享 MCP 舰队：

| 改动 | 内容 |
|------|------|
| `system-prompt` override | 只设 `personaPrefix`（`You are a coding agent powered by the {{model}} model.`）。shipped 组合不设 `personaSuffix`；执行目录由 `ctx.workingDirectory` 与 `working-directory-context` 供给（升级指南 [`working-directory`](../../docs/upgrade-guide/v0.2.1-alpha.1/working-directory/guide.md)） |
| `session-title-llm` `disabled: true` | stdout 只归 JSON-RPC 协议，标题生成关掉 |
| `typert-loader` override | 配置 `packages: ['@deepseek-ai/dsh-file-reference']` |
| `hmr` `disabled: true` | 协议开始后不做运行时 patch 重载（需要热重载请用 `sdk-preset`） |
| `tool-plugin-manager` `disabled: false` | 放开 plugin-manager 模型工具（base 中默认 `disabled: true`） |
| `skill-filesystem` override | 配置 `customSkillDirs` 指向 `@deepseek-ai/dsh-agent-preset` 包内的 `skills/` 目录，让技能目录列出 `dsh-doc`（与 Desktop `standard` / `ptc` / `cordis` 预设一致，仅在模型调 `skill` 时加载说明） |
| `insert`（协议入口） | `sdk-app-startup`（`config: { profile: sdk }`）+ `sdk-jsonrpc-server`（`inject: [sdkAppStartup, loader]`，`maxTokensAsSuccess` 默认 `true` 可由 `DSH_MAX_TOKENS_AS_SUCCESS` 覆写，`startupWaitMs: 5000` 等待 MCP 首次连接） |
| `insert`（推荐卡片） | `action-cards` + `creation-recommendations` + `plugin-recommendations`：在最终回复附带推荐块；训练/测评 profile 可用 patch 将 `action-cards` 设 `config.enabled: false` 关闭 |
| `insert`（Office 组合） | `office-kit`、`tool-document`、`workspace-dependencies`（仅在 `DSH_PRIMARY_RUNTIME` 非空时启用）、`skill-office`（常驻加载，按 `DSH_PRIMARY_RUNTIME` 在 `workspace-dependencies` 与 `user` Python 环境间切换） |
| `insert`（桌面同款无 Web 行） | `connection`、`file-upload`、`workspace`、`schedule`（`inject: [sdkSessionActivation]`）、`time-context`、`tool-schedule`、`tool-ask-user`、`present`、`file-reference-local`、`deliverable-file-references` |
| `insert`（运行时检视） | `cordis-host-runner` + `tool-cordis`：进程全局注册 Host inspect providers 并暴露 `cordis_inspect` 工具（因 SDK 无浏览器，不列 Client providers；见升级指南 [`sdk-cordis-inspect`](../../docs/upgrade-guide/v0.2.3-alpha.2/sdk-cordis-inspect/guide.md)） |
| `insert`（共享 MCP 舰队） | `mcp-manager`（`inject: [credentials]`）：管理配置及插件注册的 MCP server 并解析凭据模板与已保存的 OAuth 授权；因发起 OAuth 授权需要 Web 服务器，省略 `mcp-account` 行 |

`sdk-app-startup` 的 `profile` config 只影响 `dsh --profile <name> --help` 打印的命令语法，不改变组合（`packages/bundle/sdk-app/src/index.ts`）。

**`sdk` 的工具面较 `base` 更宽**：`dsh-sdk-app` 没有禁用任何 base 工具行——bash / sandbox / web（base 默认 `tool-web` 开 `fetch: true, searchTimeoutMs: 60000`）/ goal / plan / skill 全部从 `dsh-base` 继承，工作目录上下文由 `working-directory-context` 提供；同时 `sdk` 自持并打开了 `tool-plugin-manager`、`tool-document`、`load_workspace_dependencies`（`packages/skill/tool-workspace-dependencies/src/index.ts`）、`tool-schedule`、`tool-ask-user`、`present` 与 `tool-cordis`（`cordis_inspect`）。**`str_replace_editor` 不在这份清单里**：base 的默认编辑器面是 `read` / `write` / `edit`（`tool-fs`）；包 `@deepseek-ai/dsh-tool-str-replace-editor` 仍在，任何组合（含 `sdk`）想要它都必须显式 `insert`（仓库里的例子见 `snapshots/sdk/persistent-tools/cordis.yml`）。真正把工具面收窄到持久 shell + `read_image` 的是不叠 `dsh-base` 的独立树 [`sdk-minimal`](./04-sdk-minimal.md)（全仓仅有的两个独立树之一，另一个是 [`cua-mcp`](./08-cua-mcp.md)）。

## 进程模型

```text
dsh --profile sdk
  → runProfile → composeProfile → boot()
  → sdk-jsonrpc-server 插件 apply
    → 创建 JsonRpcLineTransport(process.stdin, process.stdout)
    → 创建 HarnessSdkJsonRpcServer，发布 sdkSessionActivation 就绪标记（供 schedule 注入）
    → 在 transport 上等 JSON-RPC 请求
  → initialize: 等 loader 树结算 + startupWaitMs（MCP 首次连接），返回 serverInfo
  → session/prompt / session/query: 准入内联图像，queue 消息或执行原生斜杠命令
  → session/resume / session/wait / session/working-directory/get|set: 按需分发（方法面见 surfaces/02）
  → 推送所有 session.event / session.status / subagent.started / subagent.finished（仅 local）/ session.query.completed；按握手能力双向发起 approval/request 与 user-question/ask
  → shutdown: flush 响应，dispose 根 ctx，exit 0
  → EOF / SIGTERM / SIGINT: dispose 根 ctx，exit
```

## 独特之处

- **stdout 是纯数据管道**：任何 stdout logger 都会污染协议帧。诊断只能走 stderr。
- **协议层接线**：bundle `inject: [sdkAppStartup, loader]`；server 按 `sessionId` get-or-create agent，经 `ctx.agents` 驱动，不挂载 `agent-preset-registry`（全部工具行在 Host 平面全局生效）。
- **推送全部耐久事实**：事件映射、图像准入、审批与用户提问协议桥、以及子 Session `local` 过滤的单点在 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)；本页只记它是 `sdk-app` 的组合后果。
- **`initialize.maxTokens`** 可变成 SDK 创建的 agent 及其进程内后代的输出上限。
- **无 per-prompt 结果**：`session/prompt` 立刻返回 `messageId`（inbox 准入 id），不等 idle。自动化区间由客户端自己定义。
- **startup-only 重载**：`sdk` 禁用 `hmr`；需要在连接中动态重载 bundle 或按会话选择预设时使用 [`sdk-preset`](./07-sdk-preset.md)。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/sdk/server/src/index.ts` | JSON-RPC server 插件（`sdk-jsonrpc-server`、`sdkSessionActivation`） |
| `packages/sdk/server/src/server.ts` | `HarnessSdkJsonRpcServer` 协议处理器 |
| `packages/sdk/server/src/user-questions.ts` | `SdkUserQuestionBridge` 原生用户提问协议桥 |
| `packages/sdk/protocol/` | 协议类型、传输层 |
| `packages/sdk/client/` | TypeScript 客户端 |
| `packages/bundle/sdk-app/cordis.patch.yml` | SDK 应用的 bundle 组合 |
| `packages/bundle/sdk-app/src/index.ts` | `sdk-app-startup` 的 `profile` config 与 `--help` 命令语法 |
| `docs/upgrade-guide/v0.2.3-alpha.2/sdk-cordis-inspect/guide.md` | `cordis-host-runner` + `tool-cordis` 在 `sdk` 的加入说明 |
| `_digested/surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md` | ACP vs JSON-RPC 协议保证对照 |
