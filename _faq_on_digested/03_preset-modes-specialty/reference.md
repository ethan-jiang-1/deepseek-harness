# Reference 03 · 权威源码入口与本地核验命令

本页集中汇总五个内置模式（Standard / Chat / PTC / Minimal / Creator）涉及的声明补丁、核心机制包、架构决策记录（Agent Notes）以及端到端与快照测试入口。核验状态见 [核验基线登记](../00-baseline.md)。

---

## 一、五份内置预设补丁与宿主组装

- **五份会话预设声明（唯一事实源，按 `order 1..5` 排序）**
  - Standard（`order: 1`）：[`packages/bundle/web-app/presets/standard.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/standard.patch.yml)
  - Chat（`order: 2`）：[`packages/bundle/web-app/presets/chat.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/chat.patch.yml)
  - PTC（`order: 3`）：[`packages/bundle/web-app/presets/ptc.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/ptc.patch.yml)
  - Minimal（`order: 4`）：[`packages/bundle/web-app/presets/minimal.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/minimal.patch.yml)
  - Creator（`id: cordis`，`order: 5`）：[`packages/bundle/web-app/presets/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/cordis.patch.yml)
- **Web 宿主层、默认桌面操控与进程启动组装**
  - Web 应用补丁（含 `agent-preset-registry` 默认值与 `workspace-dependencies` / `skill-office` 装配）：[`packages/bundle/web-app/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cordis.patch.yml)
  - 默认桌面操控补丁（macOS/Windows 下默认开启 `ui-cua`、`agentPreset: ptc`、`offerSkill: true`）：[`packages/bundle/web-app/cua.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cua.patch.yml) · [`packages/computer-use/cua/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/computer-use/cua/README.md)
  - 进程级 Profile 启动组装说明：[`packages/boot/app-boot/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/app-boot/README.md)

---

## 二、核心机制包与前端界面文案

- **预设注册、作用域隔离与内置文档技能**
  - 会话预设注册表与挂载：[`packages/preset/agent-preset-registry/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md)
  - `isolate` 局部作用域标签机制：[`packages/core/scope/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/README.md)
  - Standard / PTC / Creator 追加的两份内置技能目录：[`packages/preset/agent-preset/skills/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/preset/agent-preset/skills)（含 [`dsh-doc/SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md) 及 17 篇 `references/*.md`、[`dsh-upgrade-plugin/SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-upgrade-plugin/SKILL.md)）
  - 技能目录追加优先级（`customSkillDirs`）：[`packages/skill/skill-filesystem/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/skill/skill-filesystem/src/index.ts)
- **原生与 PTC 根工具注册表与运行时桥接**
  - 原生根工具注册表（含 Chat 使用的 `config.allow` 白名单）：[`packages/core/tool-registry-native/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-native/README.md)
  - 会话级 PTC 根工具注册表（`run_code`、`.d.ts` SDK、`inspect(...values)`、`maxParallelSubCalls`、`tool/ptc-dispatch`）：[`packages/core/tool-registry-ptc/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-ptc/README.md) · [`packages/core/tool-registry-ptc/src/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/core/tool-registry-ptc/src)
  - 兼容旧配置的呈现选择器（已弃用）：[`packages/core/agent-tool-presentation/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/agent-tool-presentation/README.md)
  - Node 沙箱执行后端（默认 `persistent-in-memory`）与 Workflow 编排引擎：[`packages/ptc-runtime/ptc-runtime-node/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/ptc-runtime/ptc-runtime-node/README.md)、[`packages/workflow/workflow-ptc/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md)
- **Chat / Minimal 身份覆盖、工作目录上下文与持久终端**
  - 作用域级 `persona`（`complete: true` 与 `includeRuntimeContext: false`）：[`packages/preset/persona/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/persona/src/index.ts)
  - 工作目录上下文与 `required: false` 省略机制：[`packages/context/working-directory-context/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/working-directory-context/README.md)
  - 系统提示词组装与 `suppressRuntimeContext()`：[`packages/core/system-prompt/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/system-prompt/README.md)
  - 持久 Bash / PowerShell 工具：[`packages/shell/tool-bash-persistent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/shell/tool-bash-persistent/src/index.ts)
- **只读探查、文档工具、持久化插件管理与客户端选择器**
  - 运行时只读检查工具（`cordis_inspect`）：[`packages/extensions/tool-cordis/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/README.md)
  - 技能触发的文档工具（`document_render` / `document_convert` / `document_recalculate`）：[`packages/document/tool-document/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/document/tool-document/README.md)
  - 持久化插件管理工具与审批理由（`plugin_manager` / `plugin_market`）：[`packages/boot/plugin-manager/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts)、[`packages/boot/plugin-market/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-market/src/tools.ts)
  - 前端模式选择器显隐门控（Developer tools / Coding Tools）与引导文案：[`packages/client/ui-agent-preset/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/README.md)、[`packages/client/ui-agent-preset/src/client/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/index.ts)、[`locales.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/locales.ts)、[`guide-locales.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/guide-locales.ts)

---

## 三、架构决策记录与行为测试入口

- **设计取舍记录（Agent Notes）**
  - 声明式会话预设与非安全边界定位：[`.agents/notes/archived/architecture/2026-09-18-declarative-agent-presets.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-18-declarative-agent-presets.md)
  - PTC 模式与子调用管道设计：[`.agents/notes/implemented/feature/2026-06-15-ptc.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/feature/2026-06-15-ptc.md)（早先由 `code-mode` 重命名为 `ptc` 见提交 [`3ca9c7d489`](https://github.com/deepseek-ai/deepseek-harness/commit/3ca9c7d489)）
  - 创作技能渐进披露成本核算（历史归档参考）：[`.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md)
- **锁死行为契约的测试与快照**
  - Standard 冷启动工具清单与刻意缺席契约：[`apps/web/tests/shipped-composition.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/shipped-composition.e2e.ts)、[`apps/cli/tests/web-agent-presets.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts)
  - Chat 预设白名单与提示词快照：[`apps/web/tests/chat-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/chat-preset.snapshot.ts)、[`snapshots/web/chat-preset/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/snapshots/web/chat-preset)
  - Minimal 一句话提示词、哨兵段落屏蔽、持久终端与 `/compact` 快照：[`apps/web/tests/minimal-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/minimal-preset.snapshot.ts)、[`snapshots/web/minimal-preset/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/snapshots/web/minimal-preset)
  - PTC 完整往返与沙箱提权审批验证：[`apps/web/tests/ptc-round.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-round.e2e.ts)、[`apps/web/tests/ptc-escalation.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-escalation.e2e.ts)

---

## 四、本地快速核验命令

```sh
# 1. 以 standard.patch.yml 为基准，直观对比其余四份预设的每一行差异
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/chat.patch.yml
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/ptc.patch.yml
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/cordis.patch.yml

# 2. 查看内置技能目录（dsh-doc 与 dsh-upgrade-plugin）及 dsh-doc 参考文档篇数
ls -1 packages/preset/agent-preset/skills
ls -1 packages/preset/agent-preset/skills/dsh-doc/references | wc -l

# 3. 无密钥回放验证 Chat 与 Minimal 预设的完整系统提示词与工具表快照
pnpm run test:snapshot -- -t "chat agent preset|minimal agent preset"
```
