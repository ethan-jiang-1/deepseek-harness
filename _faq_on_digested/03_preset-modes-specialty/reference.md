# Reference 03 · 权威源码入口与本地核验命令

本页集中汇总五个内置预设（Standard / Chat / PTC / Minimal / Creator）的声明补丁、双份同步生成器、核心运行时源码、架构决策记录（Agent Notes）、测试快照与本地一键核验命令。核验状态见 [核验基线登记](../00-baseline.md)。

---

## 一、五份内置预设补丁、双份同步与宿主组装

- **唯一手写事实源（按 `order 1..5` 排序，由 [`web-app/package.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/package.json#L52-L64) 挂入）**
  - Standard（`order: 1`，136 行）：[`packages/bundle/web-app/presets/standard.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/standard.patch.yml)
  - Chat（`order: 2`，41 行）：[`packages/bundle/web-app/presets/chat.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/chat.patch.yml)
  - PTC（`order: 3`，138 行）：[`packages/bundle/web-app/presets/ptc.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/ptc.patch.yml)
  - Minimal（`order: 4`，78 行）：[`packages/bundle/web-app/presets/minimal.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/minimal.patch.yml)
  - Creator（`id: cordis`，`order: 5`，139 行）：[`packages/bundle/web-app/presets/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/presets/cordis.patch.yml)
- **自动生成同步副本（无界面 SDK 多模式消费）**
  - 副本目录：[`packages/bundle/sdk-preset/presets/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/bundle/sdk-preset/presets)
  - 宿主移交补丁（禁用 28 行并恢复条件 `hmr`）：[`packages/bundle/sdk-preset/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/sdk-preset/cordis.patch.yml)
  - 同步生成与校验脚本（`pnpm run gen-sdk-preset-patches` / `verify-sdk-preset-patches`）：[`scripts/gen-sdk-preset-patches.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/scripts/gen-sdk-preset-patches.ts)
- **Web 宿主层移交、默认桌面操控与进程启动组装**
  - Web 应用补丁（含 `harness-dev-context`、22 行显式 `disabled: true` 移交与 `agent-preset-registry` 默认值）：[`packages/bundle/web-app/cordis.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cordis.patch.yml) · [`packages/bundle/web-app/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/README.md)
  - 默认桌面操控补丁（macOS/Windows 下默认开启 `ui-cua`、`agentPreset: ptc`、`offerSkill: true`）：[`packages/bundle/web-app/cua.patch.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/bundle/web-app/cua.patch.yml) · [`packages/computer-use/cua/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/computer-use/cua/README.md)
  - 进程级 Profile 启动组装说明：[`packages/boot/app-boot/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/app-boot/README.md)

---

## 二、核心运行时底座、显示名路由与硬核源码

