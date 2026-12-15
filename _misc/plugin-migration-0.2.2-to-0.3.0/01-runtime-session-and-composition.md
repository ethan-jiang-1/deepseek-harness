# 01 · 运行基座、Cordis、Session 与组合清单

这一章涵盖**不限定于某一个业务域、几乎所有 DSH 插件都可能踩到**的底层变化：Node 与包管理器基线、`@deepseek-ai/dsh-session` 拆包、Cordis `4.0.0-rc.12`、插件兼容性预检、会话数据服务、组合清单与 profile 的包解析规则。

---

## 1. Node.js 与工具链基线

- **变化**：`engines.node` 从 `>=24.9.0` 改为 **`^24.22.3 || >=26.13.1`**——24 线必须 `24.22.3` 或更高，26 线必须 `26.13.1` 或更高（这些是自带 2026-11 undici 安全修复的首批版本）。见 `docs/upgrade-guide/v0.2.3-alpha.1/node-24-22-3/guide.md`。
- **外部插件需要做什么**：
  - 插件 `package.json` 的 `engines.node` 同步为 `^24.22.3 || >=26.13.1`（或更宽，但**不得**只写 `>=24.9.0`）。
  - 本地 / 容器 / CI 的 Node 版本引到 `24.22.3+` 或 `26.13.1+`；`pnpm` 仍是 `11.28.5`（`packageManager` 未变）。
  - 源码仓工具链变化：`build:lib:*` 改用 `tsc-compat`，新增 `typescript7`（`7.1.0-beta`）与 `tsrs`；`package.json` 的 `dsh` / `start:web` 脚本加了 `--heapsnapshot-near-heap-limit=1 --report-on-fatalerror`。**只影响 DSH 仓自己**，外部插件不需要跟。

---

## 2. `@deepseek-ai/dsh-session` 拆包（本轮最宽的破坏性变化）

- **变化**（见 `docs/upgrade-guide/v0.2.3-alpha.3/session-store-package/guide.md`）：`@deepseek-ai/dsh-session` 过去既是提供 `ctx.sessions` 的插件，也是其他包导入的库。现在分成两个包加一个数据包：
  - **`@deepseek-ai/dsh-session`**：纯库，两个入口（根与 `/types`）；`Session`、`SessionStore` 声明为 **interface**；**没有 default export、没有 `apply`**。
  - **`@deepseek-ai/dsh-session-store`**：提供 `ctx.sessions` 的插件；默认导出 `SessionStore` 服务类，并导出 `Session` 类与 `appendPluginRecord`、`foldSurface`、`canonicalHeader`、`headerEquals`、`foldRequestHeader`、`validateSessionLog`、`SessionPreparation`、`pluginRecordOf` 等一批名字。
  - **`@deepseek-ai/dsh-session-data`**：会话数据 seam（见 `docs/upgrade-guide/v0.2.3-alpha.3/session-data-package/guide.md`）；建、恢复、读、fork 走 **`ctx.sessionData`**。
- **症状**：
  - 组合里写 `- name: '@deepseek-ai/dsh-session'` 的行**启动失败**：loader 报 `invalid plugin, expect function or object with an "apply" method, received object`，注入 `sessions` 的插件也不启动。
  - 从 `dsh-session` 值导入 `Session` / `SessionStore`：`does not provide an export named`。
  - 导入 `/surface`、`/fork`、`/locale/*.json` 子路径：`ERR_PACKAGE_PATH_NOT_EXPORTED`（`dsh-session` 现在只导出 `.`、`./types`、`./src/*`、`./package.json`）。
- **迁移**：
  1. 所有 `cordis.yml` / patch / overlay 中说明 `@deepseek-ai/dsh-session` 的行，改名为 `@deepseek-ai/dsh-session-store`，**保留行 id**（shipped bundle 用 id `session`）：

     ```yaml
     - id: session
       name: '@deepseek-ai/dsh-session-store'
     ```
  2. 导入搬迁（表见原指南）：`Session`/`SessionStore` 作值时从 `dsh-session-store`；类型注解继续用 `dsh-session` 的 interface；`foldSurface` 从 `dsh-session-store` 导入；`SurfaceManager` 不再导出，改读 `session.surface`（类型 `SessionSurface`）。
  3. 造会话走 `ctx.sessionData`（`create` / `open` / `fork`）；旧的 `SessionStore` 创建/fork 重载删除。
  4. 声明 `@deepseek-ai/dsh-session-store` / `-data` 到 `package.json`（与 `dsh-session` 同一节）。
- **持久化数据不变**（`SESSION_FORMAT_VERSION` 仍 4）。

---

## 3. Cordis `4.0.0-rc.12` / Loader `1.0.0-rc.9` / Include `1.2.0`

