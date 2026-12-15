# DSH 插件升级适配全景手册（`0.2.2` → `0.3.0`）

本目录面向**在 DSH `0.2.2`（对齐 `0.2.2-rc.5`）上开发过外部插件、自定义 profile/bundle、Client UI 扩展或编排脚本的作者**，集中整理升级到 `0.3.0`（`0.3.0-rc.2`）时**所有“原来存在的东西变了/删了/换行为”的破坏性变更**，并给出一份可先执行的迁移计划。

> **为什么需要这份手册**：`0.2.2` → `0.3.0`（`dsh-v0.2.2-rc.5` → `dsh-v0.3.0-rc.2`，跨度 5,068 commits、14,753 个变更路径）不是常规补丁：**374 → 443 包**（+79 / −10）、**110 → 139 个 `ctx` 服务**（seam 35 → 41）、**135 篇新升级指南**、`@deepseek-ai/dsh-session` 拆包、工具执行器改名、**React 18 → 19**，以及 Node 门槛从 `>=24.9.0` 抬到 `^24.22.3 || >=26.13.1`。

**本手册的基线**：`dsh-v0.2.2-rc.5`（`9c2670d3bce5275e0d1610272958121af87787bb`）→ `dsh-v0.3.0-rc.2`（`3c8592f5417a5cb74e52832ac656260f3a3b58ee`）。

