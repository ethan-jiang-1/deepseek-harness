# headless — 一次性 CLI 任务

## 一句话

`dsh --profile headless "run the tests"` 回答一条任务，打印最终 assistant 消息，然后退出；输出与退出码契约见 [`../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md`](../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md)。没有 HTTP 服务、没有 browser、没有常驻进程。

**为什么单独设这一形态**：脚本化流水线、CI 验证和终端单发任务不需要常驻 HTTP 服务、多会话切换或浏览器前端生态。`headless` 在 `dsh-base` 之上只叠一层极薄的 CLI 执行外壳，因此是观察「不带产品 GUI 时最小 agent 工具树长什么样」的基准样本；看懂它与 `web` 的差，才能分辨哪些能力属于核心 runtime、哪些只是 Web 包装。

## 怎么跑

```sh
dsh --profile headless "run the tests"
dsh --profile headless --patch my.yml "refactor this module"
dsh --profile headless --session-id <id> "continue"
dsh --profile headless --help
```

### 运行契约

对调用方的 stdout / stderr、`--json`、退出码、task 输入与 `--session-id` 契约见 [`../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md`](../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md)；本页只写组合与执行机制。

## Bundle 组合

`PROFILE_TEMPLATES.headless` = `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-headless']`

**注意**：`INSTALLATION_OWNED_PROFILE_TUPLES.headless` = `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app', '@deepseek-ai/dsh-headless']`（`packages/util/official-bundles/src/bundles.ts`），但 `loadProfile` 中的 `normalizeShippedProfile`（`packages/boot/app-boot/src/profile.ts`）会在加载时把精确匹配该历史 tuple 的 manifest **整理回** `['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-headless']`；用户自己改过的 bundle 列表不会被触碰。

| 层 | 从哪里来 | 作用 |
|----|---------|------|
| `dsh-base` | `packages/bundle/base/` | base-backed profile 共享的核心插件 |
| `dsh-headless` | `packages/bundle/headless/` | headless 特有层：override + insert task runner |

### `dsh-headless` 的 override 行

| id | 做了什么 |
|----|---------|
| `system-prompt` | 只设 `personaPrefix`（`You are a coding agent powered by the {{model}} model.`，`packages/bundle/headless/cordis.patch.yml`）。shipped 组合不设 `personaSuffix`；执行目录由 `ctx.workingDirectory` 与 `working-directory-context` 供给 |
| `agent-preset-registry` | 设为 `disabled: false`（不覆写任何上层 bundle 设定的 default）。`--session-id` 采纳既有会话时必须通过 `ctx.agentPresets` 读取会话的 `agentPreset` 投影（`requirePresets` 与 `assertAdoptable`，`packages/bundle/headless/src/index.ts`），若该会话运行在某个 agent preset 下则直接拒绝采纳，避免静默落回 headless 的 Host 工具与提示词（见升级指南 [`headless-session-preset`](../../docs/upgrade-guide/v0.2.3-alpha.2/headless-session-preset/guide.md)） |
| `sandbox-policy` | 保留 base 的工作区根默认并注入 `headlessStartup`：叠加 `DSH_PERMISSION_MODE`（缺省 `workspace-write`）、`process.cwd()` 与命令行附加可写根 `additionalWritableRoots` |
| `hmr` | `disabled: true`；一次性任务只做启动期组合 |
| `credentials` / `authorization` / `deepseek-account` | 全部 `disabled: true`；一次性任务改用启动环境凭据 |

### `dsh-headless` 的 insert 行

| id | 插件 | 作用 |
|----|------|------|
| `headless-startup` | `@deepseek-ai/dsh-headless/startup` | 解析 `[task...]`、`--json`、`--session-id`、`--permission-mode`、`--approval-policy`、`--add-dir`，提供 `headlessStartup` 服务 |
| `headless-runner` | `@deepseek-ai/dsh-headless` | 注入 `headlessStartup`（以及核心 `agentDefaultModel` / `agents` / `sessions`），读取 task，创建或采纳 Agent，驱动到完成，打印结果 |

