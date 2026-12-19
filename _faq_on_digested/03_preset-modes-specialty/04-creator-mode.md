# 04 · Creator 模式：以只读 `cordis_inspect`、条件 `plugin_manager`/`plugin_market` 与内置文档技能安全扩展 DSH 自身

Creator 模式在配置文件里的预设 ID 是 `cordis`（`order: 5`），界面展示名为「创造模式 / Creator mode」。

前四个模式不管怎么收窄或重塑工具呈现，Agent 的工作对象始终是**用户的提问或项目仓库里的代码与文件**；而 Creator 模式在身份提示词中明确追加 `"You help the user customize DeepSeek Harness itself."`，省略 `tool-document`，并把只读宿主探查 **`cordis_inspect`**、条件启用的 `plugin_manager` 与 `plugin_market`、以及两份内置指南技能 **`dsh-doc`** / **`dsh-upgrade-plugin`** 串成闭环，把 **DSH 宿主自身** 变成通过对话即可安全扩展的工作对象。

![Creator 模式让 Agent 探查、编写、审批安装并验证 DSH 扩展的四步闭环](./figures/creator-loop.svg)

---

## 一、与 Standard 逐行比对：差异和核心装备是什么？

打开 [`cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/cordis.patch.yml) 与 `standard.patch.yml` 逐行比对，核心差异恰好支撑“看清宿主 → 按规范写包 → 经审批装入 profile”的自扩展闭环：

### 1. 看清活体宿主的只读眼睛：`cordis_inspect`

挂载 `@deepseek-ai/dsh-tool-cordis` 后，模型获得单一的只读运行时探查工具 **`cordis_inspect`**（见 [`tool-cordis` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/README.md)）：

- **省略 `query` 参数**：返回当前 Host（由进程级 `cordis-host-runner` 注册：`Service`、`Event`、`Config`、`Runtime`、`Tool` 五大 provider）与已连接浏览器 Client 侧可查询的 provider 与 method 目录；
- **传入 `query` 对象（`platform`、`provider`、`method`、可选 `input`）**：精确查询服务方法签名、事件模式、当前 Agent 可见工具 Schema、活体 Loader 树及某一行投影出的 JSON Schema 配置，或当前运行的 DSH 版本。

`cordis_inspect` **严格只读**，不能调用服务方法、修改插件配置，也**不执行任意模型代码**；因此 Standard 与 Creator 两个模式都默认挂载了该工具。

### 2. 随宿主环境自动伸缩的安装手：`plugin_manager` 与 `plugin_market`

在 `cordis.patch.yml` 末尾，`tool-plugin-manager` 与 `tool-plugin-market` 都挂上了相同的动态条件表达式（`standard.patch.yml` 只对 `tool-plugin-manager` 使用该条件并把 `tool-plugin-market` 写死为 `disabled: true`；Creator 另省略了 `tool-document`）：

```yaml
- id: tool-plugin-manager
  name: '@deepseek-ai/dsh-plugin-manager/tools'
  disabled: !!js "!ctx.get('profileContext')"
- id: tool-plugin-market
  name: '@deepseek-ai/dsh-plugin-market/tools'
  disabled: !!js "!ctx.get('profileContext')"
```

这行表达式在检查**当前进程是否运行在正式的 `dsh` profile 上下文里**：

- 通过 `dsh web` / `dsh desktop` 等标准 profile 启动时，`profileContext` 存在，`plugin_manager` 自动启用（负责列出/启停插件、安装或移除 bundle、管理版本豁免）；若当前 profile 同时安装了可选的插件市场扩展包（`plugin-market-bundle` 挂载 `pluginMarket` 服务），Creator 模式下的只读市场检索工具 `plugin_market` 也会自动激活；
- 在没有持久化 profile 上下文的测试或特殊嵌入环境里，这两行自动保持禁用，**绝不会因为找不到 `pluginManager` / `pluginMarket` 服务而拖垮预设挂载**。

### 3. 按需加载的两份内置技能：`dsh-doc` + `dsh-upgrade-plugin`（并排除推荐技能）

Creator（以及 Standard、PTC）在 `skill-filesystem` 上通过 `customSkillDirs` 把 `@deepseek-ai/dsh-agent-preset/skills` **追加**到技能搜索路径中（追加而非覆盖，项目与个人目录技能照常可用）。该目录随包提供**两份内置技能**：

- **`dsh-doc`**（[`SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md)，约 4.9KB，低于 8,192 字符结果裁剪线）：统一开发与排查总览入口，配 **17 篇 `references/*.md` 参考文档**（`artwork.md`、`composition-reference.md`、`compositions.md`、`configuration.md`、`dsh-version.md`、`host-plugin.md`、`locate-docs.md`、`mcp-bundle.md`、`packages.md`、`plugin-details.md`、`plugin-development.md`、`practices.md`、`tool-design.md`、`ui-plugin.md`、`upgrading.md`、`user-actions.md`、`verification.md`）与 `templates/` 可拷贝脚手架；
- **`dsh-upgrade-plugin`**（[`SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-upgrade-plugin/SKILL.md)）：专门处理 DSH 升级后因版本要求（`engines.dsh` / peer 依赖）被拒绝加载的插件排查、修复与重验流程。

同时，Creator 在 `tool-skill` 行上额外声明了：

```yaml
- id: tool-skill
  name: '@deepseek-ai/dsh-tool-skill'
  config:
    excludedSkills: [official-plugins, personalized-pages]
```

这把面向日常用户的推荐卡片技能排除在 Creator 视角之外，让 Creator 专注插件与预设开发本身。为什么不把开发规范直接塞进系统提示词？[技能渐进披露记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md) 算过账：塞进系统提示词等于每轮对话重复计费；做成按需技能后，首轮常驻上下文只带极短的目录摘要，触发时才读取 `SKILL.md` 与对应参考页，并强制遵循 **“先跑 `cordis_inspect` → 再读已安装文档与源码 → 无法验证则如实声明”** 的查证顺序。

---

## 二、创作成果怎么生效？安全关谁来把守？

### 1. 没有“模式专属后门”，Settings 查看只读、改写统一经 Creator 通道

[`ui-agent-preset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/README.md) 明确了职责边界：Web/Desktop 设置页只提供预设 YAML 只读查看器（不原地修改内置预设），点击「让 Agent 帮我创建预设模式」或插件页的「让 Agent 创建插件」时会拉起 Creator（`cordis`）会话，底层经 `plugin_manager` 把新插件包或预设声明写入**当前激活 profile 的用户补丁层**（带 `revision` 乐观锁比对与 profile 文件锁，防止并发写坏配置）。