**读法**
- 先读 [§零](#零值不值得升架构收益改造成本与存储单向性) 评估要不要升；
- 再读 [§一](#一按插件类型快速分诊先看你会撞到哪几章) 定位自己会撞到哪几章；
- 你只做本机插件（非开源仓库）时，直接跳到 [07 · 本机已装插件兼容性核查](./07-local-plugin-compatibility.md)；
- 执行顺序与回滚见 [08 · 升级执行计划](./08-upgrade-plan.md)。

---

## 零、值不值得升：架构收益、改造成本与存储单向性

| 评估维度 | 结论与实证依据 |
|---|---|
| **架构收益（优点）** | ① **Session 生命周期拆包**：`@deepseek-ai/dsh-session` 变纯库，`ctx.sessions` 由 `dsh-session-store` 提供、会话数据由 `dsh-session-data` 提供（读/建/fork 走 `ctx.sessionData`），插件组合更清楚；② **工具执行器 → 根工具注册表**：`tool-executor-native/ptc` → `tool-registry-native/ptc`，步骤级 `{ when }` 条件被 provider 按 Agent 加工具取代，`ctx.tools` 统一路由；③ **执行宿主（exec-host）统一**：`workspace-root` / `remote-ssh` 命名整体改为 `exec-host`，`ctx.execHosts` 成为标准 seam；④ **新的能力面**：`ctx.connectors`（钉钉/飞书/企微/Notion/Linear/Tencent Docs/会议）、`ctx.im`、`ctx.deepseekAuth`、`ctx.deviceHub`、`ctx.remoteConfig`；⑤ **Node 与安全修复**：Node 门槛提到含 2026-11 undici 安全修复的版本。 |
| **终端用户 UI / UX 收益** | 新增可开箱即得：连接器与 IM 机器人接入、语音（TTS/STT/朗读）、侧边对话（sidechat）、执行宿主 SSH、共享纹理/帧转发（CUA 画面）、桌面设备列表；设置页大改（`settings.plugins.tab` 删除后插件设置统一在 Plugins 页面）、React 19 带来的交互性能；CUA 从可选 bundle 转为内置 profile 设置。详见 [06](./06-user-experience-ui-and-ux.md)。 |
| **改造成本（缺点）** | 跨度涉及**包名删除/改名 10 个**、Cordis `4.0.0-rc.12` 的 `ctx[Context.root]` 替换 `ctx.root`、客户端 `ui-slots/ui-primitives/ui-dockkit` 变动态插件包（组合要显式加行）、`settings.plugins.tab` 槽删除、16 篇 persistence change、Node 门槛抬高、React 19 移除旧 API。另外 007 篇 `v0.2.2-rc.*` 补录指南也要看（部分变更在 0.2.2 线内，但只有 0.3.0 才收进 tag）。 |
| **版本线现状** | `0.3.0` 线止步于 `dsh-v0.3.0-rc.2`（尚无 final `0.3.0` tag）。按「最后一个 RC」口径对齐 `rc.2`；上游还有 `0.2.3-alpha.*` 与 `0.3.0-alpha.1`。 |
| **存储单向兼容性（关键）** | `SESSION_FORMAT_VERSION` 仍为 `4`、SQLite `SCHEMA_VERSION` 仍为 `3`，**新版本可读旧 Session**。但本轮新增 **16 份 persistence-change 记录**（`cua-activity-context`、`side-session-origin`、`session-origin-rewind`、`workspace-root-change-host`、`session-auto-resume-source` 等）：新写入的事件**会被旧进程拒绝**。共享同一 Session 存储目录的进程必须同步升级。另 `sqlite-event-rows` 指南明确：opt-in SQLite 存储升级后**旧版本打不开该数据库**。 |

---

## 一、按插件类型快速分诊（先看你会撞到哪几章）

| 你的插件属于哪一类 / 用到了什么 | 必读章节 | 最高频的“老接口踩坑点” |
|---|---|---|
| **所有插件 / 通用基座**（`cordis`、`session`、`agent`、构建、安装） | [01 · 运行基座、Session 与组合](./01-runtime-session-and-composition.md) | **Node `^24.22.3 \|\| >=26.13.1`**；`ctx.sessions` 归 `dsh-session-store`；`tool-executor-*` 改名；`engines.dsh` 上限 `<0.3.0` 的插件会被启动预检直接禁用 |
| **工具 / Prompt / PTC / LLM / 执行宿主** | [02 · 工具、PTC、LLM 与执行宿主](./02-tools-ptc-llm-and-exec-host.md) | `tool-registry-*` 语义反转；`apply_patch` 默认 ON；`office_*` → `document_*`；`working_directory` 工具删除；PTC bootstrap 协议 3→5→6 |
| **Web Client / UI / 槽 / 主题 / 设置页** | [03 · Client UI、槽与设置页](./03-client-ui-slots-and-settings.md) | **React 19**；`ui-slots`/`ui-primitives`/`ui-dockkit` 变动态包、组合要列行；`useTheme` 成为 required 标准 prop；`settings.plugins.tab` 与两个 `ui-settings-plugin*` 包删除；General Settings 行迁 group 槽 |
| **特定领域包**（连接器、IM、账号、CUA、Forge、Schedule、LiveShare、Desktop） | [04 · 领域包变更](./04-domain-packages.md) | `cua-bundle` 退役；CUA 迁 `packages/computer-use/`；`deepseek-auth` 成为 DeepSeek 路由必装；`deepseek-chat-import` 变内置行；`exec-host-*` 改名与 SSH bootstrap 设置迁移；Forge 类型新增穷尽项 |
| **SDK / Headless / ACP / 编排脚本** | [05 · SDK、Headless、ACP 与编排](./05-sdk-headless-acp.md) | SDK profile 新增 `cordis_inspect` 工具；`cordis_inspect` 三合一；`headless` 需要 agent preset registry 才能按 ID 恢复；session 构建走 `ctx.sessionData` |
| **终端用户 / 产品体验评估** | [06 · 用户视角：UI 与 UX 升级全景](./06-user-experience-ui-and-ux.md) | 开箱即得的新能力（连接器、IM、语音、sidechat、exec-host）与设置页改版 |
| **本机已装第三方插件** | [07 · 本机已装插件兼容性核查](./07-local-plugin-compatibility.md) | `dsh-better-sidebar`/`dshmarket`/`dsh-client-auto-continue`/`dsh-agy-link`/`dsh-bundle-cursor-acp` 哪些会被拦、哪些会静默降级、哪些有新版 |
| **要动手升级** | [08 · 升级执行计划](./08-upgrade-plan.md) | 备份 → 升级插件 → 启动预检 → 验证 → 回滚 |

---

## 二、一分钟全仓自检扫描命令

在**你自己的外部插件仓库根目录**下执行，命中对应章节；命中为 0 的板块大概率无需改动：

```sh
# 1. 已删除 / 已改名 / 已退役的包（01, 02, 04）
rg -n "dsh-tool-executor-(native|ptc)|dsh-tool-office|dsh-tool-working-directory|dsh-experimental-ptc-runtime-python|dsh-experimental-cua-macos|dsh-cua-bundle|dsh-personalized-recommendations|dsh-client-ui-settings-plugins|dsh-client-ui-settings-plugin-inventory"

# 2. Session 拆包与 Cordis 变更（01）
rg -n "@deepseek-ai/dsh-session[^\"']*(surface|fork)|dsh-session-store|dsh-session-data|ctx\.root\b|Context\.root|appendPluginRecord|foldSurface|SessionStore|Session\.fromData"

# 3. 工具 / PTC / 执行宿主（02）
rg -n "tool-executor|ToolExecutionPipeline|executeToolBatch|applyPatch|system-prompt/assemble|bootstrapPath|protocol version|workspace-root|exec-host|remote-ssh"

# 4. Client UI / React 19 / 槽（03）
rg -n "ReactDOM\.render|findDOMNode|unmountComponentAtNode|react-dom/test-utils|defaultProps|messages\.plugins|settings\.plugins\.tab|client-ui-settings-plugins|useAnchoredPosition|getAnchorRect|className" src/client 2>/dev/null

# 5. 领域包（04）
rg -n "cua-bundle|cua\.macos|cua_macos|deepseek-chat-import|deepseek-account|deepseek-auth|office_|document_|llm-cursor-acp|allow-version|engines\.dsh"

# 6. 插件声明的兼容范围（01）
rg -n "\"@deepseek-ai/dsh|engines|\"dsh\"\s*:" package.json
```

---

## 三、按变更严重度分级（建议改造顺序）

1. **P0 · 启动即崩 / 安装失败（必改）**
   - **`engines.dsh` 上限仍是 `<0.3.0` 的插件会被启动预检禁用**，不是崩：`app-boot` 的 `compatibility-preflight` 会给出 `disabling profile plugin row <id>: <range>`，该行不加载。要么升级插件版本、要么 `dsh plugin allow-version <name>@<version> --dsh-version <runtime> --accept-risk`。
   - 组合里写 `@deepseek-ai/dsh-session` 的行（旧插件包、旧 `cordis.yml`、旧 patch）→ `invalid plugin, expect function or object with an "apply" method, received object`。
   - 导入 `@deepseek-ai/dsh-session/surface`、`/fork`、`/locale/*.json` 会报 `ERR_PACKAGE_PATH_NOT_EXPORTED`；从 `dsh-session` 导入 `Session`/`SessionStore` 作值会报 `does not provide an export named`。
   - 导入 `@deepseek-ai/dsh-tool-executor-*`、`dsh-tool-office`、`dsh-tool-working-directory`、`dsh-experimental-*` 的旧包路径 → 解析失败。
   - Client 插件若打包了 React 18 副本，在 React 19 下元素不渲染；`ReactDOM.render`/`findDOMNode` 等运行时直接抛错。
   - 自定义 Web 组合没有列 `ui-slots`/`ui-primitives`/`ui-dockkit` 行 → 这些包在浏览器里不存在。
2. **P1 · 不报错但静默失效 / 逻辑错误（最危险）**
   - `ctx.sessions` 的 `Session` 值导入换成 interface 后仍能编译但不能再 `instanceof` / `ctx.plugin(SessionStore)`。
   - `settings.plugins.tab` 槽被删：`slots.register` 到它不再显示任何内容。
   - `ui-slots`/`ui-primitives`/`ui-dockkit` 从包根导入的值：Node 侧现在是空 Host 入口；浏览器兼容承诺仍在，但**建议切 `<pkg>/client`**。
   - `system-prompt` 集成变化（`v0.2.2-rc.5` 的 `system-prompt-integrations` 指南至今有效）：section 更新要累计、notice 要识别来源。
   - `dsh-agy-link` 的 `appendPluginRecord` 从 `dsh-session` 改为 `dsh-session-store`，找不到时静默降级（见 07）。
   - 工具 `apply_patch` 默认值变了（`tool-fs.applyPatch` 默认 = 编辑值）；旧 profile 的 `applyPatch: false` 可能被覆盖。
   - `pi-ai` 模型目录删除 310 个 model ID；provider 默认值与 413 分类变化。
3. **P2 · 仅影响部分测试夹具 / 可选 UI / 特定领域包（按需处理）**
   - 快照/回放夹具文本格式变化（时间上下文加 `system-reminder` 包裹、`list_agents` 返回对象而非数组、`office` 技能改名）。
   - `workspace-changes.timeoutMs` 默认 3000（原 30000）。
   - Node 运行时环境（`^24.22.3 || >=26.13.1`）。

---

## 上游权威索引（给下游 Agent 的总入口）

本指南结论全部对照仓库内一手源码与升级文档整理：

- 架构与规范总入口：`docs/architecture.zh.md`、`docs/defensive-patterns/README.md`
- 升级指南目录：`docs/upgrade-guide/`（本轮跨度新增 135 篇，总数 280）
- 服务与 seam 总表：`docs/capability-seams.md`（110 → 139）
- 持久化变更确认：`docs/persistence-changes/`（+16）
- 官方组合清单与默认层叠：`packages/util/official-bundles/src/bundles.ts`、`packages/bundle/base/cordis.patch.yml`、`packages/bundle/web-app/cordis.patch.yml`
- 兼容性判定实现：`packages/boot/app-boot/src/plugin-compatibility.ts`、`compatibility-preflight.ts`
- 兼容性豁免：`dsh plugin --profile <p> version-exemptions` / `allow-version`

> 说明：本目录的「基线」只在 `00-index.md` 登记一次（见本页顶部），章节页不写当前基线 release tag，也不写 URL 里的 tag/SHA；指向 DSH 仓库内容的链接一律用 `blob/master/`。
>
> 本轮新增的 135 篇升级指南在**目标 tag 才存在**，当前工作树（同基线）没有，所以正文用**行内代码路径**（如 `docs/upgrade-guide/v0.2.3-alpha.3/session-store-package/guide.md`）引用；产品树切到目标 tag 后可直接检索该路径，也可再统一改成相对链接。