- **声明插件、延迟求值与注册表核心**
  - 声明行插件（`[EntryGroup.key] = true` 与 5 字段 Schema）：[`packages/preset/agent-preset/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/src/index.ts)
  - Loader 跳过 `EntryGroup.key` 提前求值：[`vendor/loader/src/index.ts#L124-L131`](https://github.com/deepseek-ai/deepseek-harness/blob/master/vendor/loader/src/index.ts#L124-L131)
  - 注册表核心（`Generation` 多代共存、引用计数、`collect()`、`composeFrom()`、`select()` 串行锁）：[`packages/preset/agent-preset-registry/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/index.ts) · [`README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/README.md)
  - 内存子树挂载、`auditRows()` 与 `leakedServices()` 防泄露审计：[`packages/preset/agent-preset-registry/src/mount.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/mount.ts)
  - 内置无 `name` 路由 8 语种字典逻辑（`isBuiltInPreset` / `presetDisplayText`）：[`packages/preset/agent-preset-registry/src/display.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/display.ts)
  - 会话投影状态机（`agent-preset/selected`、`unrecorded → recorded → started`）：[`packages/preset/agent-preset-registry/src/session.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset-registry/src/session.ts)
  - 双向作用域链（`scopeParents`、`bindScopeParent`、`scopeTarget`）与分层存储：[`packages/core/scope/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/src/index.ts) · [`packages/core/scope/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/scope/README.md)
- **原生白名单、PTC 换根、人设剥离与持久终端**
  - 原生根工具注册表（Chat `config.allow` 硬白名单实现）：[`packages/core/tool-registry-native/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-native/src/index.ts) · [`README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-native/README.md)
  - 会话级 PTC 根工具注册表（`run_code`、`.d.ts` SDK、`inspect(...values)`）：[`packages/core/tool-registry-ptc/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/tool-registry-ptc/README.md) · [`packages/ptc-runtime/ptc-runtime-node/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/ptc-runtime/ptc-runtime-node/README.md) · [`packages/workflow/workflow-ptc/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/workflow/workflow-ptc/README.md)
  - 作用域级 `persona`（`complete: true` 与 `includeRuntimeContext: false`）：[`packages/preset/persona/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/persona/src/index.ts)
  - 工作目录上下文（`required: false`）、Chat 专用提醒与系统提示词组装：[`packages/context/working-directory-context/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/working-directory-context/README.md) · [`packages/context/latest-reminder/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/latest-reminder/README.md) · [`packages/core/system-prompt/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/core/system-prompt/README.md)
  - 持久 Bash / PowerShell 工具：[`packages/shell/tool-bash-persistent/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/shell/tool-bash-persistent/src/index.ts)

---

## 三、Creator 知识栈、自扩展工具与前端入口

- **Host 隐形上下文与随包技能包**
  - Host 层开发上下文（checkout 路径、GUI URL 与 HMR 提醒）：[`packages/context/harness-dev-context/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/context/harness-dev-context/src/index.ts)
  - 随包技能目录（`dsh-doc` 含 17 篇 `references/` 与 2 套模板、`dsh-upgrade-plugin`）：[`packages/preset/agent-preset/skills/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/packages/preset/agent-preset/skills) · [`dsh-doc/SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/SKILL.md) · [`locate-docs.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/locate-docs.md) · [`compositions.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-doc/references/compositions.md) · [`dsh-upgrade-plugin/SKILL.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/preset/agent-preset/skills/dsh-upgrade-plugin/SKILL.md)
  - 技能目录追加优先级（`customSkillDirs`）：[`packages/skill/skill-filesystem/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/skill/skill-filesystem/src/index.ts)
- **只读探查 `cordis_inspect` 与编译期预生成目录（共 10 Provider / 1.64 MB 目录）**
  - 模型工具入口：[`packages/extensions/tool-cordis/src/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/src/index.ts) · [`README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/tool-cordis/README.md)
  - Host 5 Provider 与 1.08 MB `api-catalog.ts`：[`packages/extensions/cordis-host-runner/src/inspect-providers.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-host-runner/src/inspect-providers.ts) · [`api-catalog.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-host-runner/src/api-catalog.ts)
  - Client 5 Provider、82 KB `api-catalog.ts` 与 475 KB `slot-catalog.ts`：[`packages/extensions/cordis-client-runner/src/client/providers.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-client-runner/src/client/providers.ts) · [`api-catalog.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-client-runner/src/client/api-catalog.ts) · [`slot-catalog.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/cordis-client-runner/src/client/slot-catalog.ts)
- **审批落盘、推荐技能屏蔽、后台造包与 UI 门控**
  - 持久化插件管理与市场检索工具：[`packages/boot/plugin-manager/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-manager/src/tools.ts) · [`packages/boot/plugin-market/src/tools.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/boot/plugin-market/src/tools.ts)
  - Creator 排除的两项消费推荐技能与后台派发 `agentPreset: 'cordis'` 造包流：[`packages/extensions/plugin-recommendations/skills/official-plugins.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/plugin-recommendations/skills/official-plugins.md) · [`packages/extensions/creation-recommendations/skills/personalized-pages.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/creation-recommendations/skills/personalized-pages.md) · [`packages/extensions/creation-recommendations/src/index.ts#L273-L325`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/extensions/creation-recommendations/src/index.ts#L273-L325)
  - 文档工具（Creator 省略项）：[`packages/document/tool-document/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/document/tool-document/README.md)
  - 前端预设选择器、Coding Tools 门控、8 语种字典与 More 菜单直达入口：[`packages/client/ui-agent-preset/src/client/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/index.ts) · [`settings-store.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/settings-store.ts) · [`locales.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/locales.ts) · [`guide-locales.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-agent-preset/src/client/guide-locales.ts) · [`packages/client/ui-entry-customization/src/client/index.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/client/ui-entry-customization/src/client/index.ts)

---

## 四、架构决策记录与行为测试入口

- **设计取舍记录（Agent Notes）**
  - Host Plane vs Preset Plane 归属判据：[`.agents/notes/implemented/architecture/2026-08-10-host-plane-ownership-after-presets.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/architecture/2026-08-10-host-plane-ownership-after-presets.md)
  - 声明式会话预设与非安全边界定位（历史归档参考）：[`.agents/notes/archived/architecture/2026-09-18-declarative-agent-presets.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-18-declarative-agent-presets.md)
  - PTC 模式与子调用管道设计：[`.agents/notes/implemented/feature/2026-06-15-ptc.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/feature/2026-06-15-ptc.md)（早先由 `code-mode` 重命名为 `ptc` 见提交 [`3ca9c7d489`](https://github.com/deepseek-ai/deepseek-harness/commit/3ca9c7d489)）
  - 创作技能渐进披露成本核算（历史归档参考）：[`.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/archived/architecture/2026-09-21-creator-skills-progressive-disclosure.md)
- **锁死行为契约的测试与快照**
  - Standard 冷启动工具清单与刻意缺席契约：[`apps/web/tests/shipped-composition.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/shipped-composition.e2e.ts) · [`apps/cli/tests/web-agent-presets.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/cli/tests/web-agent-presets.e2e.ts)
  - Creator 53 字节人设增量与推荐技能排除验证：[`apps/web/tests/creator-persona.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/creator-persona.e2e.ts)
  - Chat 预设白名单与提示词快照：[`apps/web/tests/chat-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/chat-preset.snapshot.ts) · [`snapshots/web/chat-preset/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/snapshots/web/chat-preset)
  - Minimal 一句话提示词、哨兵段落屏蔽、持久终端与 `/compact` 快照：[`apps/web/tests/minimal-preset.snapshot.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/minimal-preset.snapshot.ts) · [`snapshots/web/minimal-preset/`](https://github.com/deepseek-ai/deepseek-harness/tree/master/snapshots/web/minimal-preset)
  - PTC 完整往返与沙箱提权审批验证：[`apps/web/tests/ptc-round.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-round.e2e.ts) · [`apps/web/tests/ptc-escalation.e2e.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/web/tests/ptc-escalation.e2e.ts)

---

## 五、本地快速核验命令

```sh
# 1. 以 standard.patch.yml 为锚点，逐行核对其余四个内置预设的全部差分
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/chat.patch.yml
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/ptc.patch.yml
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/minimal.patch.yml
diff -u packages/bundle/web-app/presets/standard.patch.yml packages/bundle/web-app/presets/cordis.patch.yml

# 2. 校验 web-app/presets 与 sdk-preset/presets 双份声明零漂移
pnpm run verify-sdk-preset-patches

# 3. 盘点随包内置技能（dsh-doc 17 篇参考 + 2 套模板）与预生成 API/Slot 目录体量
ls -1 packages/preset/agent-preset/skills/dsh-doc/references | wc -l
ls -1 packages/preset/agent-preset/skills/dsh-doc/templates
wc -cl packages/extensions/cordis-host-runner/src/api-catalog.ts \
       packages/extensions/cordis-client-runner/src/client/api-catalog.ts \
       packages/extensions/cordis-client-runner/src/client/slot-catalog.ts

# 4. 无密钥回放验证 Chat 与 Minimal 预设的完整系统提示词与工具表快照
pnpm run test:snapshot -- -t "chat agent preset|minimal agent preset"
```
