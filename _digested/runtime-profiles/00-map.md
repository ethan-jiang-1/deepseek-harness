# Runtime Profiles · 运行时配置

## 一句话

Runtime Profile 决定一个 `dsh` 进程**启动时装入什么**：浏览器应用、一次性无界面任务、JSON-RPC 服务（固定宿主管线、会话级 preset 组合或极简独立树）、自动化 ACP 服务，还是独立 Computer Use MCP stdio 服务。会话存在哪里、用哪个模型、是否接沙箱和审批，也在这里定下来。

先立一对最容易混的区分：**Profile 是进程级的宿主形态，Preset 是会话级的工具组合**。同一个 Web 或 `sdk-preset` 进程可以承载多个 Session，每个 Session 自己挂对应的 Agent Preset；Profile 只管这棵进程插件树最初长什么样（preset 的机制归 [`../plugin-system/composition/`](../plugin-system/composition/00-map.md)）。

## 两种所有者，一条装载终点

![profile 的两种所有者：launcher 发现，应用自带目录](./figures/loading-paths.svg)

- **launcher profile**（七个，`dsh --profile <name>`）：住在 `$DSH_HOME/profiles/<name>`，由 `loadProfile`（`packages/boot/app-boot/src/profile.ts`）发现；模板登记在 `PROFILE_TEMPLATES`（`packages/util/official-bundles/src/bundles.ts`），本专题是模板清单与各 profile 差异的唯一家。
- **应用自有 profile**：`loadProfileDirectory(binName, dir, installAnchor, options)` 直装一个已初始化的绝对目录——不经 home 发现、不做 shipped 归一化、不认模板。现行唯一实例是 Electron 的 `desktop`（`desktop` 名被保留，CLI 一律拒绝），见 [`06-desktop.md`](./06-desktop.md)。

两组数数法别混：

- **按所有者（CLI launcher vs 应用自有）**：CLI launcher profile 共 **7** 个（5 个 base-backed：`web` / `headless` / `sdk` / `sdk-preset` / `acp` + 2 个独立树：`sdk-minimal` / `cua-mcp`）；应用自有 profile 共 **1** 个（Electron `desktop`，由 3 个 bundle 组成：`dsh-base` + `dsh-web-app` + 隐藏的 `dsh-desktop-host`）。
- **按组合基底（base-backed vs 独立树）**：**base-backed 组合共 6 个**（`web` / `headless` / `sdk` / `sdk-preset` / `acp` + 应用自有 `desktop`），**独立树（standalone，不叠 `dsh-base`）共 2 个**（`sdk-minimal` / `cua-mcp`）。

```text
web:          ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app']
headless:     ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-headless']
sdk:          ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-sdk-app']
sdk-preset:   ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-sdk-app', '@deepseek-ai/dsh-sdk-preset']
sdk-minimal:  ['@deepseek-ai/dsh-sdk-minimal']   // 独立树，不叠 base
acp:          ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-acp-app']
cua-mcp:      ['@deepseek-ai/dsh-cua-mcp']       // 独立树，不叠 base
```

（按阅读顺序列；源码声明顺序无语义。Electron `desktop` 不在 `PROFILE_TEMPLATES` 中，其 manifest 写 `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app', '@deepseek-ai/dsh-desktop-host']`。层叠算法本身——空 entry list 起、bundle 层、profile patch、home patch、`--patch` overlay——的家在 [`../plugin-system/composition/`](../plugin-system/composition/00-map.md)。）

从模板派生自定义 profile 用 `dsh --from-default-profile <模板>`；创建路径与保留名的机制见 [`04-profile-creation-and-reserved-names.md`](../plugin-system/composition/04-profile-creation-and-reserved-names.md)。

## 决定 Profile 差异的三条轴

| 名称 | 是什么 | 命令 | stdout | 常驻？ |
|------|--------|------|--------|--------|
| **web** | 浏览器 GUI + HTTP 服务 | `dsh --profile web` | 用户终端 | 常驻 |
| **headless** | 一次性 CLI 任务 | `dsh --profile headless "task"` | 最终 assistant 文本（`--json` 转 NDJSON 事件） | 回答完退出 |
| **sdk** | JSON-RPC SDK 服务 | `dsh --profile sdk` | JSON-RPC 帧 | 常驻 |
| **sdk-preset** | JSON-RPC SDK · 会话级 Agent Presets | `dsh --profile sdk-preset` | JSON-RPC 帧 | 常驻 |
| **sdk-minimal** | JSON-RPC SDK · 独立树收窄 | `dsh --profile sdk-minimal` | JSON-RPC 帧 | 常驻 |
| **acp** | Agent Client Protocol 服务 | `dsh --profile acp` | ACP 帧 | 常驻 |
| **cua-mcp** | 独立 Computer Use MCP stdio 服务 | `dsh --profile cua-mcp` | MCP JSON-RPC 帧 | 常驻 |

三条轴解释这些形态为什么不同：

