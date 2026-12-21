# 05 · 硬核底层：五个预设如何做到同进程零串台、零中断热切与防泄露审计？

前面五篇（[`01`](./01-standard-mode.md)、[`01b`](./01b-chat-mode.md)、[`02`](./02-ptc-mode.md)、[`03`](./03-minimal-mode.md)、[`04`](./04-creator-mode.md)）讲清了五种预设“是什么、相对 Standard 差在哪、Creator 为什么懂 DSH”。这一篇直接下潜到源码层，把总览里的**四条核心源码不变量**展开为 **六节独立解剖**（将“延迟求值与防泄露门禁”拆为第一、二两节，并在第六节补齐 Host/Preset 两平面划分判据），回答架构师最关心的问题：**不改 Agent 主循环、不重启进程、同进程并发跑五种模式且支持热更新时，怎样从机理上杜绝竞态、串台、提前求值报错与隐形服务泄露？**

![硬核底层：EntryGroup 延迟求值、Generation 多代热切、Scope 双向链与防泄露审计](./figures/preset-runtime-internals.svg)

---

## 一、`[EntryGroup.key] = true`：为什么预设 YAML 里的 `!!js` 不会提前炸掉？

翻看 `standard.patch.yml` 或 `cordis.patch.yml`，里面写着两类运行期条件表达式：

```yaml
- id: tool-bash
  name: '@deepseek-ai/dsh-tool-bash'
  disabled: !!js process.platform === 'win32'
- id: tool-plugin-manager
  name: '@deepseek-ai/dsh-plugin-manager/tools'
  disabled: !!js "!ctx.get('profileContext')"
```

按 Cordis Loader 的常规规则，插件行一启动，Loader 就会立刻对其 `config` 做 `interpolate(fiber.ctx, config)` 把里面所有 `!!js` 表达式求值完毕。但 `@deepseek-ai/dsh-agent-preset` 自己只是“装了一整棵子插件配置树的容器”——它的 `config.plugins` 里写着的 `ctx` 和 `baseUrl`，必须等到**子插件自己被挂载激活时**才求值，否则提前在宿主注册阶段求值要么拿错上下文，要么因为依赖服务尚未就位而当场崩掉。

DSH 用了极其克制的一行协议标记解决它：

