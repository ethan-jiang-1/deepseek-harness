# Session 格式世代与迁移

> **为什么单独有这一页**：只要 `Session` 持久化进磁盘上的 `.jsonl`，软件升级就必须正面回答三件会直接影响用户数据安全的事——**旧版本写下的日志今天还能不能无损读回？未来版本写出的日志被当前版本打开时，会不会因为猜字段而静默损坏？读阶段做迁移试探时，会不会不小心把用户原本可读的历史文件改残？** 仓内把规格拆在 `docs/session-format-status.md` 与各个 `session-format-v*-to-v*` 迁移包里；本页把「版本权威如何立、五代格式究竟解决什么矛盾、读写两条路径为何严格隔离」收拢成一条主线。
>
> **怎么读这页**：先看第一张世代表把握 `v0 → v4` 每次递增是为了解决哪类结构瓶颈（不必一次背完所有事件字段），再读「读方向」和「读准备与写发布」理解 DSH 怎样同时守住「不丢历史」和「绝不误读未来格式」。源码线索见文末 `## 源码入口`。

`SESSION_FORMAT_VERSION` 是代码里唯一手维护的写者版本权威；由它生成的 build-static catalog 把「从最早支持世代到当前写者版本」的完整相邻迁移链固化进构建产物，profile 挂载既不能增删也不能重排任何一条边。默认 profile 挂载 JSONL 持久化（`@deepseek-ai/dsh-session-persistence-jsonl`，用 zstd 拼接多帧容器压缩，支持追加与批量恢复）；仓内同时随发非实验性的可选 SQLite 提供者 `@deepseek-ai/dsh-session-persistence-sqlite`（`SCHEMA_VERSION = 3`，一行一事件、内置 `session_*` SQL 视图、默认 `coldAfterDays: 30` 冷归档、`recovery: 'replace' | 'report'`），首次打开已有 JSONL 历史时同样经相邻迁移链逻辑导入并保留源 JSONL 字节，自身数据库布局演进则由单调 `SCHEMA_VERSION` 与有序数据库升级步骤承担。

![格式世代与迁移管线](./figures/session-generations.svg)

本篇只讲格式世代与迁移机制（事件信封、surface 与 required-on-read 见 [`01-session-event-map.md`](./01-session-event-map.md)；inbox 与 turn 时序见 [`02-inbox-wakeup-and-turn-timing.md`](./02-inbox-wakeup-and-turn-timing.md)）；前置决策与规格出处见 [`2026-08-31-released-session-format-migrations`](../../.agents/notes/implemented/architecture/2026-08-31-released-session-format-migrations.md) 与 [`2026-09-05-read-only-session-migration-preparation`](../../.agents/notes/implemented/architecture/2026-09-05-read-only-session-migration-preparation.md)。

## 五个世代各自解决了什么

写者常量是单调整数，没有 major/minor；**写者决定 bump**，不是「新读者能吞什么」。够格的是结构变化：header 形状、`SessionEvent` 信封、核心事件语义、surface 机制；**加一个普通事件类型不 bump**，那是 `ignorable` 的工作（`packages/core/session/src/types.ts` 的 `SESSION_FORMAT_VERSION` JSDoc）。