1. **进程生命周期**：`web` 常驻等浏览器；`headless` 回答一条任务即退出；`sdk` / `sdk-preset` / `sdk-minimal` / `acp` / `cua-mcp` 都是常驻 stdio 协议服务，`shutdown` 请求或 stdin EOF 才退出（`cua-mcp` 在客户端关闭 stdin 时退出）。
2. **stdout 的归属**：`headless` / `sdk` / `sdk-preset` / `sdk-minimal` / `acp` / `cua-mcp` 的 stdout 是**纯数据管道**（最终回复或协议帧），不能装 stdout logger，否则污染输出；`web` 的 stdout 给用户，可以装。
3. **运行时 patch 重载（HMR）**：`web` 与 `sdk-preset` 默认开启（`hmr` 行的 `disabled: !!js "!ctx.get('profileContext')"`；自定义 launcher profile 与 `desktop` 同样开启）；`headless` / `sdk` / `acp` 显式把 `hmr` 设为 `disabled: true`；`sdk-minimal` 与 `cua-mcp` 作为不叠 `dsh-base` 的独立树，完全不挂载 `hmr` 行。监视与串行重组见 [`../plugin-system/composition/03-user-patch-hmr.md`](../plugin-system/composition/03-user-patch-hmr.md)；是否应用新代与失败后状态取决于失败发生阶段。

## 共同基底与独有层

`web` / `headless` / `sdk` / `sdk-preset` / `acp` 与桌面 `desktop` 这六个 base-backed 组合共享 `dsh-base`：LLM 运行时、出网检索、session 与持久化、agent 核心、工作目录、工具管线、沙箱与审批、subagent、goal、文件系统。不叠 `dsh-base` 的独立树有两个：`sdk-minimal`（极简 JSON-RPC SDK，工具面收窄到一个持久 shell 加 `read_image`，见 [`04-sdk-minimal.md`](./04-sdk-minimal.md)）与 `cua-mcp`（面向外部 MCP 宿主的独立 Computer Use stdio 服务，见 [`08-cua-mcp.md`](./08-cua-mcp.md)）。

各 profile 在 base 之上叠什么、或独立树如何从零组装，一页一个：

| 文件 | 内容 |
|------|------|
| [`01-web.md`](./01-web.md) | web：浏览器 GUI、built-in CUA 与 chat import、host/client 两半的分层组合与 5 套预设 |
| [`02-headless.md`](./02-headless.md) | headless：一次性任务的执行机制与 `--session-id` 预设检查 |
| [`03-sdk.md`](./03-sdk.md) | sdk：Host 平面工具集与 JSON-RPC 协议层 |
| [`04-sdk-minimal.md`](./04-sdk-minimal.md) | sdk-minimal：独立树的完整组合事实 |
| [`05-acp.md`](./05-acp.md) | acp：自动化协议层 |
| [`06-desktop.md`](./06-desktop.md) | desktop：Electron 应用自有 profile（3-bundle 组合含隐藏 `dsh-desktop-host`、私钥认证与原生通道） |
| [`07-sdk-preset.md`](./07-sdk-preset.md) | sdk-preset：在 SDK 上复用 Web 5 套会话级预设与实时 HMR 的 3-bundle 组合 |
| [`08-cua-mcp.md`](./08-cua-mcp.md) | cua-mcp：不叠 base 的独立 Computer Use MCP stdio 服务（`cua_get_api_reference` / `cua_run_code` / `cua_reset`） |

web 与 desktop 的「两棵树」形状（host 半边 + 浏览器半边）归 [`../two-tree-runtime/`](../two-tree-runtime/00-map.md)；桌面三进程拓扑的图在 [`../two-tree-runtime/figures/desktop-shape.svg`](../two-tree-runtime/figures/desktop-shape.svg)。

## 按问题找

| 你的问题 | 去哪 |
|---|---|
| 这个进程怎么启动、装了什么 | 本页 + 对应 profile 页 |
| 层叠算法 / patch 语义 / HMR 机制 | [`../plugin-system/composition/`](../plugin-system/composition/00-map.md) |
| 人从哪个入口进来、入口对调用方保证什么 | [`../surfaces-entrypoints/`](../surfaces-entrypoints/00-map.md)（两专题双向单点委托） |
| 改了 patch 为什么没生效 | [`../plugin-system/composition/03-user-patch-hmr.md`](../plugin-system/composition/03-user-patch-hmr.md) + 本页第三轴 |
| 装了为什么没启用 | [`../plugin-system/lifecycle/`](../plugin-system/lifecycle/00-map.md) 的症状定位表 |

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES`、`INSTALLATION_OWNED_PROFILE_TUPLES` 与官方 bundle 清单 |
| `packages/util/official-bundles/src/plugin-manager.ts` | `HIDDEN_BUNDLES` 与插件管理器保护/隐藏清单 |
| `packages/boot/app-boot/src/profile.ts` | `initProfile`、`loadProfile`、`loadProfileDirectory` |
| `packages/bundle/base/cordis.patch.yml` | base-backed 组合共享的核心插件清单 |
| `packages/bundle/{web-app,headless,sdk-app,sdk-preset,sdk-minimal,acp-app}/cordis.patch.yml` | 各 bundle 特有层（`web-app` 另附 `cua.patch.yml` 与 `presets/*.patch.yml`） |
| `packages/computer-use/cua-mcp/cordis.patch.yml` | `cua-mcp` 独立树的完整组合 |
| `apps/desktop-host/cordis.patch.yml` | Electron `desktop` 私有隐藏 bundle 层（插入 `remote-config`） |
| `packages/util/http-proxy/` | launcher 在任何行 mount 之前装的进程级出网代理（机制见 [`capability-seams/integration/01-egress-proxy.md`](../capability-seams/integration/01-egress-proxy.md)） |

> 承重词按 [`canon/GLOSSARY.md`](../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
