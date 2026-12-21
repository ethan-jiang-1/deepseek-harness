# 04 · Creator 模式：逐行 `diff` 揭秘、四层 DSH 知识栈与安全自扩展闭环

> **🔥 Creator vs Standard · 一眼差异高亮（`24 - 1 = 23` 顶层行；三件核心重装备早就在 Standard，实质仅改 5 处）**
> - **🟢 新增与放开（+3 处）**：① `persona.prefix` 末尾**仅追加 1 句 53 字节** `"You help the user customize DeepSeek Harness itself."`；② `tool-plugin-market` 从写死 `disabled: true` 改为条件启用 **`disabled: !!js "!ctx.get('profileContext')"`**（且软等可选市场包）；③ `id: cordis`（`order: 5`）绑定前端 3 处直达按钮 + `creation-recommendations` 后台派发 `agentPreset: 'cordis'` 自动造包工厂。
> - **🟡 技能反做减法（~1 处）**：`tool-skill` 新增 **`excludedSkills: [official-plugins, personalized-pages]`**，屏蔽日常消费推荐卡片，避免写插件时分心。
> - **🔴 省略不挂（-1 处）**：省略 `tool-document`（不挂 Office 文档渲染/转换/重算工具）。
> - **⚪ 两者共享的重装备（并非 Creator 独有！）**：只读探查 `cordis_inspect`、随包技能 `dsh-doc`（17 篇参考 + 2 模板）与 `dsh-upgrade-plugin`、条件 `plugin_manager`、全部常规编码工具、3 个 `isolate` 组与 `workflow` 全部与 Standard 共享。

