# 01 · 运行基座、Cordis、Session 与组合清单变更

这一章涵盖**不限定于某一个业务域、几乎所有 DSH 插件都可能踩到**的底层变化：Node 版本、官方包清单拆分、Cordis Loader/Timer 调整、以及 Session / Agent / Projection 生命周期的重大变化。

---

## 1. Node.js 基线升至 `>= 24.9.0`

- **变化**：DSH 全线放弃 Node 22 支持（原 `^22.19.0 || >=24.0.0`），现要求 **`Node.js >= 24.9.0`**（见 [node-24 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/node-24/guide.zh.md)）。
- **外部插件需要做什么**：
  - 检查插件 `package.json` 的 `engines.node` 与 CI runner 版本。
  - 若你在本地或容器里跑 `dsh` CLI / 测试，确保激活的是 Node `>= 24.9.0`（否则安装和启动就会报错）。

---

## 2. 组合清单、Bundle 管理与插件元数据校验

### 2.1 `@deepseek-ai/dsh-official-bundles` 独立拆包

- **变化**：`PROFILE_TEMPLATES`、`INSTALLATION_OWNED_PROFILE_TUPLES`、`RETIRED_BUNDLES`、`DEFAULT_PROFILE_BUNDLES`、`OPTIONAL_BUNDLES`、`ON_DEMAND_BUNDLES` 等清单常量，从 `@deepseek-ai/dsh-app-boot` 移到了新包 **`@deepseek-ai/dsh-official-bundles`**（见 [official-bundle-lists 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/official-bundle-lists/guide.zh.md)）。
- **迁移**：若插件或安装脚本曾经从 `@deepseek-ai/dsh-app-boot` 导入这些清单常量，改为从 `@deepseek-ai/dsh-official-bundles` 导入。

### 2.2 `BundleInfo.updatable` → `BundleInfo.update`

- **变化**（见 [plugin-update-method 升级指南](../../docs/upgrade-guide/v0.2.2-rc.1/plugin-update-method/guide.zh.md)）：
  - `pluginManager.listBundles()` 返回的 `BundleInfo` 删除了 `updatable: boolean`，改为可选字段 **`update?: 'registry' | 'git'`**。
  - `ManagementError['code']` 新增 **`'unexpected-package'`**（使用 `InstallBundleOptions.expected` 时包名/版本不匹配会触发）。
- **迁移**：
  - 原来判断 `bundle.updatable` 能否列举版本：改为 `bundle.update === 'registry'`。
  - 原来判断是否能更新：改为 `bundle.update !== undefined`。
  - 对 `ManagementError['code']` 做穷尽 `switch` 的代码补充处理 `'unexpected-package'`。

### 2.3 `viewProfilePackage` 参数签名变更

- **变化**（见 [plugin-manager-view-fields 升级指南](../../docs/upgrade-guide/v0.2.1-alpha.2/plugin-manager-view-fields/guide.zh.md)）：`@deepseek-ai/dsh-plugin-manager/operations` 的 `viewProfilePackage` 需要显式传入它打印的清单字段。

### 2.4 插件入口导出与 8 语言元数据约束（`verify-*` 新门禁）

如果你参照主仓标准规范开发或发布 Cordis 插件，本跨度新增了两条静态门禁与规范（[package-surface.zh.md](../../docs/defensive-patterns/package-surface.zh.md)）：
- **插件入口导出收敛**（[scripts/verify-plugin-entry-exports.ts](../../scripts/verify-plugin-entry-exports.ts)）：函数插件入口只导出 `name`、`inject`、`Config`、`apply`（且不能同时带 `default` 导出）；服务插件入口默认导出服务类，允许额外导出供他包继承/捕获的 Service Definition 类与 Error 类，其余运行时导出应避免挂在根入口以防静态导入提前求值。
- **8 语言本地化元数据完整性**（[scripts/verify-locale-metadata.ts](../../scripts/verify-locale-metadata.ts)）：官方随包元数据与插件模板现要求覆盖全部 8 种内置语言（`zh`、`en`、`ja`、`es`、`fr`、`de`、`ru`、`pt`）。

---

## 3. Cordis Loader / Include / Timer 底层变化

### 3.1 `EntryTree.write()` 移除 & `Include` 持久化改变

