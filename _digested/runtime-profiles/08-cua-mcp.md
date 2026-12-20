# cua-mcp — 独立 Computer Use MCP stdio 服务

## 一句话

`dsh --profile cua-mcp` 启动一个**不叠 `dsh-base` 的独立树** MCP stdio 服务器（服务名 `dsh_cua`），向 Codex、Claude Code 等外部 MCP 客户端直接暴露原生 macOS / Windows Computer Use 能力（`cua_get_api_reference`、`cua_run_code`、`cua_reset`）；由外部宿主自有模型驱动，本进程**不挂载任何模型适配器，也不运行任何模型回合**。

**为什么单独设这一形态**：外部 Agent 宿主（如 Codex、Claude Code 或其他 MCP 客户端）已经拥有自己的模型循环、提示词和会话管理，只想把 DSH 成熟的原生桌面观测与 TypeScript 持久程序执行能力（`cua_run_code`）作为标准 MCP 工具接入。如果强行叠在 `dsh-base` 上，不仅会背负 LLM 适配器、检索、委派、遥测、HMR 等完全无用的子系统，还会因缺少模型凭据或冗余插件引入启动脆弱面。`cua-mcp` 因此与 [`sdk-minimal`](./04-sdk-minimal.md) 并列为全仓仅有的两个**独立树（standalone）profile**：从空根开始只 insert Computer Use 程序执行与 MCP 投影所需的最小闭合依赖。

> 源码核验入口：`packages/computer-use/cua-mcp/{package.json,README.md,cordis.patch.yml}`、`packages/computer-use/cua-mcp/src/{index,server,consent,projection}.ts`、`packages/util/official-bundles/src/{bundles,plugin-manager}.ts`。

## 怎么跑

```sh
# 产品 bin（首次运行自动在 $DSH_HOME/profiles/cua-mcp 初始化，无 pnpm / 网络访问）
dsh --profile cua-mcp

# 无人值守客户端（如不支持 MCP elicitation 的客户端或自动化流水线）
DSH_CUA_CONSENT=allow dsh --profile cua-mcp

# 指定程序运行与 workspace-write 沙箱的绝对工作目录
DSH_CUA_WORKSPACE=/absolute/path/to/work dsh --profile cua-mcp
```

Python 运行时 wheel 同样自带该安装，可通过 `resolve_bundled_launch_args()` 加 `["--profile", "cua-mcp"]` 作为外部 MCP 客户端的 stdio 命令。源码仓构建后可用 `node <checkout>/apps/cli/lib/bin.js --profile cua-mcp` 或 `pnpm dsh --profile cua-mcp`。

**禁止与 `dsh-base` 混装**：`packages/computer-use/cua-mcp/cordis.patch.yml` 刻意沿用了与 `dsh-base` 相同的行 id（如 `session`、`session-persistence-jsonl`、`storage`、`subprocess`、`sandbox-policy`、`tools`、`agent`、`agent-loop`），方便 profile/home patch 沿用同一套行名。将 `@deepseek-ai/dsh-cua-mcp` 加入 base-backed profile 会导致同名行 id 冲突——这也是该包被列入 `HIDDEN_BUNDLES`（`packages/util/official-bundles/src/plugin-manager.ts`）、在 Plugins 页面隐藏的原因。

## 独立树组合构成

`PROFILE_TEMPLATES['cua-mcp']` = `['@deepseek-ai/dsh-cua-mcp']`（`packages/util/official-bundles/src/bundles.ts`）。`cordis.patch.yml` 在空根上单次 `insert` 整棵树，**没有 `hmr` 行、没有模型适配器、没有 Web/HTTP 服务、没有遥测行**：

