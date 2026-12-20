# sdk-preset — 带会话级 Agent Presets 的 JSON-RPC SDK 服务

## 一句话

`dsh --profile sdk-preset` 在完整 SDK 应用之上再叠一层 `@deepseek-ai/dsh-sdk-preset`，让进程外 JSON-RPC SDK 客户端（TypeScript / Python）无需拉起 HTTP 服务或浏览器 UI，就能以与 Web / Desktop **完全同源的五套 Agent Preset**（`standard`、`chat`、`ptc`、`minimal`、`cordis`）组合每个 Session，并开启与 Web 同款的运行时配置热重载（HMR）。

**为什么单独设这一形态**：标准的 [`sdk`](./03-sdk.md) profile 把所有模型可见工具固定挂在 Host 平面、且禁用 HMR，适合追求固定工具面的脚本化调用；但测评、自动化回归或嵌入式产品若希望 SDK Agent 复现 Web/Desktop 的各档 Preset（如 `standard`、`chat`、`ptc`、`minimal`、`cordis`）以及运行时启用插件的效果，又不愿背上 HTTP/浏览器前端栈，就需要一条把 agent 平面行收进预设、同时保留 JSON-RPC stdio 传输的专用组合。单设 `sdk-preset` 既不破坏 `sdk` 的 Host 平面向后行为，又以代码生成与对等门禁保证与 Web 预设逐行一致。

> 源码核验入口：`packages/bundle/sdk-preset/{package.json,README.md,cordis.patch.yml,presets/*.patch.yml}`、`scripts/gen-sdk-preset-patches.ts`、`packages/sdk/server/src/server.ts`。

## 怎么跑

```sh
# 直接以 CLI launcher 启动
export DSH_HOME=/absolute/path/to/dsh-home
dsh --profile sdk-preset

# 导出完整默认配置（便于查看或改写 preset-<id> 的完整 config）
dsh --profile sdk-preset --dump-default-config
```

SDK 客户端在配置中显式指定 `profile`：Python 传 `HarnessConfig(profile="sdk-preset")`，TypeScript 传 `profile: 'sdk-preset'`。协议方法面、认证、权限与 Session 存储同 [`sdk`](./03-sdk.md) 及 [`../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md`](../surfaces-entrypoints/02-acp-and-jsonrpc-protocol-guarantees.md)。

通过启动 patch 改写默认预设（新创建 Session 默认挂载 `standard`）：

```yaml
- id: agent-preset-registry
  config:
    default: ptc
```

## 三层 Bundle 组合

`PROFILE_TEMPLATES['sdk-preset']` = `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-sdk-app', '@deepseek-ai/dsh-sdk-preset']`（`packages/util/official-bundles/src/bundles.ts`）。

| 层 | 从哪里来 | 作用 |
|----|---------|------|
| `dsh-base` | `packages/bundle/base/` | base-backed 共享核心插件 |
| `dsh-sdk-app` | `packages/bundle/sdk-app/` | JSON-RPC stdio 协议入口、Office 与桌面同款 Host 工具、MCP manager、Host inspect |
| `dsh-sdk-preset` | `packages/bundle/sdk-preset/` | 重开 HMR、插入 `subagent-model-selection-settings`、把 28 条 agent-plane 行从 Host 平面禁用、开启 `agent-preset-registry` 并附加 5 份生成的 `presets/*.patch.yml` |

`packages/bundle/sdk-preset/package.json` 的 `dsh.bundle.patch` 按固定顺序应用 6 份 patch：`./cordis.patch.yml` 之后依次是 `./presets/standard.patch.yml`、`./presets/chat.patch.yml`、`./presets/ptc.patch.yml`、`./presets/minimal.patch.yml`、`./presets/cordis.patch.yml`。

### `dsh-sdk-preset/cordis.patch.yml` 的关键改动

| 类别 | 行 id | 做了什么 |
|------|------|---------|
| CLI 帮助名 | `sdk-app-startup` | 设 `config.profile: sdk-preset`（仅影响 `--help` 命令语法） |
| **重开 HMR** | `hmr` | 覆盖 `dsh-sdk-app` 的 `disabled: true`，恢复与 `dsh-base` / `web` 相同的条件 `disabled: !!js "!ctx.get('profileContext')"` |
| 子代理路由配置 | `subagent-model-selection-settings`（insert） | 插入 `@deepseek-ai/dsh-tool-subagent/model-selection-settings`，与 Web 组合同 id，默认不授权任何子路由、供启动 patch 配置 |
| **禁用 28 条 Host 平面 agent 行** | 22 条来自 `dsh-base` + 6 条来自 `dsh-sdk-app` | 全部设 `disabled: true`，避免同一插件既在进程全局注册又在每个 Session 预设作用域里重复注册；底层的服务/注册表本身仍留在 Host 平面 |
| 开启预设注册表 | `agent-preset-registry` | `disabled: false`，`config.default: standard` |

