# sdk-minimal — JSON-RPC 极简变体

## 一句话

`sdk-minimal` 是 SDK 的极简独立树变体，工具面大幅收窄，由 Python SDK 的极简示例与 sdk-minimal smoke 场景显式选用（**SDK 的默认 profile 仍是 `sdk`**，`dsh --profile sdk-minimal`）。模型看到的工具面收窄到一个由平台选定的持久 shell（非 win32 → `persistent-bash`；win32 → `persistent-pwsh`）加 `read_image`，工作目录由 `working-directory-context` 注入模型请求，以 [`scripts/snapshots/python-sdk-single-exe/minimal/`](../../scripts/snapshots/python-sdk-single-exe/minimal/) 的 model-visible 快照为准；没有 subagent、skill、todo、web search。

**为什么单独设这一形态**：绝大多数 CLI profile 都从 `dsh-base` 继承几十条默认插件行再做局部开关；当外挂场景或轻量运行时只想验证「持久 shell + 最小上下文」而不想把整套工具/检索/委派生态都背上时，靠在 `base` 上逐行写 `disabled` 会既脆弱又难审计。`sdk-minimal` 与面向外部 MCP 宿主的 [`cua-mcp`](./08-cua-mcp.md) 是全仓仅有的两个**不叠 `dsh-base`、独立从零 insert 一棵窄树**的 profile，也是理解「如何脱离默认大套件单独配小运行时」的最佳对照。

## 怎么跑

```sh
# Python SDK 捆绑运行时的 keyless smoke（python/development.md）
uv run --project python/sdk python scripts/smoke-python-runtime.py \
  --scenario sdk-minimal --exe dist-exe/deepseek-harness-sdk-runtime-macos-arm64

# 直接通过 profile
dsh --profile sdk-minimal
```

`sdk-minimal` 是 `PROFILE_TEMPLATES` 中的一个名字（只挂 `@deepseek-ai/dsh-sdk-minimal` 一个 bundle，`packages/util/official-bundles/src/bundles.ts`）。它不叠 `dsh-base`：`dsh-sdk-minimal` bundle 的 `cordis.patch.yml` 是一个单次 `insert`，自己持有完整（虽已收窄）的工具树，且不包含 `hmr` 行。这棵树挂载 DeepSeek 认证与适配器、受限文件面、目录上下文、持久化数据层与持久 shell。

## 组合构成

`packages/bundle/sdk-minimal/cordis.patch.yml` 是完整的 standalone 组合，按文件顺序列出全部行：