| 分组 | 行 id | 插件包 | 作用与关键配置 |
|------|------|--------|----------------|
| 会话与附件 | `session`、`session-persistence-jsonl`、`session-data-persisted`、`session-projection`、`attachment-local`、`working-directory` | `dsh-session-store`、`dsh-session-persistence-jsonl` 等 | 为单连接独占的 Agent 保存嵌套 `tool/ptc-dispatch` 事件与截图附件；日志落 `$DSH_HOME/sessions`（默认 zstd 压缩） |
| 持久化授权存储 | `storage`、`storage-json`、`storage-domain` | `dsh-storage*` | 落盘 `$DSH_HOME/storages`，保存原生 provider 的永久应用授权（如 `Always allow` / `Always deny`） |
| 程序执行沙箱 | `subprocess`、`sandbox`、`sandbox-policy`、`approval`、`fs-sandbox` | `dsh-subprocess-local`、`dsh-sandbox-*`、`dsh-user-approval`、`dsh-fs-sandbox` | 为专用 CUA 程序进程施加与 CLI 相同的文件写边界；`mode` 取 `DSH_PERMISSION_MODE ?? 'workspace-write'`，`workspaceRoot` 同 `workspace`；`approval.policy` 在 `danger-full-access` 下为 `'never'`，否则 `'ask'` |
| 工具与 Agent 外壳 | `tools`、`tool-registry-native`、`system-prompt`、`user-questions`、`llm`、`agent`、`agent-loop` | `dsh-tools`、`dsh-llm`、`dsh-agent`、`dsh-agent-loop` 等 | 通过 `agent-loop` 工厂创建单连接 Agent 供工具注册与作用域挂载；`llm` hub **不挂任何适配器**（无模型回合可运行）；`system-prompt` 设 `personaPrefix: ''` |
| 空预设占位 | `cua-mcp-presets`、`cua-mcp-preset` | `dsh-agent-preset-registry`、`dsh-agent-preset` | 注册表默认选 `cua-mcp`（`plugins: []`），使原生 provider 按 `agentPreset: ptc` 规则为该连接 Agent 注册 `cua_run_code` 且不混入任何其他模型工具 |
| 原生 CUA 栈 | `cua-mcp-computer-use`、`cua-mcp-provider`、`cua-mcp-provider-windows` | `dsh-computer-use`、`dsh-cua-macos`、`dsh-cua-windows` | 按宿主平台条件启用（非 `darwin` / 非 `win32` 自动 disabled）；设 `agentPreset: ptc` 与固定 `screenshotTarget: { longEdge: 2048, maxBytes: 2097152 }`（无模型路由可推导图像目标） |
| MCP stdio 前端 | `cua-mcp` | `@deepseek-ai/dsh-cua-mcp` | 解析命令行与 `--help`，配置 `consent`（`DSH_CUA_CONSENT ?? 'elicit'`）与 `workspace`（`DSH_CUA_WORKSPACE ?? dshHomePath('cua-mcp', 'workspace')`） |

> **共享 `$DSH_HOME` 警戒**：`session-persistence-jsonl` 在此使用默认 zstd 压缩写入 `$DSH_HOME/sessions`；切勿与关闭压缩的 profile（如 `sdk-minimal` 的 `compression: none`）共用同一个 `$DSH_HOME`，否则后者查询会话目录会失败。

## MCP stdio 传输与三件工具

`packages/computer-use/cua-mcp/src/index.ts` 在 `appReady` 提交就绪后先创建绝对路径工作目录（`prepareWorkspace`；相对路径或不可创建时写 stderr 并以退出码 1 结束），再通过 `createCuaMcpServer`（`src/server.ts`）创建连接独占的 Agent 并接入 `StdioServerTransport`。stdout **独占 MCP JSON-RPC 帧**，任何诊断只写 stderr。

低阶 MCP `Server`（`name: 'dsh_cua'`，`capabilities.tools.listChanged: false`）在 `tools/list` 与 `tools/call` 上提供三个工具：

| MCP 工具名 | 来源与属性 | 行为契约 |
|------------|-----------|---------|
| `cua_get_api_reference` | 服务器静态定义（readOnly、idempotent） | 通过 `ctx.systemPrompt.assemble({ scope: agent })` 读取原生 provider 注册的 `CUA_PROMPT_SECTION_NAME` 文档段；无参数、不触碰桌面、不排队（程序运行中也可响应）；无活跃 provider 时与 `cua_reset` 一样返回 MCP `isError: true` 的纯文本失败结果（说明当前 Host 无可用 Computer Use provider，并非带错误码的 `NO_PROVIDER` 线协议错误） |
| `cua_run_code` | 每次 `tools/list` 动态投影 `ctx.tools.get('cua_run_code', agent)`（destructive、openWorld） | 在独立持久化 Node PTC 运行时（`ctx.cuaPrograms`，不依赖 `dsh-base` 的 `ptc-runtime`）中以 TypeScript REPL 语义执行使用全局 `cua` 对象的程序；请求按连接串行排队；投影时剥离并运行前拒收 `sandbox_permissions` / `justification`（MCP 不开放沙箱提权，文件沙箱由启动期 `DSH_PERMISSION_MODE` 决定）；通过 `agent.runMaintenance` + `ctx.agents.withInitiator` 调 `ctx.tools.execute` 执行，经 `projection.ts` 把 `inspect(...)` 文本与按 `screenshotRequestTarget` 缩放的内联截图原样返回 |
| `cua_reset` | 服务器静态定义（idempotent） | 绕过调用队列：先 `agent.cancel` 中止正在运行的程序，再调 `ctx.cuaPrograms.release(agent)` 销毁持久程序进程（清空变量、import 与窗口对象），等 `agent.whenIdle()` 后应答；**保留**连接 Agent、原生 helper 连接与已授予的应用同意；并发 reset 共享同一次释放，新到达的 `cua_run_code` 等待 reset 完成 |

在非 macOS / 非原生 Windows 宿主（含 WSL）或原生 provider 激活失败时，进程仍能启动，但 `tools/list` 只返回 `cua_get_api_reference` 与 `cua_reset`（调用均报告缺失 provider），调用 `cua_run_code` 报 `unknown tool`（失败原因见 stderr）。

## 同意转发（Consent）与系统权限

`packages/computer-use/cua-mcp/src/consent.ts` 通过 `ctx.on('user-questions/request', createConsentAnswerer(...))` 拦截连接 Agent 的应用与指针授权提问：