被禁用并移入预设的 28 条 Host 平面行包括：
- **22 条 `dsh-base` 行**（与 `dsh-web-app` 禁用集完全相同）：`tool-plugin-manager`、`tool-bash`、`tool-pwsh`、`tool-jobs`、`tool-fs`、`tool-fs-search`、`skill-filesystem`、`tool-skill`、`command-goal`、`tool-goal`、`plan-mode`、`compaction-basic`、`command-compact`、`tool-result-pruner`、`tool-subagent-control`、`tool-subagent`、`tool-subagent-fork`、`workflow-ptc`、`tool-workflow`、`agent-instructions`、`tool-todo`、`tool-web`。
- **6 条 `dsh-sdk-app` 行**：`time-context`、`tool-schedule`、`tool-ask-user`、`present`、`tool-document`、`tool-cordis`。

### 预设声明的逐字同步与对等门禁

Cordis bundle 只能引用自己包内的 patch 文件，因此 `packages/bundle/sdk-preset/presets/*.patch.yml` 由生成器 [`scripts/gen-sdk-preset-patches.ts`](../../scripts/gen-sdk-preset-patches.ts)（`pnpm run gen-sdk-preset-patches`）从 `packages/bundle/web-app/presets/` 逐字生成（仅在顶部加一行溯源注释），并同步维护 `package.json` 的 `dsh.bundle.patch` 与 `files` 列表。预设声明的唯一事实源始终是 `dsh-web-app`。

五道门禁保障 `sdk-preset` 与 Web/Desktop 预设组合不漂移：

| 门禁 / 测试 | 所在路径 | 验证什么 |
|------------|---------|---------|
| `verify-sdk-preset-patches` | `scripts/gen-sdk-preset-patches.ts`（`--check`） | 拒绝过期副本、孤立文件、或过期的 `dsh.bundle.patch` / `files` 列表 |
| `verify-cordis-config` | `scripts/` | 拒绝某条预设子行同时在 Host 平面保持激活 |
| 首个模型请求对等 | `apps/cli/tests/profiles/sdk/preset-parity.expected.e2e.ts` | 逐套预设比对 SDK 与 Desktop Agent 的首个模型请求（仅排除浏览器独有的 `app:web-surface` / `harness:source`） |
| 组合行对等 | `apps/cli/tests/profiles/sdk/preset-config-parity.expected.e2e.ts` 与 `parity-exceptions.ts` | `--dump-config` 比对两组合，未登记例外的 Host 行差异直接失败 |
| 热重载与回放 | `apps/cli/tests/profiles/sdk/preset-live-reload.expected.e2e.ts` 与 `snapshots/sdk/preset-session-resume/snapshot.yml` | 验证回合中启用 bundle、连接中修改 preset、以及跨进程 resume 的 system prompt / tool schema |

## 预设生命周期、Chat 工具收窄与 Patch 边界

1. **会话级预设归属**（`HarnessSdkJsonRpcServer.createSession`，`packages/sdk/server/src/server.ts`）：
   - 新建 Session 时，服务端调用 `ctx.agentPresets.resolve()` 解析注册表默认预设（缺省 `standard`），写入 `Session.header`（`meta.agentPreset`）并在 `setup` 中挂载；
   - `session/resume` 时挂载日志中记录的预设（不受当前默认预设变化影响）；若历史日志未记录预设（如 `sdk` profile 写的会话），则挂载当前默认预设并在下一回合落盘记录；
   - 子代理继承父 Session 的预设；若默认预设或历史记录的预设未声明，请求直接失败，**绝不**静默回退到 Host 平面行。