| 世代 | 该代解决的问题 | 物理布局与文件名 | 该代边的准入与拒绝策略 |
|---|---|---|---|
| v0 | alpha 已发布的原始世代：packed row；system 写在 `request/header.data.header.system`；**每个 surface 事件已必须携带放置标记**（v0 冻结边的 `applySurface` 在缺 `surfaceOp` 时抛 `… requires a surfaceOp marker`，`packages/session/session-format-v0-to-v1/src/relationships.ts`；已发布 v0 日志的每个 surface 事件都带 marker，见 `snapshots/session/{text-turn,packed-chunks}/session.jsonl`） | `session.jsonl[.zstd]`（`packages/session/session-format/src/filename.ts`） | v0→v1 自称 identity format edge（`packages/session/session-format-v0-to-v1/src/migration.ts`），但承接一批有界 legacy 规范化：`steering/message`→`user/message`、`compact/*`→`compaction/*`、去掉 `turn/start.trigger`、为 legacy message/retry 链/compaction 组补确定性 id、去掉 `request/header.header.messagePrefix`；`request/header-delta`、`mode/set` 与 `request/header` 的 `fallback` reason 直接拒迁（`packages/session/session-format-v0-to-v1/README.md` 的 Use this package 段） |
| v1 | 机制世代：静态相邻 catalog、header-only 描述符、精确世代 JSONL 发布、current-only 还原；同时定义「已发布世代」本身的义务 | 仍是 packed row 解码 | v1→v2 是**基数变化**：顶层 token 级 `assistant/chunk` 消失，改为 attempt 结算内嵌 stream（`packages/session/session-format-v1-to-v2/src/migration.ts`）；因为基数变了，幸存事件密集重编号，所有**已声明的**同会话引用（envelope 的来源事件引用、surface 替换端点、command source events、compaction range/shadowed 列表、title message 列表）必须重映射；指向被消费 chunk 的引用一律拒迁，跨切一次 attempt 的 inherited cut 也拒迁 |
| v2 | 把每个 chunk 一个顶层事件的信封重复压回一条结算：`assistant/message` 内嵌 `stream`，log-only `assistant/attempt` 保存未产生 surface message 的尝试 | 一行一事件；header 要求 `isSeeded`、不存数值 cut，cut 由最后一个 `session/end-seed { inherited: true }` 推导 | v2 读侧沿用「一行一事件」布局直接解码，没有额外的 legacy 规范化；v2→v3 这条 outgoing 边的准入与拒绝策略见下行（唯一规格 `packages/session/session-format-v2-to-v3/README.md`） |
| v3 | 同一事件在内存、持久文件、浏览器三个读者面前只有一种拼写：四类 surface 事件必须带 `surfaceOp`，system prompt 从 header 提升为受保护的 surface 节点，PTC 词表与 plugin 归因改名 | 一行一事件 + `session.vN.jsonl` 世代文件名 | 唯一规格是 `packages/session/session-format-v2-to-v3/README.md`（system head、sequence references、PTC vocabulary、canonical envelopes、delivery guards、source audit）；header 迁移顺带把 `agentPreset === 'code'` 改名为 `ptc`（`packages/session/session-format-v2-to-v3/src/migration.ts`） |
| v4（当前写者） | **真实内容迁移**：tool/result 从 user-message 的 wrapper block 提升为一等 tool-role message（`toolCallId` 到 message 层、扁平 content、error 可带 `reason`）；message source 的 `plugin` 属性改名为 `kind`；新增第五类 surface 事件 `developer/message`；turn/end 新增 `forked` reason（fork seed 专写）；`request/header.header.system` 退役 | 同前 | 唯一规格是 `packages/session/session-format-v3-to-v4/README.md`；两条硬性前置——**child evidence 绑定**（裸 `createStage()` 抛错，body 迁移必须经 `createSessionFormatV3ToV4(children)` 绑定 direct-child 证据，`src/migration.ts`；JSONL 读 child 日志收集 facts、单 child 失败隔离为 unavailable fact，`session-persistence-jsonl/src/catalog-migration.ts`）与 **generation-aware delivery validation**（`delivery-accepted` marker 只有等于当前代才是 active watermark，宣称目标代的 source marker 拒迁，`src/migration.ts`、`src/validation.ts`）；未知 ignorable 事件 namespacing 为 `plugin:<type>`，未知 required 拒迁 |

### 权威与门禁

| 权威 | 位置 | 内容 |
|---|---|---|
| 写入器常量 | `packages/core/session/src/types.ts`（`SESSION_FORMAT_VERSION`） | `SESSION_FORMAT_VERSION = 4`，代码中唯一手维护的 current-writer 数字（`docs/session-format-status.md`）。包版本、codec 导出名、fixture 文件名、projection-cache 版本都不是权威 |
| 生成器 | `scripts/gen-session-format-catalog.ts` | 读常量、要求 `to === from + 1`、包名与目录名匹配、每个 step 恰好一个包、inventory 正好止于 current；拒绝 gap、重复边、多余边、未知元数据成员、缺 peer+dev 依赖 |
| 静态 catalog | `packages/session/session-format-catalog/src/generated.ts` | `sessionFormatCatalogOptions`（`currentVersion: 4`、5 个 codec（v0–v4）、4 条相邻边、`currentEncoder` = v4 codec）与 `sessionFormatCatalog`；生成头声明 do not edit by hand，直接 import 各历史包 |
| 链的自我校验 | `packages/session/session-format/src/chain.ts`、`catalog.ts` | 模块初始化拒绝缺失边、codec 缺失/重复/超前；与挂载无关：catalog 是 build-static 的，profile 不能增删或重排一条边（`packages/session/session-format-catalog/README.md`） |
| 定型记录 | `docs/session-format-status.md`（Finalization record） | `latestFinalizedVersion: 4`（checkpoint `docs/persistence-changes/finalized/v4.json`） |
| 发布记录 | `docs/session-format-status.md`（Release record） | `latestReleasedVersion` 与 `evidenceTag`——当前**已定型且已发布**（两条记录读数相同），定型与发布是两份独立记录，要分开读 |
| 发布记录门禁 | `scripts/doc-standard.spec.ts` | 只允许 record 两字段、双语相等、证据链接一致、`latestReleasedVersion` 不超过 writer；**不做网络查询**，不证明记录是最新的 |
| 类型变更登记 | [`docs/persistence-changes/`](../../docs/persistence-changes/README.md)（逐笔 ack 的权威目录，不做手抄清单） | 已发布持久化类型的每次变更用 ack 记录声明与兼容性；满足 reader 兼容规则的同版本变更走这一层，**不改 `SESSION_FORMAT_VERSION`**（流程见 [`docs/cookbook/reviewing-persistence-type-changes.md`](../../docs/cookbook/reviewing-persistence-type-changes.md)，规则见 [`docs/persistence-changes/README.md`](../../docs/persistence-changes/README.md)） |
| 各代 frozen inventory | 各 edge 包的 `src/dispositions.ts` / `src/validation.ts`；V2→V3 以 `packages/session/session-format-v2-to-v3/README.md`、V3→V4 以 `packages/session/session-format-v3-to-v4/README.md` 为唯一规格 | 每一代自己的准入清单与转换规则；单一规格归属见 [`2026-08-31-released-session-format-migrations`](../../.agents/notes/implemented/architecture/2026-08-31-released-session-format-migrations.md) |
| SQLite 物理布局版本 | `packages/session/session-persistence-sqlite/src/schema.ts`（`SCHEMA_VERSION = 3`） | 独立于逻辑事件世代的 SQLite 单调物理 schema 版本，配合 `src/migrations/index.ts` 做事务内按步升级；`recovery: 'replace' \| 'report'`、`coldAfterDays: 30` |