- **变化**：
  - `ctx.root` → **`ctx[Context.root]`**（Cordis `4.0.0-rc.12`）；service `intercept-metadata` API 改名。见 `docs/upgrade-guide/v0.2.2-rc.2/cordis-root-and-intercept-metadata/guide.md`。
  - Loader `1.0.0-rc.9` + Include `1.2.0`：**解析 YAML 1.2**、拒绝畸形 entry、`applyEntryPatches` 返回 `PatchResult`。见 `docs/upgrade-guide/v0.2.2-rc.3/cordis-loader-entry-validation/guide.md`。
  - `ctx.emit()` 现在会跑**每个** listener，把它们同步抛的错收成一个 `AggregateError`；listener 返回的 rejected Promise 只记日志，不再逃逸。见 `docs/upgrade-guide/v0.2.3-alpha.3/cordis-emit-error-isolation/guide.md`。
  - 正在 dispatch 中**先被注销**的 listener 不再执行（所有 dispatch 模式都跳过；waterfall 链继续下一个 listener）。见 `docs/upgrade-guide/v0.2.3-alpha.3/cordis-listener-removal-snapshot/guide.md`。
  - `vendor/im/` 进入 workspace 列表；Vendor 目录从 9 个变 12 个（+`element`、`fetch-file`、`http`、`im`）。
- **外部插件需要做什么**：
  - `rg "ctx\.root\b"` 替换为 `ctx[Context.root]`（或直接用 `ctx`）；`intercept-metadata` 改新 API。
  - 把 `ctx.on` 里注册失败的 listener 当成可聚合错误处理；不要依赖 `emit` 抛出的原始同步错误。
  - 若解析自定义 cordis.yml，按 YAML 1.2 复核（`1.0.0-rc.9` 起会拒绝 malformed entry）。

---

## 4. 插件兼容性预检：`engines.dsh` 与 DSH peer（**启动时就会拦**）

- **变化/现状**：`app-boot` 在把行交给 Loader 前做兼容性预检（`packages/boot/app-boot/src/plugin-compatibility.ts`、`compatibility-preflight.ts`）：
  - **有 `engines.dsh` 时只看它**，DSH peer 范围被忽略；
  - 否则对每个 `@deepseek-ai/dsh` / `@deepseek-ai/dsh-*` peer 取范围（`workspace:*` 等按运行时版本算）；
  - 预发布版本参与范围判断（`includePrerelease: true`）。
  - 不匹配的行**被加 `disabled` 并打印** `dsh: disabling profile plugin row <id>: <range>`；**不是崩溃**，但该行不加载。
  - 豁免是**精确的一对** `包@版本 × 运行时版本`，存在 profile 的 `compatibility.json`，通过 `dsh plugin --profile <p> allow-version <name>@<version> --dsh-version <runtime> --accept-risk` 持久化；`version-exemptions` 列出、`revoke-version` 撤销。**豁免不授权依赖脚本。**
- **对插件作者**：
  - 把 `engines.dsh` 上限写对（例如 `>=0.2.2-rc.3 <0.4.0-0`），否则新版本一启动就「被自己禁用」。
  - 不给 `engines.dsh` 时，peer 里任何 `@deepseek-ai/dsh*` 的旧范围同样会触发拒绝。
  - Client 侧的 `dsh.client.inject` 引用一个**已不存在的包**时是**静默忽略**（`client-modules` 的 module graph 对 `graphRows.get(name)` 为 `undefined` 时 `continue`），不会像 `require('x')` 那样抛 `missed the module table`——功能会悄悄消失，要逐项对 `dsh.client.inject` 列表。

---

## 5. 组合清单与 profile 的包解析（`bundle-row-package-selection`）

- **变化**（见 `docs/upgrade-guide/v0.2.3-alpha.2/bundle-row-package-selection/guide.md`）：profile 里安装的同名包**不再替换** bundle 插入的同名行。bundle 行加载的是 **bundle 自己**（在其 `dependencies`/`optionalDependencies` 中声明时）的包；多个 bundle 插入同名时按 `dsh.profile.bundles` 顺序决定。
- **迁移**：要替换 bundle 行，在 profile 的 `cordis.patch.yml` 里**禁用该行并插入按路径指向你副本的新行**；要把行保持在 dsh 自带的包上，把 bundle `package.json` 里的该依赖从 `dependencies` 移到 `peerDependencies` + `devDependencies`。验证：`dsh --profile <name> --dump-config` 找行 id，启动输出无 `disabling profile plugin row`。

---

## 6. 组合与 bundle 清单、`OFFICIAL_BUNDLES`/`OPTIONAL_BUNDLES` 的变化

