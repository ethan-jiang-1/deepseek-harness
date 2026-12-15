# 04 · Creator 模式：开放 `plugin_market` 与 `dsh-doc` 指南（`cordis_inspect` 0.3.0 起也在 Standard），让 Agent 扩展 DSH 自身

Creator 模式在配置文件里的预设 ID 是 `cordis`，界面展示名为「创造模式 / Creator mode」。

前三个模式不管怎么换工具呈现或删减提示词，Agent 的工作对象始终是**你项目仓库里的代码和文件**；而 Creator 模式（不含 `tool-document`）在身份提示词中追加 `"You help the user customize DeepSeek Harness itself."`，并把只读宿主探查、`plugin_market`、条件 `plugin_manager` 与统一指南技能 `dsh-doc` 组成自扩展闭环，把 **DSH 宿主自身** 变成了对话即可修改的工作对象。

![Creator 模式让 Agent 探查、编写、审批安装并验证 DSH 扩展的四步闭环](./figures/creator-loop.svg)

---

## 一、比 Standard 多出来的独占装备与差异是什么？

打开 [`cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/cordis.patch.yml) 与 `standard.patch.yml` 逐行比对，核心差异恰好支撑“看清宿主 → 写对代码 → 装进配置”的自扩展闭环：

### 1. 看清活体宿主的眼睛：`tool-cordis`（只读运行时探查）

挂载 `@deepseek-ai/dsh-tool-cordis` 后，模型多了一个只读探查工具（0.3.0 起三合一，旧 `cordis_inspect_list` + `cordis_inspect_query` → **`cordis_inspect`**；见 [`tool-cordis` README](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/README.md)）：

- 省略 `query` 时列出当前可查询的 provider / method 目录；带 `query`（`platform`、`provider`、`method`、可选 `input`）时读取 Host 或 Client 侧该方法的精确签名与类型（Host 侧由 `cordis-host-runner` 注册 provider）。

0.3.0 起该工具也随 [Standard 模式](./01-standard-mode.md) 与 Desktop 提供。

### 2. 随宿主环境自动伸缩的安装手：`plugin_manager` 与 `plugin_market`

在 `cordis.patch.yml` 末尾，`plugin_manager` 与 `plugin_market` 均挂上动态判断表达式（`standard.patch.yml` 只对 `tool-plugin-manager` 启用同一条件并写死 `tool-plugin-market` 为 `disabled: true`；Creator 另省略了 `tool-document`）：

```yaml
- id: tool-plugin-manager
  name: '@deepseek-ai/dsh-plugin-manager/tools'
  disabled: !!js "!ctx.get('profileContext')"
- id: tool-plugin-market
  name: '@deepseek-ai/dsh-plugin-market/tools'
  disabled: !!js "!ctx.get('profileContext')"
```

这行表达式在检查**当前进程是否运行在正式的 `dsh` profile 上下文里**：

- 通过 `dsh web` / `dsh desktop` 等标准 profile 启动时，`profileContext` 存在，`plugin_manager` 自动启用（负责列出/启停插件、安装或移除 bundle、管理版本豁免；Creator 模式下若同时装了市场扩展包，只读检索工具 `plugin_market` 也会自动就位）；
- 在没有持久化 profile 上下文的测试或特殊嵌入环境里，这两行自动保持禁用，**绝不会因为找不到 `pluginManager` 服务而导致整个 Creator 预设挂载失败**。

### 3. 按需加载、不烧常驻上下文的说明书：统一内置技能 `dsh-doc`

Creator（与 Standard）在 `skill-filesystem` 上通过 `customSkillDirs` 把 `@deepseek-ai/dsh-agent-preset/skills` 目录**追加**到了技能搜索路径中（追加而非覆盖，项目与个人目录技能照常可用）。原有四个独立创作技能已合并为唯一的统一技能 **`dsh-doc`**，按“总览入口 → 17 篇按需参考页 → 脚手架模板”分层组织：

- **入口 [`dsh-doc/SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md)**：约 4.6KB（远低于工具结果裁剪线 8,192 字符），先要求按 `cordis_inspect` 确认现行配置，再指路到对应主题；
- **17 篇参考页（`references/*.md`）与 `templates/`**：涵盖插件全流程（`plugin-development.md`、`host-plugin.md`、`ui-plugin.md`、`mcp-bundle.md`）、预设与补丁语法（`compositions.md`、`composition-reference.md`、`configuration.md`、`user-actions.md`）、工具体验与视觉规范（`tool-design.md`、`artwork.md`、`plugin-details.md`）以及文档检索、升级与验证（`locate-docs.md`、`packages.md`、`practices.md`、`upgrading.md`、`verification.md`、`dsh-version.md`）。

为什么不把这些开发规范直接塞进系统提示词？[技能渐进披露记录](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md) 算过这笔账：塞进系统提示词等于每一轮对话都要重复计费；做成单技能渐进披露后，常驻上下文只挂一行简短目录，触发时只读约 4.6KB `SKILL.md` 并按需加读 `references/`，要求 Agent 按 **“先跑 `cordis_inspect` → 再读包 `README` → 最后查声明文件或源码”** 的顺序获取准确接口。

---

## 二、创作成果怎么生效？安全关谁来把守？

### 1. 没有“模式专属后门”，Settings 查看只读、改写走 Creator 安装通道

[`ui-agent-preset`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/README.md) 明确了职责边界：Web 设置页提供预设 YAML 只读查看器，点击「让 Agent 帮我创建预设模式」或「让 Agent 创建插件」时会拉起 Creator（`cordis`）会话，底层调用 `plugin_manager` 写入**当前激活 profile 的用户补丁层**（自带 `revision` 乐观锁比对与 profile 文件锁，防止并发写坏配置）。没有任何在 Web 设置表单里直接保存或原地覆写内置预设的独立编辑器。

给 Creator 提需求时，官方指南有一条非常实用的建议：**直接要求 Agent“完成安装并验证实际效果，而不是只生成源代码”**。安装完成后：

- 普通新增工具或前端插槽在支持热更新的 profile 下可即时生效；若改动触及宿主已加载的核心模块，`plugin_manager` 会在返回值的 `nextStep` 里明确提示需要重启 DSH；
- 新创建的自定义预设模式会立即出现在注册表里，新建下一个任务时就能从下拉框选到。

### 2. 真正的安全闸门在 `danger-full-access` 审批

前面提过，Preset 本身不是安全沙箱；而在 Creator 模式下，装进 profile 的插件代码直接跑在宿主 Node 进程里（不受工作区文件沙箱约束），且会影响该 profile 此后的所有会话。

因此 [`plugin-manager/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts) 在每一次执行管理动作前，都会强制走一次目标等级为 `danger-full-access` 的提权审批，并在弹窗里把风险原原本本摊在用户面前：

> `Profile changes persist across sessions; installed Host code runs outside the workspace sandbox.`

只要当前会话没有主动切到最高权限档位，Agent 每次装包、删包、启停插件都必须经过你点按钮确认；而且单次点同意只放行当前这一次工具调用，绝不会暗中放宽整个会话的权限模式。