- **变化**（见 [cordis-loader-entry-trees 升级指南](../../docs/upgrade-guide/v0.2.2-alpha.2/cordis-loader-entry-trees/guide.zh.md)）：`@deepseek-ai/cordis-plugin-loader` 升级到 `1.0.0-rc.8`、`@deepseek-ai/cordis-plugin-include` 升级到 `1.1.1`。
  - `EntryTree.write()` 移除；自定义 `EntryTree` 子类必须改为实现同步的 **`commit(change: EntryChange)`**（缺少 `legacy` 为创建，缺少 `options` 为删除）。
  - `applyEntryPatches(data, patches, warn)` 无论有无 patch **始终返回克隆后的条目**，调用方不能再指望通过改返回值原地修改输入数组。
  - `Include` 改用 journal 写盘：运行时对 patch 插入行（含 bundle 行）的修改会写回父 `Include` 的 patch；且因为 `dsh` profile 根 `Include` 的父级是内存 Loader，根级运行时改动（如 bundle 行自行释放时写的 `disabled: true`）**重启后不再保留**，不会再把整棵展开后的树写回 `cordis.yml`。
  - 需要确保运行时修改落盘时，先 `await childInclude.flush()`，再 `await parentInclude.flush()`。

### 3.2 `ctx.throttle()` / `ctx.debounce()` 返回 `void` 与释放行为

- **变化**（见 [cordis-timer-wrappers 升级指南](../../docs/upgrade-guide/v0.2.1-alpha.2/cordis-timer-wrappers/guide.zh.md)）：
  - `ctx.throttle()` 和 `ctx.debounce()` 返回的包装函数 TypeScript 类型改为返回 **`void`**（以前继承回调返回类型）。
  - 调用 `.dispose()` 或所属 fiber 卸载后，**所有后续调用都被彻底忽略**（以前 `throttle` 已释放后仍可能执行一次前沿调用）。
  - `@deepseek-ai/dsh-cordis-client-runner/client` **不再导出 `ClientTimerService`**；消费插件直接声明 `inject: ['timer']` 使用 `ctx.timer`，安装服务从 `@deepseek-ai/cordis-plugin-timer` 导入 `TimerService`。

---

## 4. Session、Agent 与 Projection 生命周期（高频隐蔽坑）

这是 `0.2.1` → `0.2.2` 中**最容易导致原有插件在运行时静默出错或抛异常**的一组变更：

### 4.1 `SessionProjectionRegistry.register()` 改为返回异步句柄（必须 `await`！）

- **变化**（见 [session-projection-handles 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/session-projection-handles/guide.zh.md)）：
  - `ctx.sessionProjections.register(definition)` 返回值从同步清理函数改为 **`Promise<ProjectionHandle<S>>`**（运行时是一个可调用的 thenable 兼容对象，但直接当函数调用已弃用，`typeof reg === 'function'` 且 `reg instanceof Promise === false`）。
  - 注册表级 `registry.stateOf(session, key): unknown` 与 `SessionProjectionStateMap` **已弃用/移除**！不再推荐通过全局 `ctx.sessionProjections.stateOf(session, 'key')` 跨插件乱读内部状态。
  - `@deepseek-ai/dsh-agent-loop` 不再导出 `turnBoundaryProjectionDefinition`（改为 `ctx.agents.turnBoundaryOf(session)`）；`@deepseek-ai/dsh-api-session-controller` 移除了 `installModelSelectionProjection`。
- **迁移**：
  1. 插件在 `async apply()` 或 `async [Service.init]()` 中 **`const handle = await ctx.sessionProjections.register(def)`**，并在服务里保存 `handle`。
  2. 读取自己的投影状态用 **`handle.stateOf(session)`**；读取其他宿主域的状态改用所属服务方法（如 `ctx.agents.turnBoundaryOf(session)`、`ctx.agentPresets.presetForSession(session)`、`ctx.tokenMeter.contextPressure(session)`）。
  3. 测试中若用 Vitest `.rejects` 断言注册失败，必须包一层 `Promise.resolve(ctx.sessionProjections.register(...))`（否则 Vitest 会把它当函数调而报错）。
  4. 自定义组合中必须**先挂载 `sessionProjections`**，再挂载 `agents`、`subagents`、`approval` 等依赖方。

### 4.2 `snapshot()` 与 `session.list` 摘要范围收缩