**版本状态是推导出来的，不是旗标**：`docs/session-format-status.md` 明确没有独立的 released 布尔，状态由「写者常量」与「release record」比较得出；发布独立于源码开发，alpha/beta/rc 发布同样建立已发布格式义务，GitHub 的 prerelease 旗标不使持久化用户数据变成一次性。

文档措辞按 `docs/session-format-status.md` 的规则：通用行为写「当前格式」「下一个相邻版本」，只有固定迁移输入输出、wire schema、历史证据和测试才写死数字。因此本页与 `01-session-event-map.md` 只在迁移表、历史规格和源码锚点上出现具体版本号。

## 读方向：四条语义

**同版本（stored === current）**：正常读。catalog 的 `createRestore()` 走 `CurrentSessionFormatRestore`（`packages/session/session-format/src/catalog.ts`）；`validation: 'current'` 时再跑 `restoreCurrent`，JSONL 生产路径用 `validation: 'transformed'`，此时 current 输入只过 codec 校验。

**更新版本（stored > current）**：拒绝，方向明确。catalog 层返回 `status: 'unsupported'`，reason 为 `stored Session uses newer format vN; this build writes vM`（`packages/session/session-format/src/catalog.ts`）；JSONL 层抛 `SessionFormatUnsupportedError`，文案由 `sessionFormatVersionRefusal()` 生成——「the log was written by a newer harness — upgrade the harness to open it」，并附 raw log 路径（`packages/session/session-persistence/src/errors.ts`；抛出点 `packages/session/session-persistence-jsonl/src/index.ts`）。分类发生在**解析当前 header 形状与任何事件行之前**（`packages/session/session-persistence-jsonl/src/format.ts` 的 `refuseForeignFormatVersion()`），因为未来格式未必满足本 build 的结构检查——用户必须看到「升级 harness」，永远不是「corrupt」。`resolveCurrentLog()` 回答的是「当前世代文件是否存在」：对更新世代抛错，对更旧世代返回 `undefined`（`packages/session/session-persistence-jsonl/src/index.ts`）。

**更旧版本（stored < current）**：**迁移**。catalog 建一条 `MigratingSessionFormatRestore`，按 source→target 顺序创建每个 artifact 的 stage，用 context 反向连接（`packages/session/session-format/src/catalog.ts`）。管线是 JSONL 记录 → 该世代的物理行解码器 → v0-to-v1 stage → v1-to-v2 stage → v2-to-v3 stage → v3-to-v4 stage（该边需 child evidence 绑定，见世代表）→ current 事件收集器（[`2026-08-31-released-session-format-migrations`](../../.agents/notes/implemented/architecture/2026-08-31-released-session-format-migrations.md) 的 pipeline 段）。迁移 stage 或 transformed-target 校验失败 → `SessionFormatUnsupportedMigrationError`（`packages/session/session-format/src/error.ts`；抛出点 `packages/session/session-format/src/catalog.ts`），JSONL 层转成 `SessionFormatUnsupportedError` 并注明 source artifact 不变；物理解码失败仍是 corruption。**旧世代不是 fallback、不是降级承诺**：保留的世代只供 operator 检查。