| id | 插件 | 作用与关键配置 |
|----|------|----------------|
| `sdk-app-startup` | `@deepseek-ai/dsh-sdk-app` | 带 `config: { profile: sdk-minimal }`；该 config 只用于 `dsh --profile <name> --help` 的命令语法渲染 |
| `sdk-jsonrpc-server` | `@deepseek-ai/dsh-sdk-jsonrpc-server` | `inject: [sdkAppStartup, loader]`，JSON-RPC 协议处理器，`maxTokensAsSuccess: false` |
| `deepseek-llm-api-extensions` / `session-log-deepseek` / `plugin-package-inventory-deepseek` | `@deepseek-ai/dsh-deepseek-llm-api-extensions` / `@deepseek-ai/dsh-session-log-deepseek` / `@deepseek-ai/dsh-plugin-package-inventory-deepseek` | DeepSeek 专属的请求扩展、会话日志元数据与插件清单行，只在这份独立树里显式自持 |
| `deepseek-auth` | `@deepseek-ai/dsh-deepseek-auth` | 为 `llm-deepseek` 提供请求级 API key 授权服务 |
| `llm-deepseek` | `@deepseek-ai/dsh-llm-deepseek-api-key` | LLM 适配器，配 `apiKeyEnv: DEEPSEEK_API_KEY`、`defaultContextWindow`（`DSH_CONTEXT_WINDOW` 缺省 `1000000`）、`streamIdleTimeoutMs: 172800000`；模型选择不在 bundle——Python 示例脚本把它作 `--model` 默认值（`python/sdk/examples/minimal.py`） |
| `sandbox` | `@deepseek-ai/dsh-sandbox-local` | 本地沙箱提供方 |
| `filesystem` / `attachment-local` / `tool-fs` | `@deepseek-ai/dsh-fs-local` / `@deepseek-ai/dsh-attachment-local` / `@deepseek-ai/dsh-tool-fs` | 受限文件服务 + attachment store + 只暴露 `read_image` 的 `tool-fs`（`read` / `write` / `edit` 均为 `false`，`readImage: true`） |
| `working-directory` / `working-directory-context` | `@deepseek-ai/dsh-working-directory` / `@deepseek-ai/dsh-working-directory-context` | `ctx.workingDirectory` seam 与模型请求的当前目录上下文行（`Session.header.cwd` 只留原始项目身份） |
| `session-projection` | `@deepseek-ai/dsh-session-projection` | 共享投影注册表，`sandbox-policy` 与 `terminal-bash` 通过它的 units 折叠 sandbox-mode 状态，并把它作为硬注入 |
| `token-meter` / `compaction-basic` / `image-offload` | `@deepseek-ai/dsh-token-meter` / `@deepseek-ai/dsh-compaction-basic` / `@deepseek-ai/dsh-compaction-image-offload` | token 计量、基础压缩与图像卸载 |
| `sandbox-policy` | `@deepseek-ai/dsh-sandbox-policy` | `mode: danger-full-access`、`workspaceRoot: !!js process.cwd()` |
| `subprocess` | `@deepseek-ai/dsh-subprocess-local` | 子进程管理 |
| `pty` | `@deepseek-ai/dsh-terminal` | 持久 PTY |
| `terminal-bash` / `terminal-pwsh` | `@deepseek-ai/dsh-terminal-bash` | win32 平台孪生行：`disabled: !!js process.platform === 'win32'` / `!== 'win32'`，各带 `timeoutMs: 300000`（pwsh 侧另有 `shellDialect: pwsh`） |
| 内核块 | 见右 | 显式逐行自持：`timer`、`llm`、`session`、`session-title`、`system-prompt`（`includeHarnessIdentity: false`、`includeRuntimeContext: false`、`personaPrefix` 取 `DSH_SYSTEM_PROMPT` 缺省 `'You are a helpful software engineer assistant.'`）、`tools`、`tool-registry-native`、`mcp-resources`、`agent`、`llm-retry`、`jobs`、`agent-loop` |
| `persistent-bash` | `@deepseek-ai/dsh-tool-bash-persistent` | 非 win32 的持久 bash shell（5 分钟 timeout，状态跨命令保持） |
| `persistent-pwsh` | `@deepseek-ai/dsh-tool-pwsh-persistent` | win32 的持久 PowerShell（5 分钟 timeout） |
| `sessions` / `session-data-persisted` / `session-checkpoint-policy` | `@deepseek-ai/dsh-session-persistence-jsonl` / `@deepseek-ai/dsh-session-data-persisted` / `@deepseek-ai/dsh-session-checkpoint-policy` | 无压缩 JSONL 持久化（`root: dshHomePath('sessions')`，`compression: none`）、Agent 工厂所用的持久化 `SessionData` 层与回合前 durability 检查点 |

两行持久 shell 的 `description` 给出**不一致的网络说明**：bash 侧写「Network access depends on the task environment. Prefer configured mirrors/proxies when they are available.」，pwsh 侧写「You don't have access to the internet via this tool.」——同一组合里模型按平台读到相反的网络预期，这是当前组合的已知文案不一致。

`tool-str-replace-editor` 不在 minimal 组合里：它提供第二个文件改写接口，并把完整 schema 塞进每次 minimal 请求，而 shell 已经能查文件、改文件；`fs-local` 以 `filesystem` 行在树里，供 `working-directory` 与只开 `read_image` 的 `tool-fs` 使用。

> **共享 `$DSH_HOME` 警戒**：本组合将 `sessions` 设为 `compression: none`，因此不要与写入 zstd 压缩会话日志的 profile（如 [`cua-mcp`](./08-cua-mcp.md) 或其他默认压缩 profile）共用同一个 `$DSH_HOME/sessions` 目录。

## 与 sdk 的差异

| 维度 | sdk | sdk-minimal |
|------|-----|-------------|
| 组合基底 | `dsh-base` + `dsh-sdk-app` | 独立树（仅 `dsh-sdk-minimal`，不叠 `dsh-base`） |
| `maxTokensAsSuccess` | 默认 `true`（`DSH_MAX_TOKENS_AS_SUCCESS` 控制） | `false` |
| `tool-bash` | 普通 foreground bash | 平台选定的持久 shell（PTY，5 分钟） |
| 模型可见工具面 | base 的完整工具面 + sdk 扩展工具 | 平台选定的持久 shell + `read_image`（以 model-visible 快照为准） |
| `tool-fs` | `read` / `write` / `edit` / `read_image` 完整工具 + `tool-fs-search` | 有行但只开 `readImage`（`read` / `write` / `edit` 均为 `false`），即只暴露 `read_image`；文本读写一律走 shell |
| `str_replace_editor` | **无**（不在 shipped 组合；要它必须显式 `insert`） | **无**（同上） |
| 文件系统服务 | 有（base 的 `fs-sandbox`、`fs-observation-policy`） | 有 `filesystem`（`fs-local`）与 `attachment-local`，但没有 `fs-sandbox` / `fs-observation-policy` 这两层策略 |
| `subagent` / `tool-todo` | 有 | **无** |
| `compaction` | `compaction-basic` + `tool-result-pruner` + `image-offload` | `compaction-basic` + `image-offload` |
| `sandbox` 策略 | 继承 base：`sandbox-policy` 默认 `workspace-write` | `danger-full-access`（同时挂 `fs-local` 作受限文件服务） |
| `session-checkpoint` / `token-meter` | 有 | 有（`session-checkpoint-policy`、`token-meter`） |
| JSONL 压缩 | 默认 zstd 压缩 | `compression: none` |
| 系统提示词 | 只有 `personaPrefix`（shipped 组合不设 `personaSuffix`） | 只有 `personaPrefix`，`DSH_SYSTEM_PROMPT` 覆盖，缺省 `"You are a helpful software engineer assistant."`；不设 suffix |
| `includeHarnessIdentity` / `includeRuntimeContext` | 默认 `true` | 均为 `false` |