- **变化**（见 [projection-snapshot-scope](../../docs/upgrade-guide/v0.2.2-alpha.2/projection-snapshot-scope/guide.zh.md)、[projection-event-frames](../../docs/upgrade-guide/v0.2.2-alpha.2/projection-event-frames/guide.zh.md)、[projection-released-checkpoint](../../docs/upgrade-guide/v0.2.2-alpha.2/projection-released-checkpoint/guide.zh.md)）：
  - `ctx.sessionProjections.snapshot(session, keys)` **只计算返回所需的单元**：传 `keys` 时只算选中的，不传时只算带 `wire` 的单元（不再计算 Host-only 单元）。以前“调一次 `snapshot()` 顺便把别的 Host cell 也热好”的隐式前提不再成立。
  - `registry.cachedSnapshot(session, keys)` 已弃用（改用 `snapshot`；持久化缓存 `ctx.sessionProjectionCache.cachedSnapshot` 不变）。
  - **`session.list` 摘要里的 `projections` 不再包含 `contextBreakdown` 和 `contextPressure`**（因为 `@deepseek-ai/dsh-token-meter` 标记为 `SessionProjectionSummaryExcluded`）。需要读上下文用量必须从打开的 Session 投影读取。
  - 实时帧现在一次列出同一个已提交事件改变的全部 `key`，检查点会保留已释放单元的最后一行。

### 4.3 `session/created` 期间禁止写入，且 `ctx.agents.get(id)` 为 `undefined`

- **变化**（见 [session-store-writes 升级指南](../../docs/upgrade-guide/v0.2.1-rc.2/session-store-writes/guide.zh.md)）：
  - Store 接管的 Session **只有在进入 `SessionStore` 且同步 `session/created` 事件分发全部完成后**，才允许调用 `Session.append()` / `appendPluginRecord()`；离开 Store 后立即禁止写入。
  - 在 `session/created` 监听器执行期间：
    1. **禁止追加事件**（监听器里调 `session.append` 会报错）。
    2. **`ctx.agents.get(session.id)` 现在返回 `undefined`**（以前能提前拿到半成品 Agent）。
  - 在 Agent `setup()` 内部注册的 `session/created` 监听器**会错过当前 Session 的创建宣告**。
  - 权限默认值初始化已迁至 `agent/created`，且 `@deepseek-ai/dsh-permission-presets` 现在**硬依赖 `agents` 服务**。
- **迁移**：
  - 把原本写在 `session/created` 里的 `session.append()`、以及需要查 `Agent` 实例的初始化逻辑，全部迁到 **`agent/created`** 监听器或 Agent `setup` 回调中。
  - 创建失败但历史已落盘时，不要用同一个 `sessionId` 重调 `create()`，改用 `ctx.agents.resume({ resumeSessionId })`。

### 4.4 Agent 创建/恢复彻底移除树归属参数（`parentAgent` 与 `ownerAgent` 均已删除）

> **注意跨小版本演变**：在 `0.2.1-rc.2` 曾把 `parentAgent` 改名为 `ownerAgent`，但紧接着在 `0.2.1-rc.3` 进一步把整个运行归属概念从 `dsh-agent` 迁出到 `dsh-subagent`——因此在 `0.2.2-rc.5` 中 **`parentAgent` 和 `ownerAgent` 都不复存在**！

- **变化**（见 [subagent-runtime-ownership 升级指南](../../docs/upgrade-guide/v0.2.1-rc.3/subagent-runtime-ownership/guide.zh.md) 与 [agent/src/index.ts](../../packages/core/agent/src/index.ts)）：
  - `@deepseek-ai/dsh-agent` 的 `CreateAgentOptions`、`ResumeAgentOptions` 与 `enter()` 移除了 `parentAgent` / `ownerAgent` / owner 参数；`AgentRegistry` 移除了 `isOwnedBy()` 与 `roots()`。
  - 直接调 `ctx.agents.create()` / `resume()` 创建的是**独立运行时实例**，不再挂入托管 subagent 树；自定义工厂须在 setup 后调用 `ctx.agents.enter(agent)`。
- **迁移**：需要受托管的子代理请改用 `ctx.subagents.startActivation()`，并通过 `ctx.subagents.rootOf(agent)` 查询树根（对比 Agent 对象而非只比 id）；筛选普通存活 Agent 用 `agent.session.header.origin !== 'subagent'` 过滤 `ctx.agents.list()`。

### 4.5 模型选择固定于步骤准备、`agent/request` 禁改模型、`session.follow` 显式激活

