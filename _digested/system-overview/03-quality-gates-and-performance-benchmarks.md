# 门禁聚合与性能基准树

> **为什么单独有这一页**：总览里各处都在提「规则由门禁守卫」「性能由基准把关」，如果只把它们当成仓库里的脚本背景一笔带过，本地改文档、加包或提 PR 时就既不知道该跑哪条命令自检，也容易在 CI 红灯前摸不着哪一族检查拦了什么。本页把 DSH 的执行守卫装置单独抽出来，讲清两件实际动手一定会用到的事：一个统一编排所有静态/测试/文档检查的聚合器（`run-gates.ts`），以及一条刻意避开 TSX、贴近发布运行态的性能基准通道。
>
> 源码核验入口：[`scripts/run-gates.ts`](../../scripts/run-gates.ts)、[`scripts/verify-*.ts`](../../scripts/)、[`benchmarks/`](../../benchmarks/)、[`vitest.bench.config.ts`](../../vitest.bench.config.ts)、[`.github/workflows/`](../../.github/workflows/)。

## 一个聚合器，两种用法

`scripts/run-gates.ts` 是唯一的门禁聚合器，所有机械可检查的规则都注册成它的一个 leaf。leaf 有两种消费方式：本地按 outgoing diff 选最小的可信子集，CI 按 mode 跑完整矩阵。

CI mode（`scripts/run-gates.ts` 的 `Mode` 联合，共 24 个）：`ci-primary`、`ci-linux-primary`、`ci-static`、`ci-lint-contracts-ready`、`ci-coverage`、`ci-coverage-shard`、`ci-unit`、`ci-bench`、`ci-bench-prebuilt`、`ci-snapshot`、`ci-artifacts`、`ci-consumers`、`ci-build`、`ci-consumers-prebuilt`、`ci-web-snapshot-prebuilt`、`ci-windows-blocking`、`ci-windows-complete`、`ci-windows-observational-ready`、`node-compat`、`check-all`、`hygiene`、`doc-sync`、`doc-quick`、`i18n`。`doc-quick`（无构建）与 `doc-sync`（全部文档门禁）是文档侧的两个聚合入口；`i18n` 归集包国际化检查；`ci-build` 与 `*-prebuilt` 支持构件一次构建、多车道消费；Windows 三档与 `node-compat` 覆盖跨平台面。

`pnpm run build` 是 `scripts/build.ts` 的单依赖图（追加 `--stage-dsh-docs`）：`build:artifacts` 产出 `lib/types`、tsdown 运行时包、原生模块与 Web 产物，`build:check` 用**当前**构建产物类型检查聚合的 tests/scripts（`--scope typecheck` 则供 `pnpm run typecheck` 做无打包全量类型检查）；host-check/client-check 只 `needs` 本面的 `-src` 编译，与剩余 artifact 步骤重叠，不是「先全部 artifacts 再 check」的硬顺序（`scripts/build.ts`，头注释也写明 aggregate checks overlap the remaining artifact steps）。

## leaf 家族

按被检查的对象分族，不是按实现方式：