Creator 模式在配置文件里的预设 ID 是 `cordis`（`order: 5`），界面展示名为「创造模式 / Creator mode」（由 [`display.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/display.ts#L17-L51) 路由到前端 8 语种字典，内置 YAML 本身不写 `name`）。

前四个模式无论怎么加减工具或重塑调用形态，工作对象始终是**用户的提问或业务仓库**；而 Creator 模式把 **DSH 宿主自身** 变成通过对话即可安全扩展的对象——但它靠的绝不是往系统提示词里塞几万字内部手册，而是**极轻的 5 处 YAML 差分 + 四层按需渐进披露的知识基础设施**。

![静态配置差分与知识栈：Creator 相对 Standard 仅 5 处 YAML 差分 + 背后四层 DSH 知识栈](./figures/creator-diff-and-knowledge-stack.svg)

---

## 一、打破最大误解：逐行 `diff` Standard 与 Creator，真正不同的只有 5 处

在仓库根目录执行 `diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/cordis.patch.yml`，会看到一个非常反直觉的结果：

**让 Agent 熟悉 DSH 并能装插件的三件核心重装备，Standard 模式（以及除 `cordis_inspect` 外的 PTC 模式）本来就已经自带了：**
- `tool-cordis`（只读运行时探查 `cordis_inspect`）——Standard 已有；
- `skill-filesystem` 挂 `customSkillDirs` 指向 `@deepseek-ai/dsh-agent-preset/skills`（内置技能 `dsh-doc` + `dsh-upgrade-plugin`）——Standard 与 PTC 都有；
- `tool-plugin-manager`（`disabled: !!js "!ctx.get('profileContext')"`）——Standard 与 PTC 都有。

Creator 相对 Standard **真正不同的全量差分只有下面 5 处**：

| # | 差分位置 | Standard (`standard.patch.yml`) | Creator (`cordis.patch.yml`) | 为什么要这样改 |
|---|---|---|---|---|
| **1** | 顶层标识与排位 | `id: standard`, `order: 1` | `id: cordis`, `order: 5` | 作为独立模式展示，并接通设置页、插件页、More 菜单与推荐卡片后台造包 4 处直达入口 |
| **2** | `persona.prefix` | `You are a coding agent powered by the {{model}} model.` | 在末尾**仅追加 1 句（53 字节）**：`You help the user customize DeepSeek Harness itself.` | 明确工作意图但不把开发规则写死进 system prompt；[`creator-persona.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/creator-persona.e2e.ts#L39-L47) 专门锁死这句精确字节与 Token 增量 |
| **3** | `tool-skill` 配置 | 无 `excludedSkills`（消费级推荐技能可用） | **`excludedSkills: [official-plugins, personalized-pages]`** | **主动做减法**：屏蔽“推荐开启官方插件”和“建议建个性化页面”两张面向日常用户的行动卡片技能，避免 Agent 在亲手写插件时反而分心弹推荐卡 |
| **4** | `tool-document` | 挂载（加载 Office 技能后披露 `document_*`） | **省略** | 去掉与宿主开发无关的 Office 转换/渲染工具声明 |
| **5** | `tool-plugin-market` | 写死 `disabled: true` | **`disabled: !!js "!ctx.get('profileContext')"`** | 在有真实 profile 上下文且安装了可选市场扩展包时自动激活只读市场检索工具 `plugin_market` |

```yaml
# cordis.patch.yml 里最核心的两段增量/减噪声明
- id: tool-skill
  name: '@deepseek-ai/dsh-tool-skill'
  config:
    excludedSkills: [official-plugins, personalized-pages]

- id: tool-plugin-manager
  name: '@deepseek-ai/dsh-plugin-manager/tools'
  disabled: !!js "!ctx.get('profileContext')"
- id: tool-plugin-market
  name: '@deepseek-ai/dsh-plugin-market/tools'
  disabled: !!js "!ctx.get('profileContext')"
```

注意 `tool-plugin-market` 还有第二道“软依赖”保护（[`plugin-market/src/tools.ts#L92-L94`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-market/src/tools.ts#L92-L94)）：它的 `apply()` 内部调用 `ctx.inject(['pluginMarket'], scope => registerTool(scope))`。这意味着即使在正式 `profileContext` 里启用了这一行，只要用户没装可选的 `plugin-market-bundle`，它也会安静等待，**绝不会因为缺少 `pluginMarket` 服务而拖垮整个 Creator 预设挂载**。

---

## 二、它为什么对 DSH 如数家珍？四层渐进披露知识底座

既然 YAML 里只多了一句 53 字节的人设，Agent 是怎么在需要写插件、加侧栏槽位、配 Schemastery 或排查版本拒载时，做到对 DSH 内部 API 精确无误的？靠的是平时几乎不占上下文、用时精准查准的**四层知识栈**：

### L1 · Host 层的隐形助攻：`harness-dev-context`

装在 [`web-app/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cordis.patch.yml#L233-L234) 的 Host 平面（不是预设 YAML 里），源码在 [`packages/context/harness-dev-context/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/harness-dev-context/src/index.ts#L140-L190)。所有非 `complete: true` 的模式（Standard / PTC / Creator）都会自动拿到它注册的两段指引与两行动态上下文：
- **`harness:source`**：告诉模型当前 DSH 实现仓库的 checkout 路径，并严正区分它与用户工作目录 `cwd`（不可混用，仅在查看或扩展 DSH 自身时访问）；
- **`app:web-surface`**：告诉模型当前 Web GUI 的访问 URL，以及客户端插件 HMR 生效前提（必须同 checkout 正在运行 `pnpm run dev:web` 才无刷新重载，禁止私自另起替代服务器）。

一个精妙的缓存工程细节：它**刻意把易变的路径和 URL 拆进动态 runtime context，而让 system prompt 段落文本保持绝对恒定**，确保换一个 checkout 路径或端口启动时，不击穿模型侧的 system prompt KV-Cache。

### L2 · 随包按需加载的两份内置技能：`dsh-doc` + `dsh-upgrade-plugin`

在 `skill-filesystem` 上通过 `customSkillDirs` 用 `!!js` 动态解析 `@deepseek-ai/dsh-agent-preset/package.json` 所在目录的 `skills/` 子目录（追加而非覆盖，项目与个人技能照常生效；若同名则优先级为项目 > 随包自定义 > 个人目录）。里面随包携带两份专门技能：

- **`dsh-doc`**（[`SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md)，约 4.9KB，刻意压在 8,192 字符工具结果裁剪线以下）：
  - 定死查证顺序：**① 先跑 `cordis_inspect` 看活体运行时 → ② 再按 `references/locate-docs.md` 读当前已安装版本的文档与源码 → ③ 查不到就如实声明，绝不靠记忆瞎猜**；
  - 明令“加载此技能不等于授权改文件或改 profile”，纯问答场景必须保持只读；
  - 随包自带 **17 篇 `references/*.md` 专题参考**（覆盖 `locate-docs`、`plugin-development`、`host-plugin`、`ui-plugin`、`mcp-bundle`、`configuration`、`compositions`、`composition-reference`、`packages`、`dsh-version`、`upgrading`、`practices`、`user-actions`、`tool-design`、`plugin-details`、`artwork`、`verification`）以及 **2 套完整可拷贝脚手架模板**（`templates/decoration/` 14 文件 UI 插件模板 + `templates/mcp/` 12 文件纯配置 MCP 包模板）。
  - **专门规避 Electron Desktop 的 `app.asar` 陷阱**：[`references/locate-docs.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/locate-docs.md#L23-L60) 明确提醒模型，在打包后的桌面端里，内置技能与包源码都在 `app.asar` 中，常规 `ls`/`cat`/`cp`/`glob`/`grep` 和系统 `PATH` 里的 `node` 全部打不开，必须用 Host 的 `read` 工具读文件，或用 `ELECTRON_RUN_AS_NODE=1 "$DSH_NODE_EXECUTABLE"` 做受限枚举与搜索。
- **`dsh-upgrade-plugin`**（[`SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-upgrade-plugin/SKILL.md)）：
  - 专门处理 DSH 升级后插件因 `engines.dsh` 或 peer 依赖被拒载的四步排障流（识别拒载 → 读升级指南归类为“过时声明”或“接口变更” → 按 `link:`/`file:`/registry 来源施治 → 重启验证，并明示版本豁免只是风险接受而非真正修复）。

为什么不把这些塞进系统提示词？[渐进披露成本记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md) 与 [`web-app` README 模型体验账](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/README.md#model-experience) 算得很清楚：塞进系统提示词等于每轮重复计费；做成按需技能后，冷启动只占一条极短目录摘要，且加载时只作为工具输出追加，完全不改变工具 Schema、不破坏 KV-Cache。

### L3 · 1.64 MB 编译期预生成目录 + 活体探查：`cordis_inspect`（10 大 Provider）

挂载 `@deepseek-ai/dsh-tool-cordis` 后，模型获得单一的只读探查工具 **`cordis_inspect`**（[`tool-cordis/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/src/index.ts)）。省略 `query` 时返回全部可查询目录，传入 `{ platform, provider, method, input }` 时按需拉取精确契约——背后由 Host 与浏览器 Client 两端共 **10 个 Provider** 支撑，且静态 API/Slot 契约全部由编译期 AST 脚本自动生成并受 CI freshness 门禁保护，与源码零漂移：

| 平台 | Provider | Method | 数据来源与实测规模 | 模型能查到什么 |
|---|---|---|---|---|
| **Host**（[`inspect-providers.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-host-runner/src/inspect-providers.ts#L44-L100)） | `Service` | `listService` | **1.08 MB** `api-catalog.ts`（`pnpm run gen-cordis-api`） | **139 个 Host Service** 的精简目录，或单个服务的完整公共方法签名与引用类型 |
| Host | `Event` | `listEvents` | 同上（过滤 6 个 `cordis/` 内部事件） | **107 个 Host Event** 的触发模式与监听契约 |
| Host | `Config` | `listConfigs` | 活体 Host Loader 树 | 分页列出所有已挂载插件行的 `id`/`packageDir`，或查询单行投影出的精确 JSON Schema |
| Host | `Runtime` | `getVersion` | `getDshRuntimeVersion()` | 当前运行的精确 DSH 版本（用于写 `engines.dsh`） |
| Host | `Tool` | `listTools` | `ctx.tools.getAll(agent)` | 当前 Agent 此刻可直接调用的全部工具 Schema |
| **Client**（[`providers.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-client-runner/src/client/providers.ts#L77-L132)，需已连接页面） | `Slots` | `listSubTree` | **475 KB** `slot-catalog.ts`（`pnpm run gen-client-catalog`）+ 活体 `ctx.slots` | **152 个 UI Slot 契约** + 活体槽位树、现有占位者、必传项与替换风险 |
| Client | `Service` | `listService` | **82 KB** `api-catalog.ts` | **8 个 Client Service** 签名与类型 |
| Client | `Event` | `listEvents` | 同上 | **4 个 Client Event** 监听契约 |
| Client | `Builtin` | `listBuiltins` | `CLIENT_BUILTIN_INSPECTION` | 动态客户端闭包提供的 5 个符号（`ctx`、`React`、`host`、`styles`、`console`） |
| Client | `Theme` | `listTokens` | 活体 `ctx.theme` | 当前主题全部设计 Token 及明暗覆写规范 |

`cordis_inspect` **严格只读**，不能调用业务 Service、不能改写配置，也不执行模型提交的任意脚本——这正是 Standard 与 Creator 都能安全常驻它的根本原因。

---

## 三、创作成果怎么安全落盘？谁来把守权限关与后台工厂？

![运行时闭环：Creator 模式让 Agent 探查、编写、审批安装并验证 DSH 扩展的四步闭环](./figures/creator-loop.svg)

### 1. 四步闭环：从 Settings 只读查看，到 Creator 写入与验证

[`ui-agent-preset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/README.md) 明确了操作边界：Web/Desktop 设置页只提供预设 YAML 只读查看器，绝不原地修改内置文件；需要扩展时，由设置页、插件页或区域 More 菜单一键拉起 Creator（`cordis`）会话，经 `plugin_manager` 把新插件包或新预设声明写入当前 profile 的用户补丁层（带乐观锁 `revision` 与文件锁）。

给 Creator 提需求时，最实用的实践是**明确要求它“完成安装并实际验证效果，而不仅仅生成源代码”**。安装后查看 `plugin_manager` 返回的权威 `application` 字段：
- `applied`：在支持 HMR 的 profile 下已即时热生效，无需重启；
- `restart-required`：触及宿主已加载核心模块或非 HMR profile，`nextStep` 会列出精确原因（`no-hmr` / `host-module` / `package-moved` 等）提示重启；
- `overridden` / `failed` / `cancelled`：同样附带可执行的 `nextStep` 指引。

### 2. 真正的安全闸门：`danger-full-access` 单次强制审批

装进 profile 的插件代码直接运行在宿主 Node 进程中（不受工作区沙箱限制），且持久化影响该 profile 之后的全部会话。因此 [`plugin-manager/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts#L105-L112) 在 **8 种操作（包含只读列出和增删启停）执行前，统统强制经过一次目标级别为 `danger-full-access` 的提权审批**，弹窗原文明确提示风险：

> `Profile changes persist across sessions; installed Host code runs outside the workspace sandbox.`

单次点击同意只放行当前这一次调用，**绝不会顺带放宽整个会话的权限档位**；安装带 `install` 生命周期脚本的依赖包时，还会额外走 `build-blocked → pendingBuilds → approvedBuilds` 的显式确认流；授予不兼容版本豁免时，也必须用户针对精确的 `package-name@version + runtimeVersion` 显式确认 `acceptRisk: true`。

### 3. 隐藏彩蛋：Creator 还是“个性化页面推荐卡片”的后台自动工厂

即使你平时只用 Standard 模式，只要开启了推荐卡片并在回答末尾点击了某个“创建个性化页面”提案，[`creation-recommendations/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/creation-recommendations/src/index.ts#L273-L325) 就会在后台偷偷做这样一条流水线：
1. 调用 `ctx.subagents.startActivation({ provider: 'spawn', agentPreset: 'cordis', cwd: sourceDirectory, outputSchema: { ready: boolean } })` 拉起一个**专门的 Creator 子智能体**；
2. 指示该子智能体加载 `dsh-doc` 技能 + 附带的槽位参考文档（`sidebar-right.md` / `session-tab.md` / `sidebar-entry.md`），**只生成并构建包，禁止自己动手改 profile**，完工后必须调 `structured_output({ ready: true })` 交卷；
3. 宿主收到 `ready: true` 后，由 `validateGeneratedBundle()` 独立校验包名、纯 `{ insert: [...] }` 补丁规范（禁 group/alias/custom tag/include）、命名空间前缀与相对符号链接安全，确认无误才拷贝并安装进当前 profile。

---

[← 上一篇：03 · Minimal 模式](./03-minimal-mode.md) · [返回总览 `answer.md`](./answer.md) · [下一篇：05 · 硬核底层源码解剖 →](./05-hardcore-runtime-internals.md)