1. **模型选择与 `agent/request` 限制**（[session-model-selection 升级指南](../../docs/upgrade-guide/v0.2.1-alpha.4/session-model-selection/guide.zh.md)）：
   - `AgentLoop` 在步骤准备时固定模型与推理强度并写入 `agent.model`。
   - `agent/request` 事件已弃用：如果在监听器中返回与步骤准备不同的 `provider`、`model` 或 `reasoningEffort`，主循环会**直接抛出 Error**！需要在组装前切换模型请调用 **`agent.model.select(selection)`**，读取当前选择用 `agent.model.current()`。
   - `installModelSelection(agentCtx)` 仅保留 `agentCtx` 参数（选择参数与 `ModelSelectionRef` 已移除）。
   - `ModelSelectionProjection` 从 API 包移至 `@deepseek-ai/dsh-agent/types`。
2. **`session.follow` 不再默认冷恢复 Agent**（[session-follow-activation 升级指南](../../docs/upgrade-guide/v0.2.1-rc.3/session-follow-activation/guide.zh.md)）：
   - `session.follow` 在省略 `activate` 时只读取快照并跟随事件，**不再自动恢复冷普通 Agent**；需要唤醒 Agent 必须显式传 **`activate: true`**（注意：收到开场快照也不代表激活已完成）。

### 4.6 `Session.append` 新增数组重载

- **变化**（见 [session-append-overloads 升级指南](../../docs/upgrade-guide/v0.2.2-rc.1/session-append-overloads/guide.zh.md)）：
  - `Session.append` 现在同时支持单事件和事件元组数组两种调用重载。
- **迁移**：普通调用方不受影响；但如果你的测试替身（mock）或包装函数直接赋值给 `Session['append']`（或用普通函数包装 `session.append`），必须支持双重载（推荐用 `Proxy` + `Reflect.apply` 转发）。

---

## 下游 Agent 必读源码与参考索引

- **包参考与子系统文档**：
  - [packages/util/official-bundles/README.zh.md](../../packages/util/official-bundles/README.zh.md) · [源码 bundles.ts](../../packages/util/official-bundles/src/bundles.ts)
  - [packages/core/agent/README.zh.md](../../packages/core/agent/README.zh.md) · [源码 index.ts](../../packages/core/agent/src/index.ts) · [源码 model-selection.ts](../../packages/core/agent/src/model-selection.ts)
  - [packages/session/session-projection/README.zh.md](../../packages/session/session-projection/README.zh.md) · [子系统 session-projection.zh.md](../../docs/subsystems/session-projection.zh.md)
  - [子系统 core.zh.md](../../docs/subsystems/core.zh.md) · [子系统 session.zh.md](../../docs/subsystems/session.zh.md) · [Session Controller README](../../packages/api/session-controller/README.zh.md)
  - [防御性模式：package-surface.zh.md](../../docs/defensive-patterns/package-surface.zh.md) · [conversation-and-session.zh.md](../../docs/defensive-patterns/conversation-and-session.zh.md)
- **相关升级指南**：
  - [node-24](../../docs/upgrade-guide/v0.2.1-rc.2/node-24/guide.zh.md) · [official-bundle-lists](../../docs/upgrade-guide/v0.2.1-rc.2/official-bundle-lists/guide.zh.md) · [plugin-update-method](../../docs/upgrade-guide/v0.2.2-rc.1/plugin-update-method/guide.zh.md) · [cordis-loader-entry-trees](../../docs/upgrade-guide/v0.2.2-alpha.2/cordis-loader-entry-trees/guide.zh.md) · [cordis-timer-wrappers](../../docs/upgrade-guide/v0.2.1-alpha.2/cordis-timer-wrappers/guide.zh.md) · [session-projection-handles](../../docs/upgrade-guide/v0.2.1-rc.2/session-projection-handles/guide.zh.md) · [projection-snapshot-scope](../../docs/upgrade-guide/v0.2.2-alpha.2/projection-snapshot-scope/guide.zh.md) · [session-store-writes](../../docs/upgrade-guide/v0.2.1-rc.2/session-store-writes/guide.zh.md) · [subagent-runtime-ownership](../../docs/upgrade-guide/v0.2.1-rc.3/subagent-runtime-ownership/guide.zh.md) · [session-model-selection](../../docs/upgrade-guide/v0.2.1-alpha.4/session-model-selection/guide.zh.md) · [session-follow-activation](../../docs/upgrade-guide/v0.2.1-rc.3/session-follow-activation/guide.zh.md) · [session-append-overloads](../../docs/upgrade-guide/v0.2.2-rc.1/session-append-overloads/guide.zh.md)