2. **`chat` 预设的工具收窄**：与 Web 相同，`presets/chat.patch.yml` 在作用域内通过 `tool-registry-native` 的 `allow: [web_search, web_fetch]` 限制可见工具，并挂载 `optional-working-directory-context`（`required: false`）与 `persona.includeRuntimeContext: false`。因此即使 Host 平面额外注册了工具（如 MCP 客户端），`chat` 预设的 SDK Agent 也只能看到 `web_search` / `web_fetch`，调用其他工具名一律返回 `UNKNOWN_TOOL`；其余四套预设（`standard` / `ptc` / `minimal` / `cordis`）则会继承 Host 平面注册的全局工具。
3. **两类行的 Patch 规则**：
   - **Host 服务行**（模型适配器、MCP client、`sandbox-policy`、持久化、`llm-retry`、`action-cards`、`subagent-model-selection-settings`、`agent-preset-registry`）：按行 id 直接 patch，与 `sdk` 相同；
   - **预设子行**（`persona`、`tool-web`、`tool-subagent`、`compaction-basic` 等）：由于 patch 替换整段 `config`，必须针对声明行 `preset-<id>` 重申完整 `id`、`order` 与 `plugins` 列表（先用 `--dump-default-config` 导出再改写）。直接 patch 已禁用的 Host 同名行（如 `tool-web`）或 `system-prompt.personaSuffix` 不会影响预设 Agent。

## 进程模型与 HMR 不变量

```text
dsh --profile sdk-preset
  → loadProfile → 叠 dsh-base + dsh-sdk-app + dsh-sdk-preset（含 5 份 presets/*.patch.yml）+ user patch + --patch
  → boot() → 挂载 agent-preset-registry（default: standard）与 hmr（profileContext 在场即启用）
  → sdk-jsonrpc-server 监听 stdio JSON-RPC
  → initialize: 等 loader 结算 + startupWaitMs（MCP 首次连接）→ 返回 serverInfo
  → 首次 session/prompt / session/query / session/resume:
      → 按默认或日志记录的 presetId 挂载对应 Agent Preset 作用域
  → 运行中 plugin_manager 或 profile patch 变更 → hmr 串行重组：
      → 新增/禁用 bundle 工具从当前回合的下一步起生效
      → 修改 preset-<id> 声明对之后新建的 Session 生效（已运行 Session 保持启动时的组合）
  → shutdown / stdin EOF → 排空受管后代与会话 → dispose 根 ctx → exit
```

## 独特之处与已知边界

- **CLI 模板中除 `web` 外唯一同时开启 HMR 与会话级预设的 Profile**：`plugin_manager` 的变更返回 `applied`，并在同一回合的下一步立即反映到工具清单。
- **导致 `agent-loop` 重载的配置修改会销毁当前连接上的旧 Session**：例如修改 `system-prompt.includeHarnessIdentity` 会级联重启 `agent-loop`，正在跑的回合中止，后续请求报 `session agent was disposed outside the server`；之后新建的 Session 正常，旧 Session 可在重启后恢复。若需进程期内冻结配置，可在启动 patch 中将 `hmr` 设为 `disabled: true`。
- **单进程单默认预设**：SDK wire 协议本身不携带预设选择字段，同一进程新建的 Session 统一使用 `agent-preset-registry.config.default`。
- **与 `web` 的模型可见差仅有两处**：不注入浏览器专属的 `app:web-surface` / `harness:source` 上下文；`workspace-dependencies` 与 Office 技能的 Python 环境仅在设置 `DSH_PRIMARY_RUNTIME` 时切换为 `workspace-dependencies`（否则为 `user`）。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/bundle/sdk-preset/cordis.patch.yml` | 重开 HMR、禁用 28 条 Host 平面行、插入 `subagent-model-selection-settings`、开启 `agent-preset-registry` |
| `packages/bundle/sdk-preset/package.json` | 6 份 `dsh.bundle.patch` 列表与完整预设依赖闭包 |
| `packages/bundle/sdk-preset/presets/` | 从 `web-app/presets/` 生成的 5 份预设声明副本 |
| `packages/bundle/sdk-preset/README.md` | 官方使用说明、Model Experience 与已知限制 |
| `scripts/gen-sdk-preset-patches.ts` | 预设副本生成与 `verify-sdk-preset-patches`（`--check`）漂移门禁 |
| `packages/sdk/server/src/server.ts` | `HarnessSdkJsonRpcServer.createSession` 对 `ctx.agentPresets` 的解析与挂载 |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES['sdk-preset']` 模板定义 |
| `packages/util/official-bundles/src/plugin-manager.ts` | `HIDDEN_BUNDLES`（插件页隐藏该内建 bundle） |

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