| 家族 | 代表 leaf | 检查什么 |
|------|-----------|----------|
| 生成的目录 | `verify-tool-catalog`、`verify-config-catalog`、`verify-persistence-catalog`、`verify-cordis-catalog`、`verify-cordis-inspect-catalog`、`verify-client-catalog`、`verify-official-bundle-catalog`、`verify-doc-graphs`、`verify-cli-help`、`verify-sdk-preset-patches`、`verify-provider-data`（`gen-dependency-catalog` 与 `gen-module-graph` 为按需生成器，不设 `verify-*` 门禁；另有独立脚本 `verify-cordis-api` 与 `verify-third-party-notices` 挂在 `package.json`，未注册进 `run-gates.ts`） | 目录与源码是否同步（freshness） |
| 包与合同 | `verify-export-jsdoc`、`verify-tsconfig-paths`、`verify-type-equiv`、`verify-runtime-closure`、`verify-package-paths`、`verify-package-meta`、`verify-package-dependencies`、`verify-optional-dependency-imports`、`verify-dsh-package-licenses`、`verify-node-next-types`、`verify-client-package-consumer-types`、`verify-typescript-compiler`、`verify-plugin-entry-exports`、`verify-repository-references`（另有独立脚本 `verify-npm-install-layout` 挂在 `package.json`，未注册进 `run-gates.ts`） | 导出文档、项目引用与类型等价、许可证、依赖与消费端类型契约 |
| 产品使用与实验隔离 | `verify-product-use`、`verify-default-product-isolation`、`verify-plugin-packages` | 非实验包要么被有效使用、要么显式分类；release 侧不得依赖实验包 |
| package README | `verify-package-readme-model-experience`、`verify-package-readme-limitations`、`verify-package-readme-summaries`、`verify-subsystem-pages` | README 的三段合同与 100 词摘要 |
| 文档 | `verify-md-links`、`verify-md-wrap`、`verify-mermaid`、`verify-doc-refs`、`verify-doc-budgets`、`verify-doc-ownership`、`verify-translation-pairing`、`verify-translation-prompt`、`verify-public-repository-links`、`verify-upgrade-guides`、`verify-concrete-terms` | 链接、引用、字数预算、文档归属、双语配对、升级指南与术语 |
| 运行时组合 | `verify-cordis-config`、`verify-application-entrypoints`、`verify-config-source-ownership`、`verify-no-top-level-await`、`verify-skill-invocation-metadata`、`verify-workflow-guest` | 配置能不能解析、入口分类与模块形态 |
| 客户端界面与国际化 | `verify-client-packages`、`verify-client-domain-graph`、`verify-client-route-resolution`、`verify-client-ui-i18n`、`verify-css-selectors`、`verify-theme-attributes`、`verify-installer-locales`、`verify-locale-metadata` | client 包依赖方向、路由解析、样式/主题隔离与界面文案/本地化归属 |
| 会话格式 | `verify-session-format-catalog`、`verify-persistence-catalog`、`verify-persistence-changes`、`verify-persistence-formats`、`verify-persistence-releases`（另有独立脚本 `verify-v3-event-vocabulary` 挂在 `package.json`，未注册进 `run-gates.ts`） | 迁移链、目录、ack 与事件词表一致 |
| Agent Note 治理 | `verify-agent-note-classification`、`verify-agent-note-format`、`verify-archived-agent-notes` | note 的分类、格式与归档冻结 |
| 出口、代码卫生与治理策略 | `verify-no-bare-dispatcher`、`verify-no-unknown-casts`、`verify-no-new-deprecated-api-uses`、`verify-no-nested-ternary`、`verify-empty-catch`、`verify-typed-errors`、`verify-cordis-root`、`verify-plugin-record-callers`、`verify-exec-host-functions`、`test:approval-policy`、`test:issue-management`、`test:stale-pull-requests` | 见下 |

`verify-no-bare-dispatcher` 与 `test:approval-policy` 是两条**策略型**门禁：前者拒绝本包之外以 `new Agent(...)` 覆盖全局 dispatcher（见 [`../capability-seams/execution/02-native-containment.md`](../capability-seams/execution/02-native-containment.md)），后者钉加权审批策略。`verify-no-unknown-casts` 属于结构门禁，把 `as unknown` 白名单钉死在既有基线上。策略门禁与结构门禁的区别是：结构门禁读代码形状，策略门禁读一个部署可变的决定。

## 性能基准树

`benchmarks/` 是顶层独立 workspace（私有 `@deepseek-ai/dsh-benchmarks`），拥有**仓库级**性能门禁——被测用户路径跨包所有权的那种。包内诊断不进来，改用 `.perf.ts` 后缀留在各自 owner 旁边。