**未知事件类型**分两种情况。同版本读时，`validateStoredEvents()` 只在 `!KNOWN_SESSION_EVENT_TYPES.has(type) && ignorable !== true` 时拒（`packages/session/session-persistence/src/storage-contract.ts`）——缺省 = required，`ignorable: true` 才可跳过。跨历史边时更严：v0→v1 的 frozen inventory 拒绝一切未知历史事件类型，**包括带 `ignorable: true` 的**，已知 payload 的未审计成员也拒（[`2026-08-31-alpha-historical-unknown-event-refusal`](../../.agents/notes/implemented/architecture/2026-08-31-alpha-historical-unknown-event-refusal.md)）。理由：基数保持型迁移必须证明每个被保留 payload 在目标世代仍语义有效。守卫留在读侧：`append` 不查词表。

## 三类错误与它们的界线

`SessionFormatUnsupportedError` 与 `SessionPersistenceCorruptionError` 刻意分开：前者表示「没有任何东西损坏」，raw log 原样可读（`packages/session/session-persistence/src/errors.ts`）；后者表示物理行本身无法解码。迁移层的 `SessionFormatUnsupportedMigrationError` 继承 `SessionFormatError`（`packages/session/session-format/src/error.ts`），表示「可读的 artifact，但该来源策略没有受支持的转换」，由 JSONL 后端转译成对用户可见的 unsupported 错误。

## 读准备与写发布

读 open 只在内存准备，不落盘：`requireStoredLog()` 对 `< SESSION_FORMAT_VERSION` 走迁移准备，用单飞表 + `AbortController` + waiters 共享一次解码，`prepareStoredMigration()` 只解码与迁移（`packages/session/session-persistence-jsonl/src/index.ts`）。写 open 才发布：`publishStoredMigration()` 经 `publishPreparedMigration()`（`packages/session/session-persistence-jsonl/src/generation.ts`）在返回可写句柄**之前**完成 encode + sync + Worker 校验 + 无覆盖发布（[`2026-09-05-read-only-session-migration-preparation`](../../.agents/notes/implemented/architecture/2026-09-05-read-only-session-migration-preparation.md)）。

迁移**从不移动、覆盖或删除**已提交世代，只写最终 current 目标；中间版本只作为 stage 状态存在；历史 header（如带 `seedLength` 的旧形状）在进入当前 `SessionHeader` 之前已由迁移链翻译完毕，当前逻辑 header 拒绝该字段（[`2026-08-31-released-session-format-migrations`](../../.agents/notes/implemented/architecture/2026-08-31-released-session-format-migrations.md)）。JSONL 后端构造时断言 `sessionFormatCatalog.currentVersion === SESSION_FORMAT_VERSION`，不等即抛（`packages/session/session-persistence-jsonl/src/index.ts`）。

**世代寻址与 projection-cache**：`ctx.sessionProjectionCache` 记录携带 `formatVersion` 与生命周期身份，并经 `ctx.sessionData.getStatesFromCache()` / `ctx.sessionProjections.getProjectionsFromCache(header, keys?, { acceptLowerFormatVersion? })` 读取。默认要求记录的 `formatVersion` 等于 `header.version`，换代不能绕过基数变化型迁移；仅当调用方显式传 `acceptLowerFormatVersion: true` 时（例如列表页读取跨代不变的 `['title']`），才允许解码更低格式世代的存储行，更高世代的记录永不接受。

## 源码入口

| 路径 | 角色 |
|---|---|
| `packages/core/session/src/types.ts` | 写者常量、`SessionHeader.version`、`SessionEventMap`、`SurfaceEventType` |
| `packages/session/session-format/src/` | Stage / chain / catalog 协议、`SessionFormatError` 家族、世代文件名规则 |
| `packages/session/session-format-catalog/src/generated.ts` | 生成式 build-static catalog（codec 调度 + 完整相邻链） |
| `packages/session/session-format-v0-to-v1/`、`-v1-to-v2/`、`-v2-to-v3/`、`-v3-to-v4/` | 四条相邻边各自的历史词表、转换与拒绝策略 |
| `packages/session/session-persistence-jsonl/src/format.ts`、`generation.ts`、`index.ts` | JSONL 物理行解码、外来版本分类、读准备 / 写发布 |
| `packages/session/session-persistence-sqlite/src/schema.ts`、`migrations/`、`persistence.ts` | 可选 SQLite 提供者（`SCHEMA_VERSION = 3`、一行一事件、冷归档与 JSONL 逻辑导入） |
| `packages/session/session-projection-cache/src/index.ts` | 绑定 `formatVersion` 的投影缓存与 `checkpointRowsForHeader()` |
| `scripts/gen-session-format-catalog.ts` | catalog 生成器与相邻性门禁 |
| [`docs/session-format-status.md`](../../docs/session-format-status.md) | 写者 / 已发布格式 / 发布状态的唯一权威页 |