1. 在 [`packages/preset/agent-preset/src/index.ts#L12-L16`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts#L12-L16)，预设声明类挂上与 `cordis:group` 相同的内建符号：
   ```ts
   export default class AgentPreset {
     static inject = ['agentPresets']
     /** Preserve child expressions until their own plugins activate. */
     static readonly [EntryGroup.key] = true
     ...
   }
   ```
2. 在 [`vendor/loader/src/index.ts#L124-L131`](https://github.com/deepseek-ai/deepseek-harness/blob/master/vendor/loader/src/index.ts#L124-L131)，Loader 的 `internal/config` 拦截器看到该符号直接短路返回原始 `config`（保留 `JsExpr` 对象原样不动）：
   ```ts
   ctx.on('internal/config', (fiber, next) => {
     const config = next()
     if (!fiber.entry || fiber.parent.fiber?.entry === fiber.entry) return config
     sources.set(fiber, config)
     // Tree carriers preserve the expressions owned by their child entries.
     if (fiber.runtime?.callback[EntryGroup.key]) return config
     return interpolate(fiber.ctx, config)
   })
   ```
3. 同时在 [`packages/preset/agent-preset-registry/src/index.ts#L261-L273`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L261-L273)，设置页的只读 YAML 查看器 `readDocument()` 调 `stringifyEntryYaml(plugins)`，直接把未求值的 `JsExpr` 重新还原为人类可读的 `!!js ...` 原文，而不是已经被算成布尔值的死结果。

---

## 二、`PresetTree` 挂载、收敛复检与 `leakedServices()` 根域防泄露门禁

注册一个预设时，`AgentPresetRegistry.register()` 会在独立 `Scope` 下调用 [`mountPreset()`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts#L204-L216) 立即预热加载（eager activation），走完三道硬门禁：

1. **只读内存树 + Profile 合规预检**：
   `PresetTree` 继承 Cordis `EntryTree` 但把 `commit()` 置空（预设运行态绝不反向写盘），并通过 `prepareProfileEntries(ctx, plugins, ctx.baseUrl)` 先做版本兼容准入预检——被当前 profile 版本策略拒绝的插件行会以 `disabled` 形态静默落位，而非变成令人困惑的 import 异常。
2. **两阶段 `auditRows()` 等待 Host 树收敛**：
   [`diagnostic()`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L177-L188) 区分了两类异常：`failed`（导入失败或激活抛错，立刻判死）与 `pending`（某行在等一个 Host 服务）。如果存在 `pending`，它会先 `await this.owner.loader.await()` 等宿主 Loader 树全部收敛后再复检一遍——既避免了把“启动顺序慢半拍的 Host 依赖”误报为坏预设，又能在 Host 收敛后精准抓出真缺失依赖。任何失败的预设会带着诊断文本留在列表里展示“加载失败”徽章，**绝不连累同进程其他健康预设**。
3. **`leakedServices()` 符号表防泄露门禁（最硬核的一道锁）**：
   假设有人写自定义预设时，往里塞了一个提供 `planMode` 或 `compaction` 服务的插件，却忘了套一层 `cordis:group` + `isolate`。一旦它发布到 Cordis 根域，同进程里所有其他预设都会悄悄用到它，造成灾难性串台！
   [`mount.ts#L69-L83`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts#L69-L83) 在挂载结束瞬间直接扫一遍 Cordis 内部服务存储表 `ctx.reflect.store`：
   ```ts
   export function leakedServices(ctx: Context, mount: Fiber): string[] {
     const store = ctx.reflect.store
     const rootIsolate = ctx[Context.root][Context.isolate]
     const leaked: string[] = []
     for (const key of Object.getOwnPropertySymbols(store)) {
       const impl = store[key]
       if (impl === undefined) continue
       if (!withinFiber(impl.ctx.fiber, mount)) continue
       if (rootIsolate[impl.name] === key) leaked.push(impl.name)
     }
     return leaked.sort((left, right) => left.localeCompare(right))
   }
   ```
   **原理一目了然**：
   - 先用 `withinFiber(impl.ctx.fiber, mount)` 按 **对象引用身份**（刻意不用会跨 root 碰撞的 `uid` 计数器）确认该服务是由当前预设子树发布的；
   - 再比对它在 `store` 中的 Symbol 键是不是等于全局根域的 `rootIsolate[impl.name]`——如果加了 `isolate`，它会落在局部私有 Symbol 下，自然不会命中；一旦命中，就说明泄露到了根域，[`mountPreset()`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts#L213) 当场抛错 `Preset services require isolate realms: <names>` 并销毁整个作用域！

---

## 三、`Generation` 多代共存与引用计数惰性回收（零中断热更新）

在启用了 HMR 的 `web` 或 `sdk-preset` 进程中，用户刚用 Creator 改完某个预设的 YAML 补丁，此时浏览器里可能正有 3 个老会话在跑着这个预设的旧版本，而且每个老会话底下还派发了子智能体。**怎么做到新会话立即用新配置，老会话和它的子智能体完全不受冲击、也不泄露内存？**

答案是 [`AgentPresetRegistry`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L32-L50) 的**多代（`Generation`）引用计数状态机**：

- 每次成功挂载一份预设定义，生成一个不可变修订对象 `Generation { scope, key, mount, users: 0, retired: false }`；
- **老会话绑定（`join()`）**：会话接入时 `generation.users++`，同时在 Agent 的 `ctx.effect` 上挂好退出清理钩子（会话释放时 `users--` 并尝试 `collect()`）；
- **子智能体锁定同代（`composeFrom()`）**：[`index.ts#L340-L354`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L340-L354) 直接读取父 Agent 绑定的那一个 `Generation` 对象并让子 Agent `join()` 同一修订版——哪怕此时父预设已经在后台热重载出了 v2，子智能体依然严格继承父会话启动时的 v1，保持整棵委派树行为一致；
- **热更新卸载旧定义（`unregister()`）**：旧 `AgentPreset` 插件卸载时，只把旧 `Generation` 标成 `retired = true`，然后调 `collect(generation)`；
- **精准回收（`collect()`）**：[`index.ts#L190-L194`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L190-L194) 只有两行铁律：
  ```ts
  private async collect(generation: Generation): Promise<void> {
    if (!generation.retired || generation.users !== 0) return
    this.generations.delete(generation.key)
    await generation.scope.dispose()
  }
  ```
  只要还有哪怕 1 个老会话或冷读租约（`acquireScope()` 返回 `AsyncDisposable` 供历史会话渲染器借用）没结束，`v1` 就安然存活；归零的瞬间立刻释放整棵旧 `Scope` 子树。

---

## 四、`dsh-scope`：一张 `WeakMap` 如何驱动双向作用域链？

前面总说“预设在自己的 `scope` 里挂工具，同进程互不干扰”，底层究竟怎么实现的？打开 [`packages/core/scope/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/src/index.ts#L32-L185)，全部秘密就压在一张模块私有的 **`const scopeParents = new WeakMap<ScopeKey, ScopeKey>()`** 上，形成一条三层链：

```text
Agent ScopeKey  ──parent──▶  Preset Generation ScopeKey  ──parent──▶  Host Global（无 tag）
```

这一条关系同时驱动了**相反的两个方向**：

1. **向下继承（读取注册视图）**：`tools`、`systemPrompt`、`skill` 等注册表基于 `ScopedLayers` 沿 `scopeChainOf(agentKey)` 从近到远叠加。
   - **Chat 的硬白名单截断**（[`tool-registry-native/src/index.ts#L31-L44`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-native/src/index.ts#L31-L44)）：在 `chat` 预设作用域内调 `ctx.tools.setRoot(...)`，包装 `get` 与 `getAll` 按 `allowed = new Set(['web_search', 'web_fetch'])` 过滤。因为就近命中的是本预设的根注册表，连挂载在 Host 层的 `cua_run_code` 也会被干净截断；
   - **PTC 的 `run_code` 换根**（[`tool-registry-ptc`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-ptc/README.md)）：用完全相同的 `ctx.tools.setRoot(...)` 机制，只在 `ptc` 预设作用域内把所有可见工具折叠成唯一入口 `run_code` 与 `.d.ts` SDK，隔壁 Standard 会话丝毫不受影响。
2. **向上冒泡（事件定向派发）**：[`scopeTarget(base, agentKey)`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/src/index.ts#L170-L185) 构造带 `[Context.filter]` 的事件载体——无 tag 的全局监听器、以及 tag 落在 `agentKey` 或其祖先链（即本会话所属预设 `Generation`）上的监听器才放行；**兄弟预设与下游子作用域一律屏蔽**。这就让预设内挂载的 `/plan`、压缩、终端插件能精准监听该预设下每一个会话的事件，绝不越界。
3. **防篡改句柄与成环保护**：[`bindScopeParent(key, parent)`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/src/index.ts#L72-L82) 对每个 `key` 只允许初次绑定一次，并把唯一能改父链的特权句柄 `ScopeParentBinding.rebind(next)` 交还给 `AgentPresetRegistry`（仅用于空白会话切预设时迁到新 `Generation`）；每次链接前都会遍历祖先链做环路检测，杜绝死循环。

---

## 五、会话日志状态机与并发串行锁（`Model-visible ⟺ logged`）

DSH 有一条铁律：**凡是发给模型看到的东西，必须能从会话日志精确重建**。因为预设直接决定了模型看到的工具 Schema 与系统提示词，[`packages/preset/agent-preset-registry/src/session.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/session.ts#L43-L76) 把预设生命周期编码成了两个确定性 Session Projection：

1. **`agentPreset` 投影**：初值取深度冻结的 `SessionHeader.agentPreset ?? null`，之后每逢 `agent-preset/selected` 事件即更新为最新选中的预设 ID。恢复、重放或分叉会话时，一律读这个投影，绝不只看创建时的 `header`；
2. **`agentPresetSelectable` 三态机**：
   - `unrecorded`：日志里尚未记任何预设（例如外部导入的旧聊天记录或无预设 SDK 会话）→ **允许用户在续发下一轮前切一次预设**；
   - `recorded`：新建空白会话自带初始预设，或已发生过 `agent-preset/selected`，但还没开始过对话轮次 → **允许反复切换**；
   - `started`（终态）：一旦在 `recorded` 状态下收到 `turn/start` 事件，**永久锁死**。
3. **两个堵死边界竞态的关键设计**（[`agent-preset-registry/src/index.ts#L80-L94`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L80-L94) & [`#L404-L422`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts#L404-L422)）：
   - **先落位再开轮**：监听 `agent/status`，当 Agent 进入 `running`（发生时间早于驱动追加 `turn/start`）时，若日志尚未记预设，由 `recordComposition()` 先追加 `agent-preset/selected`，确保即将开始的那一轮必然跑在有据可查的预设下；
   - **按会话串行切换队列**：`select(agent, preset)` 用 `this.switches`（`Map<sessionId, Promise>`）把并发切模式请求串成严格队列，并在队内同步检查 `openTurnStartSeq !== null || selectable === 'started'`，命中立刻抛 `RemoteError('agent-preset/locked')`，彻底堵死“边发首条消息边切模式”的竞态窗口。

---

## 六、Host Plane vs Preset Plane 的唯一工程判据

以后如果你要给 DSH 写新插件，怎么判断这行配置应该放在 Host 层（`cordis.patch.yml`），还是放进某个 Preset 的 `plugins` 列表里？[`2026-08-10-host-plane-ownership-after-presets.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-08-10-host-plane-ownership-after-presets.md) 提炼出了三条非常干净的架构判据（历史上 `tasks`、`goals`、`dsh-token-meter` 都曾因放错平面踩过坑）：

| 判据 | 归属平面 | 典型反面教训（真实踩过的坑） |
|---|---|---|
| **是否被 Host 侧插件 `inject` 或被不同隔离域外的兄弟插件读取？** | **必须放 Host Plane** | `shell-env` 被 `apps/cli/src/web.ts` 在会话创建前注入以发布 `DSH_WEB_URL`；`tasks` 曾放进预设隔离域，导致同预设里域外 `tool-bash` 找不到后台任务注册表 |
| **是否向进程级无作用域分层的 `sessionProjections` 注册单元，且“空值”与“真实值”不可区分？** | **必须放 Host Plane** | `dsh-token-meter` 曾被放进各预设的 `compaction` 隔离域——导致 `minimal` 会话能不能显示上下文计量条，竟然取决于进程启动以来有没有别的会话恰好开过 `standard`！迁回 Host 后，所有预设共享同一计量器，只各自选择压缩后端 |
| **只向分层注册表（`tools`/`systemPrompt`/`skill`）做单 Agent 贡献，或组内自洽的有状态后端？** | **放 Preset Plane**（有服务则加 `isolate`） | `persona`、`tool-*`、`agent-instructions`、`plan-mode`（`isolate: planMode`）、`compaction-basic`（`isolate: compaction`）、持久终端（`isolate: terminals`） |

---

[← 上一篇：04 · Creator 模式](./04-creator-mode.md) · [返回总览 `answer.md`](./answer.md) · [源码与命令索引 `reference.md` →](./reference.md)