组织方式与包树相反：**一个目录一条被测用户路径**，不镜像 `packages/`。当前共 **13 条**被测用户路径目录（16 个基准文件）：`active-stream-reconnect`、`agent-continuation`、`conversation-fold`、`first-request`、`historical-image`、`long-session-browser`、`rightbar-drag-browser`、`session-corpus`、`session-open`、`terminal-io`、`tool-history-browser`、`user-text`、`web-startup`（`support/` 为被复用的跨基准支撑模块，不单独算一条路径）。

宿主面用例用 `*.bench.ts`，客户端面用 `*.bench.client.ts`；worker、fixture 与 support 模块不带 bench 后缀。`test:bench` 先构建 workspace 库、`benchmarks/.dsh-build/` 的 worker 与 Web 产物，再经 `scripts/run-bench-suite.ts` 分两阶段交给 Vitest 执行（`first` 阶段以 `fileParallelism: true`、`maxWorkers: 2` 并行跑语料/CPU 基准，`last` 阶段对 `SERIAL_BENCH_FILES` 中的浏览器、帧率与子进程启动类文件显式以 `--no-file-parallelism --maxWorkers=1` 单文件串行执行，且失败阶段整段重跑一次）；计时的 CPU 工作在 worker 里跑**普通 Node 且不带 TypeScript loader**，所以运行时 import 必须解析到构建产物 `lib/`——这条与源码平面的 `paths` 映射是两套，不能混（见 [`../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md`](../surfaces-entrypoints/01-source-and-built-launchers-and-headless-output.md)）。

几条硬约束：输入必须由被评审的常量合成，**禁止**用录制的 Session、用户材料、外部仓库或网络服务；进程级墙钟与内存采样在全新子进程里跑，带私有 `mkdtemp` 根；纯同步折叠每条样本造一棵新对象图，不得改进程全局状态；参考机器的期望值与 CI 的时间尺度、方差余量分开记录，时间尺度不施加到内存或无量纲比值；环境变量**不能**覆盖性能预算；`test:bench:memory`（`scripts/run-memory-pressure-bench.ts`）另在 4 GiB / 8 GiB 无 swap cgroup 下复验内存压力基准。

## 与「可执行反馈」的关系

门禁家族回答的是「规则有没有红灯」，基准树回答的是「性能有没有回退」。两者都是把判断从人脑搬到机器上：一条规则写进 prose 会腐烂，写成 leaf 就会在 CI 里拦住人。

因此加一条规则的正确形状是加一个 leaf 并在 `run-gates.ts` 注册，而不是加一段文档；加一条性能约束的正确形状是在 `benchmarks/` 下加一条被测用户路径，而不是加一个包内计时。判断梯度的这一层见 [`../harness-idea/03-paved-road.md`](../harness-idea/03-paved-road.md)。

## 源码入口

| 路径 | 角色 |
|------|------|
| [`scripts/run-gates.ts`](../../scripts/run-gates.ts) | 聚合器：leaf 注册、mode 组合、本地子集选择 |
| `scripts/verify-*.ts` | 各 leaf 的实现（`run-gates.ts` 四类构造器 `pnpmScript` / `pnpmExec` / `ciBuildGate` / `ciArtifactBuildGate` 按 24 个 mode 组合） |
| [`scripts/build.ts`](../../scripts/build.ts) | `complete` / `artifacts` / `check` / `typecheck` 四个 build scope 的实现 |
| [`benchmarks/`](../../benchmarks/) | 仓库级性能门禁与 13 条被测用户路径（[`AGENTS.md`](../../benchmarks/AGENTS.md) 是它的规则） |
| [`vitest.bench.config.ts`](../../vitest.bench.config.ts) | 基准运行配置（默认 `fileParallelism: true`、`maxWorkers: 2`）；[`scripts/run-bench-suite.ts`](../../scripts/run-bench-suite.ts) 拆分为并行 `first` 与串行 `last`（`SERIAL_BENCH_FILES`）两阶段并整段重试一次 |
| [`docs/testing.md`](../../docs/testing.md) | 测试分层、快照归属与 subprocess 启动模式的完整策略 |