给 Creator 提需求时，官方指南有一条非常实用的建议：**直接要求 Agent“完成安装并验证实际效果，而不是只生成源代码”**。安装完成后：

- 普通新增工具或前端插槽在支持热更新的 profile 下可即时生效（`application: 'applied'`）；若改动触及宿主已加载核心模块或非 HMR profile，`plugin_manager` 会在返回值的 `nextStep` 里明确提示需要重启 DSH；
- 新创建的自定义预设模式会立即出现在注册表里，新建下一个任务时就能从下拉框选到。

### 2. 真正的安全闸门在 `danger-full-access` 审批

前面提过，Preset 本身不是安全沙箱；装进 profile 的插件代码直接跑在宿主 Node 进程里（不受工作区文件沙箱约束），且会影响该 profile 此后的所有会话。

因此 [`plugin-manager/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts) 在每一次执行管理动作前，都会强制走一次目标等级为 `danger-full-access` 的提权审批，并在弹窗里把风险原原本本摊在用户面前：

> `Profile changes persist across sessions; installed Host code runs outside the workspace sandbox.`

只要当前会话没有主动切到最高权限档位，Agent 每次查装包、删包、启停插件或授予版本豁免都必须经过用户点击确认；而且单次同意只放行当前这一次工具调用，绝不会暗中放宽整个会话的权限模式。
