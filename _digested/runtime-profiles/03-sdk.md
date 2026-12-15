# sdk — JSON-RPC SDK 服务

## 一句话

`dsh --profile sdk` 启动一个常驻 stdio JSON-RPC 服务，供进程外 SDK 客户端（TypeScript、Python）驱动 Harness agent。stdout 是纯协议帧，不能装 logger。

**为什么单独设这一形态**：把 agent 嵌进外部 TypeScript 或 Python 应用时，调用方既不要浏览器 UI，也接受不了文本 log 污染 stdio 协议管道，但仍希望保留完整耐久事件流和工具能力。`sdk` 因此单独隔离出一条 `dsh-base + dsh-sdk-app` 组合：禁用冲突日志输出、打开面向程序化调用方的 JSON-RPC 服务，与面向跨生态标准化代理协议的 `acp` 各司其职。

## 怎么跑

```sh
# 产品 bin（launcher profile）
dsh --profile sdk
```

sdk 是 `PROFILE_TEMPLATES` 中的一个名字（`dsh-base` + `dsh-sdk-app`）。走 bundle 层叠。源码启动走 `pnpm dsh --profile sdk`。

协议方法面与对调用方的保证见 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)；本页只写 profile 组合与启动。

## 组合构成

`dsh-sdk-app` bundle 是叠在 `dsh-base` 上的协议扩展层，`cordis.patch.yml` 在调整基础行为的同时补齐 Office 与桌面同款原语：

| 改动 | 内容 |
|------|------|
| `system-prompt` override | 只设 `personaPrefix`（`You are a coding agent powered by the {{model}} model.`）（`packages/bundle/sdk-app/cordis.patch.yml:3-6`）。shipped 组合不设 `personaSuffix`；执行目录由 `ctx.workingDirectory` 作必需用户上下文供给（升级指南 [`working-directory`](../../docs/upgrade-guide/v0.2.1-alpha.1/working-directory/guide.md)） |
| `session-title-llm` `disabled: true` | stdout 只归 JSON-RPC 协议，标题生成关掉 |
| `hmr` `disabled: true` | 协议开始后不做运行时 patch 重载（`packages/bundle/sdk-app/cordis.patch.yml:23-24`） |
| `tool-plugin-manager` `disabled: false` | 放开 plugin-manager 模型工具（`:26-27`；base 中默认 `disabled: true`） |
| `insert` | `sdk-app-startup`（带 `config: { profile: sdk }`，`:12-15`）+ `sdk-jsonrpc-server`（协议处理器，bundle `inject: [sdkAppStartup, loader]`）+ Office 组合（`office-kit` `:36-39`、`tool-document` `:42-43`、`workspace-dependencies` `:45-49` 仅在 `DSH_PRIMARY_RUNTIME` 非空时启用、`skill-office` `:51-54` 常驻加载并按 `DSH_PRIMARY_RUNTIME` 在 `workspace-dependencies` 与 `user` 环境间切换）+ 桌面同款工具与通信行（`connection`、`file-upload`、`workspace`、`schedule`、`time-context`、`tool-schedule`、`tool-ask-user`、`present`、`file-reference-local`、`deliverable-file-references`，`:57-87`） |

`sdk-app-startup` 的 `profile` config 只影响 `dsh --profile <name> --help` 打印的命令语法，不改变组合（`packages/bundle/sdk-app/src/index.ts:25`、`:30`、`:38-45`）。

**sdk 的工具面较 base 更宽**：`dsh-sdk-app` 没有禁用任何 base 工具行——bash / sandbox / web / goal / plan / skill 全部从 `dsh-base` 继承（`working_directory` 工具已删除，cwd 行改由 `working-directory-context` 提供）；base 默认暴露 `web_fetch`（`packages/bundle/base/cordis.patch.yml:464-508`，`tool-web` 在 `:504-508`），sdk 工具面随之继承；同时 sdk 自持并打开了 `tool-plugin-manager`、`tool-document`、`load_workspace_dependencies`（`packages/bundle/sdk-app/cordis.patch.yml:45-49`，工具在 `packages/skill/tool-workspace-dependencies/src/index.ts:295`）、`tool-schedule`、`tool-ask-user`、`present`，以及 `cordis-host-runner` + `tool-cordis`（0.3.0 新增，提供 `cordis_inspect`）（`sdk-app/cordis.patch.yml:26-123`）。**`str_replace_editor` 不在这份清单里**：base 的默认编辑器面是 `read` / `write` / `edit`（`tool-fs`）；包 `@deepseek-ai/dsh-tool-str-replace-editor` 仍在，任何组合（含 sdk）想要它都必须显式 `insert`（仓库里的显式例子是 `snapshots/sdk/persistent-tools/cordis.yml:6-7`）。真正把工具面收窄到三个工具（持久 shell + `read_image` + `working_directory`——后者在 0.3.0 已从工具面移除，改由 `working-directory-context` 提供 cwd 行）的是 [`sdk-minimal`](./04-sdk-minimal.md)，它是唯一不叠 base 的 profile。

## 进程模型

```
dsh --profile sdk
  → runProfile → composeProfile → boot()
  → sdk-jsonrpc-server 插件 apply
    → 创建 JsonRpcLineTransport(process.stdin, process.stdout)
    → 创建 HarnessSdkJsonRpcServer
    → 在 transport 上等 JSON-RPC 请求
  → initialize: 等 loader 树结算，返回 serverInfo
  → session/prompt: queue 消息，立刻返回 messageId
  → session/resume / session/wait / session/working-directory/get|set: 按需分发（方法面见 surfaces/02）
  → 推送所有 session.event / session.status 通知（另发 subagent.started / subagent.finished，后者仅 local）
  → shutdown: flush 响应，dispose 根 ctx，exit 0
  → EOF / SIGTERM / SIGINT: dispose 根 ctx，exit
```

## 独特之处

- **stdout 是纯数据管道**：任何 stdout logger 都会污染协议帧。诊断只能走 stderr。
- **协议层接线**：bundle `inject: [sdkAppStartup, loader]`；server 按 sessionId get-or-create agent，经 `ctx.agents` 驱动。
- **推送全部耐久事实**：事件映射、子 Session 通知与 `local` 过滤的单点在 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)；本页只记它是 sdk-app 的组合后果。
- **`initialize.maxTokens`** 可变成 SDK 创建的 agent 及其后代的输出上限。
- **无 per-prompt 结果**：`session/prompt` 立刻返回 `messageId`（inbox 准入 id），不等 idle。自动化区间由客户端自己定义。
- **startup-only 重载**：协议开始后 patch 重载会打散生命周期。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/sdk/server/src/index.ts` | JSON-RPC server 插件 |
| `packages/sdk/server/src/server.ts` | `HarnessSdkJsonRpcServer` 协议处理器 |
| `packages/sdk/protocol/` | 协议类型、传输层 |
| `packages/sdk/client/` | TypeScript 客户端 |
| `packages/bundle/sdk-app/cordis.patch.yml` | SDK 应用的 bundle 组合 |
| `packages/bundle/sdk-app/src/index.ts` | `sdk-app-startup` 的 `profile` config 与 `--help` 命令语法 |
| `_digested/surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md` | ACP vs JSON-RPC 协议保证对照 |