## 独特之处

- **Python SDK 极简示例与 sdk-minimal smoke 显式选用的组合**：`scripts/smoke-python-runtime.py` 的 `sdk-minimal` 场景把 model-visible 输出钉在 `scripts/snapshots/python-sdk-single-exe/minimal/model-visible.json`（win32 对应 `minimal/win-x64/model-visible.json`）。Linux/macOS 的请求各广告 `bash`、`read_image`，win-x64 各广告 `pwsh`、`read_image`；系统段只有 `You are a helpful software engineer assistant.`。SDK 的默认 profile 不是它，而是 `sdk`（`python/sdk` 的默认值；`sdk-minimal` 由示例与 smoke 显式选择）。
- **工具面最窄的 Agent Profile**：模型只看到一个平台选定的持久 shell，加上 `read_image` 一个不带文件改写权的工具。
- **`danger-full-access`**：没有沙箱保护，仅用于 disposable checkout 或容器。`workspaceRoot: !!js process.cwd()` 仍成立——它只是 `sandbox-policy` 的根；`filesystem`（`fs-local`）在树里，但仍没有文件改写工具，也没有 `fs-sandbox` / `fs-observation-policy` 策略层。
- **持久 PTY**：bash / pwsh 状态跨命令保持（`cd` 后 pwd 仍在新目录），5 分钟 timeout。
- **`maxTokensAsSuccess: false`**：token 限制的 turn 报错而不软成功。
- **内核行显式化、无 `hmr` 行**：不像 base-backed profile 那样靠 `dsh-base` 提供 `timer` / `llm` / `session` / `agent` / `agent-loop` 等服务行，这份组合逐行自持，只省略它不用的可选 producer。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/bundle/sdk-minimal/cordis.patch.yml` | 极简独立树组合定义 |
| `packages/bundle/sdk-minimal/package.json` | 依赖清单（含 `deepseek-auth`、`session-data-persisted`、`filesystem`、`attachment-local`、`tool-fs`、`working-directory`、`working-directory-context`、`token-meter`、`compaction-basic`、`image-offload`、`mcp-resources`、`tool-registry-native`、`session-checkpoint-policy`；不含 `fs-sandbox` / `fs-observation-policy` / `tool-str-replace-editor`） |
| `packages/bundle/sdk-app/src/index.ts` | `sdk-app-startup` 的 `profile` config 与 `--help` 命令语法 |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES['sdk-minimal']` |
| `scripts/smoke-python-runtime.py` | smoke 测试（含 `minimal/model-visible.json` 快照） |
| `scripts/snapshots/python-sdk-single-exe/minimal/` | model-visible 快照（每请求广告的工具清单；含 `win-x64/`） |
| `python/development.md` | 开发说明 |
| `_digested/surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md` | ACP vs JSON-RPC 协议保证对照 |

依据 note（均在 `archived/`）：[`2026-09-03-minimal-profiles-persistent-shell-only`](../../.agents/notes/archived/simplification/2026-09-03-minimal-profiles-persistent-shell-only.md)、[`2026-09-05-base-default-file-editor`](../../.agents/notes/archived/simplification/2026-09-05-base-default-file-editor.md)、[`2026-08-11-minimal-profiles-bare-two-tool-runtime`](../../.agents/notes/archived/feature/2026-08-11-minimal-profiles-bare-two-tool-runtime.md)；[`2026-08-24-standalone-sdk-minimal-profile`](../../.agents/notes/archived/architecture/2026-08-24-standalone-sdk-minimal-profile.md) 与 [`2026-08-23-python-sdk-dsh-profile-runtime`](../../.agents/notes/archived/architecture/2026-08-23-python-sdk-dsh-profile-runtime.md) 同样只作历史。目录上下文收编见升级指南 [`working-directory`](../../docs/upgrade-guide/v0.2.1-alpha.1/working-directory/guide.md)。