（`ptc-runtime` 是 `dsh-base` 层行，挂载 `@deepseek-ai/dsh-ptc-runtime-node`，所有 base-backed profile 共享。）

## 进程模型

```text
dsh --profile headless "run the tests"
  → resolveProfileDir('headless')
  → initProfile(dir, ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-headless'])
  → loadProfile → 叠 bundle + user patch + --patch
  → boot() → 启动 Loader 插件树
  → headless-startup 解析参数与任务，提供 headlessStartup 服务
  → headless-runner 等 loader 结算，创建新 Agent 或经 resolveAgent 校验/采纳 --session-id 会话
  → 投递任务并循环等待 agent.whenIdle() 与 subagents.waitForTreeWork(agent) 静默
  → flush 持久化 → 打印最终 assistant 消息（或完成 --json 流）→ 退出（输出与退出码契约见 surfaces/01）
```

最终结果通过订阅 `agent.ctx.on('session/event', ...)` 逐事件折叠得出（`summarize(outcome, firstSeq, event)`，`packages/bundle/headless/src/index.ts`）：监听器挂在 `agent.ctx` 作用域上，确保即便整棵树进入 dispose 也能把被取消的回合折叠完整；只采纳 `event.seq >= firstSeq` 之后打开的回合中最后一条非空 `assistant/message` 文本与最终 `turn/end` 原因，任何折叠异常写入 `foldFailure` 并在 `sessions.flush(agent.session)` 后抛给 `fail()`。进程中的推理进度另走 `streamReasoning`（非 `--json` 时启用）：订阅 `agent/assistant-stream` 这一 process-local 帧（不落盘），只把非空 `reasoning-delta` 打到 stderr——最终结局始终从耐久事件折叠推导，两路不混。

`--session-id` 采纳路径（`resolveAgent`）在恢复前及恢复拿到写租约后两次调用 `assertAdoptable`：依次拒绝绑定了非空 `agentPreset` 的会话、`origin === 'subagent'` 的子会话、缺失或与当前 `cwd` 不一致的会话，且要求 `sessionPersistence`、`sessionQuery` 与 `agentPresets` 均在场。

## 独特之处

- **唯一一次性退出的 Profile**：回答完就 exit，没有常驻进程。
- **没有 HTTP 服务、没有 browser、没有常驻 event loop**：生命周期短于任何需要等待的进程。
- **stdout 不装 logger**：默认只承载最终结果，`--json` 时承载事件流；任何额外 stdout 输出都会污染脚本管道。
- **startup-only 重载**：一次性任务在运行中重载 patch 没有意义。
- **不组合会话级 preset**：`tool-bash`、`tool-fs` 等工具行直接在 Host 平面挂载；启用 `agent-preset-registry` 仅用于 `--session-id` 读取既有会话的 `agentPreset` 投影以防止跨组合误续。

## 源码入口

| 路径 | 角色 |
|------|------|
| `packages/bundle/headless/cordis.patch.yml` | headless 特有 patch 层（含 `agent-preset-registry` 启用行） |
| `packages/bundle/headless/src/index.ts` | `headless-runner`：`run`、`resolveAgent`、`assertAdoptable`、`summarize`、`streamReasoning` |
| `packages/bundle/headless/src/startup.ts` | `headless-startup`：命令行 flag 解析与 `headlessStartup` 服务 |
| `packages/bundle/headless/tests/headless.spec.ts` | runner、summarize、reasoning 与 `--session-id` 采纳测试 |
| `packages/util/official-bundles/src/bundles.ts` | `PROFILE_TEMPLATES.headless`、`INSTALLATION_OWNED_PROFILE_TUPLES.headless` |
| `packages/boot/app-boot/src/profile.ts` | `loadProfile` 与 `normalizeShippedProfile` |
| `docs/upgrade-guide/v0.2.3-alpha.2/headless-session-preset/guide.md` | 自定义 headless profile 需要 `agent-preset-registry` 的说明 |
| `apps/cli/src/bin.ts` | 产品 bin 分发 |
| `_digested/plugin-system/composition/00-map.md` | 启动组合机制 |