| `consent` 模式 | 环境变量 | 行为 |
|---------------|---------|------|
| `elicit`（默认） | `DSH_CUA_CONSENT=elicit` | 检查客户端是否声明 `elicitation` 能力（MCP 2025 表单模型），将提问与选项标签转发为 `server.elicitInput`；客户端 `accept` 校验所选标签、`decline` 对应拒绝、`cancel` 转为 `ASK_CANCELLED`；若客户端不支持 elicitation，返回可操作错误并提示改用 `DSH_CUA_CONSENT=allow` |
| `allow` | `DSH_CUA_CONSENT=allow` | `approveAll` 对所有 `intent.kind === 'approval'` 的请求自动选择批准标签（当次会话生效，无需人工交互）；非审批类提问仍经 `next()` 委派 |

宿主系统权限仍由各自原生 provider 管理（本 profile 无 Web 权限设置页）：
- **macOS**（`@deepseek-ai/dsh-cua-macos`）：首次启动准备签名 helper（安装版为 `DSH Computer Use.app`，源码版为 `DSH Computer Use Dev.app`），需在系统设置 → 隐私与安全性中授予「辅助功能」与「屏幕录制」权限；锁屏时操作报 `SESSION_LOCKED`。
- **Windows**（`@deepseek-ai/dsh-cua-windows`）：使用原生 `.NET` helper（`dsh-cua-windows.exe`；ARM64 可在 profile patch 的 `cua-mcp-provider-windows` 行覆写 `helperPath` 并重申其余 config 字段）。

## 进程模型

```text
dsh --profile cua-mcp
  → loadProfile → 独立装入 ['@deepseek-ai/dsh-cua-mcp'] + user patch + --patch（不叠 dsh-base，无 hmr）
  → boot() → 挂载最小会话/存储/沙箱/工具/Agent/空预设/原生 CUA provider 树
  → cua-mcp apply:
      → parseCmdline（--help 直接退出，不占 stdio）
      → exitOnStdinEnd（stdin EOF 触发 launcher 有界关机）
      → appReady.onReady:
          → prepareWorkspace(config.workspace)
          → createCuaMcpServer: 创建单连接 Agent + 注册 user-questions 同意应答器 + 绑定 tools/list & tools/call
          → server.connect(new StdioServerTransport())
  → 客户端通过 stdio MCP JSON-RPC 调 cua_get_api_reference / cua_run_code / cua_reset
  → 客户端关闭 stdin / SIGTERM / SIGINT:
      → abort lifetime → 释放持有的键鼠输入 → 等待 reset 与队列结算 → dispose Agent & 原生连接 → exit
```

## 独特之处与不变量

- **不叠 `dsh-base`、无 `hmr` 行**：配置在启动期固定，变更需重启 MCP 服务器；也因此启动期零模型凭据、零网络请求。
- **一连接一 Agent，但零模型回合**：借用 Agent 作用域承载工具注册、权限存储、工作目录与嵌套 `tool/ptc-dispatch` 日志，但 `llm` 上无任何适配器，根工具调用本身不写入 `tool/call` 事件（调用历史归外部 MCP 宿主）。
- **持键清理与维护活动**：`cua_run_code` 作为 `agent.runMaintenance` 运行，因此 Agent 销毁时会先取消并等待嵌套调用结算；程序失败、收到请求取消、`cua_reset` 或连接关闭都会调用 `cuaPrograms.releaseInputs(agent)` 释放按住的键鼠输入（但成功返回后若客户端暂停思考，持键会保持直到显式松开或后续清理）。
- **工具准入与列表严格一致**：`tools/call` 仅放行 `cua_get_api_reference`、`cua_reset` 与当前列出的 `cua_run_code`，任何额外注册在 Agent 上的工具均不可经 MCP 暗中调用。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/computer-use/cua-mcp/cordis.patch.yml` | 独立树完整组合定义 |
| `packages/computer-use/cua-mcp/package.json` | 显式依赖闭包与 optionalDependencies（`dsh-cua-macos` / `dsh-cua-windows`） |
| `packages/computer-use/cua-mcp/README.md` | Codex / Claude Code 接入示例、配置、Model Experience 与已知限制 |
| `packages/computer-use/cua-mcp/src/index.ts` | 插件入口、`Config` schema、`prepareWorkspace` 与 `StdioServerTransport` 接线 |
| `packages/computer-use/cua-mcp/src/server.ts` | `createCuaMcpServer`、三件 MCP 工具、串行队列、`cua_reset` 与维护活动 |
| `packages/computer-use/cua-mcp/src/consent.ts` | `createConsentAnswerer`、`approveAll` 与 `elicitAnswer` |
| `packages/computer-use/cua-mcp/src/projection.ts` | `projectToolResult`（文本与延迟截图上下文转 MCP 结果） |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES['cua-mcp']` 模板定义 |
| `packages/util/official-bundles/src/plugin-manager.ts` | `HIDDEN_BUNDLES`（禁止在插件页混入 base-backed profile） |

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