- `cua-bundle` 退役 → CUA 变成内置 profile 设置（`docs/upgrade-guide/v0.3.0-rc.1/cua-bundle-retired/guide.md`）。
- `personalized-recommendations` 可选 bundle 退役（`docs/upgrade-guide/v0.2.2-rc.5/personalized-recommendations-bundle-retired/guide.md`）。
- `deepseek-chat-import` 不再是可选 bundle，Web 组合内置该行；入口改到 Settings → General（`docs/upgrade-guide/v0.2.3-alpha.4/deepseek-chat-import-bundle-retired/guide.md`）。
- base profile bundle 增加 `upstream-skills` 行（`docs/upgrade-guide/v0.2.2-rc.3/upstream-skills-base-row/guide.md`）——组合里 `skill` 行被 disable 时会出现 boot 警告。
- `viewer` 里的「设置 → Built-in plugins」章节与 `settings.plugins.tab` 槽删除；插件设置页改到 Plugins 页面（见 03）。

---

## 7. 持久化与 Session 格式

- `SESSION_FORMAT_VERSION` **保持 4**；SQLite `SCHEMA_VERSION` **保持 3**。
- 新增 **16 份 persistence-change 确认**（`docs/persistence-changes/2026-11-18-*` 起）：`cua-activity-context`、`cua-input-notices`、`side-session-origin`、`session-auto-resume-source`、`todo-reminder-source`、`latest-reminder-source`、`workspace-root-change-environment`、`session-origin-rewind`、`workspace-root-change-host`、`workspace-root-change`、`action-card-decision-event`、`im-message-source`、`timeline-priority-notice`、`sdk-prompt-time-zone`、`plugin-reference-source`、`system-section-admissions`。
- **单向兼容**：新版本写入的这些事件会被旧进程拒绝；共享 Session 存储目录的进程要同步升级。
- **`sqlite` 存储**：opt-in 的 SQLite Session store 现在**一行一个事件**，`frameEvents` 设置删除；旧数据库首次打开即升级，**之后旧版本打不开**（`docs/upgrade-guide/v0.2.3-alpha.2/sqlite-event-rows/guide.md`）。
- `session-construction-data`：会话构造改为消费可写的 Session 数据；静态工厂与 `SessionStore` 的创建/fork 重载删除（`docs/upgrade-guide/v0.2.3-alpha.3/session-construction-data/guide.md`）。
- `session-empty-seed`：空 seed 且无 fork 血缘时不再追加 `session/end-seed`。

---

## 8. 会话投影与 Session 状态（`v0.2.3-alpha.4` 第二批）

- `ctx.sessionData` 承接已注册的 Session 状态；`evaluateState`、投影 checkpoint 方法与投影缓存读立面删除（`docs/upgrade-guide/v0.2.3-alpha.4/session-state-map/guide.md`）。
- 投影变更流每驱动事件发一帧、带 log watermark、首帧客户端可见；`ProjectionSnapshot` 新增 `meta`/`error`，某 unit 的 `apply` 抛错后停在被接受的最后事件（`docs/upgrade-guide/v0.2.3-alpha.4/session-projection-publication/guide.md`、`docs/upgrade-guide/v0.2.3-alpha.4/session-projection-stopped-units/guide.md`）。
- `ctx.sessionProjectionCache.cachedPredecessorTitle` 删除，改用 `ctx.sessionProjections.getProjectionsFromCache(header, keys, { acceptLowerFormatVersion: true })`。

---

## 9. 其它基座变更（低优先，按需扫）

- `ctx.debounce`/`throttle` 语义未再变；`ctx.effect` 与 `ctx.inject` 签名未变。
- `hooks` 的 `agent-loop` 部分：`@deepseek-ai/dsh-agent-loop` 不再接受 `config.agents`、不再发 `agent-loop/config-start-failed`；创建/恢复 Agent 走 `ctx.agents`（`docs/upgrade-guide/v0.2.3-alpha.4/declarative-agent-config/guide.md`、`docs/upgrade-guide/v0.2.3-alpha.4/agent-creation-registry/guide.md`）。
- `working_directory` 工具与其包删除；模型请求的 cwd 行改由 `@deepseek-ai/dsh-working-directory-context` 提供（`docs/upgrade-guide/v0.2.2-rc.3/working-directory-tool-removed/guide.md`、`docs/upgrade-guide/v0.2.3-alpha.4/working-directory-context-plugin/guide.md`）。
- `profile-context` 把解析好的 overlay 换成 overlay 路径，每次组合重读（`docs/upgrade-guide/v0.2.2-rc.3/profile-context-overlay-paths/guide.md`）。
- `upstream-skills`、`latest-reminder` 等新包见 04。
