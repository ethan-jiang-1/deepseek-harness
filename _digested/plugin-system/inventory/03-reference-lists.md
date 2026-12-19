# 五张横切清单

> [!IMPORTANT]
> 本专题作为「反查索引」，将分散在各包的 `ctx` 服务、模型工具与命令收拢至此，避免重复造轮子。

## 清单索引

| 需求侧面 | 索引节 |
|---|---|
| 核心 `ctx` 服务 | 3.1 节（140 条，权威清单见 `docs/capability-seams.md`） |
| 模型工具暴露面 | 3.2 节（39 个工具包，权威清单见 `docs/tool-catalog.md`） |
| Bundle 清单 | 3.3 节（`packages/util/official-bundles/src/bundles.ts`） |
| Preset 模式与技能组件 | 3.4 节（五个预设 `standard` / `ptc` / `minimal` / `cordis` / `chat` 与自带技能） |

## 3.1 ctx 服务清单 (Watchpoints)

*   **[Watchpoint]**：全仓共 140 个核心/扩展 `ctx` 成员（核对见 `claims.json` 与 `docs/capability-seams.md`）；若 P:C 比率异常或 P=0，检查是否缺少 Provider 注册、走事件 waterfall，或该服务仅用于占位。

## 3.2 模型工具可见性

不同 `profile` 暴露的工具集差异（39 个工具包映射见 `docs/tool-catalog.md`）：
*   **base / headless / sdk / acp**：在 Host 平面默认挂载全套基础工具（`tool-bash`/`pwsh`、`tool-fs` 等；`sdk-app` 另在 Host 平面开启 `tool-plugin-manager`、`tool-document`、`tool-schedule`、`tool-ask-user`、`present` 与 `tool-cordis`）。
*   **web / desktop / sdk-preset**：在 Host 平面关闭由 preset 接管的工具行，按会话选中的 Preset（`standard` / `chat` / `ptc` / `minimal` / `cordis`）重新编排；其中 `sdk-preset` 叠在 `dsh-base` + `dsh-sdk-app` 之上，挂载 `dsh-web-app` 5 个 preset 声明的同源生成副本，并恢复实时 `hmr`。
*   **sdk-minimal**：独立窄树（不叠 `dsh-base`），仅暴露持久 shell（`persistent-bash` / `persistent-pwsh`）与 `read_image`，并由 `working-directory-context` 提供工作目录上下文。
*   **cua-mcp**：独立窄树（`@deepseek-ai/dsh-cua-mcp`，不叠 `dsh-base`），无模型适配器与提示词侧工具，通过 MCP stdio 向外部 harness 暴露 `cua_get_api_reference`、`cua_run_code`、`cua_reset`。

## 3.3 交付单元 (Bundle)

*   **shipped profile templates（7 个）**：`acp`、`web`、`headless`、`sdk`、`sdk-preset`、`sdk-minimal`、`cua-mcp`（`PROFILE_TEMPLATES`）；对应 bundle：`dsh-base`、`dsh-web-app`、`dsh-headless`、`dsh-sdk-app`、`dsh-sdk-preset`、`dsh-acp-app`、`dsh-sdk-minimal`、`dsh-cua-mcp`（另 Electron Desktop 私有叠加 `dsh-desktop-host`）。
*   **可选 / 按需 / 连接器 / 退役清单**：`OPTIONAL_BUNDLES`（19 条，随安装出货、默认关）、`ON_DEMAND_BUNDLES`（2 条：`claude-code`、`codex`）、`CONNECTOR_BUNDLES`（7 条：飞书 / 企微 / 钉钉 / Tencent Meeting / Notion / Tencent Docs / Linear）、`RETIRED_BUNDLES`（4 条），定义单点在 `packages/util/official-bundles/src/bundles.ts`。

## 3.4 Preset 模式与随包技能

*   **五个 shipped preset**：`standard` / `chat` / `ptc` / `minimal` / `cordis`（Creator mode），定义在 `packages/bundle/web-app/presets/*.patch.yml`（`packages/bundle/sdk-preset/presets/*.patch.yml` 为同源生成副本；机制归 [`../../delegation-and-orchestration/preset-composition-and-contract-placement/`](../../delegation-and-orchestration/preset-composition-and-contract-placement/00-map.md)）。
*   **随包与内置技能**：
    *   `@deepseek-ai/dsh-agent-preset` 携带 `skills/dsh-doc/` 与 `skills/dsh-upgrade-plugin/`；
    *   `packages/skill/skill-office`（`@deepseek-ai/dsh-skill-office`）提供按需加载的 `office` 技能（由 Web 与 SDK profile 挂载）；
    *   `packages/computer-use/cua`（`@deepseek-ai/dsh-cua`）在挂载 `skills` 注册表时按 `offerSkill: true` 默认提供内置 `computer-use` 技能；
    *   （以上与仓内 `.agents/skills/` 中 23 个开发工作流技能分工。）

> [!NOTE]
> 最新的包数、服务数与工具包指标见 [`harness-idea/claims.json`](../../harness-idea/claims.json) 及 `docs/` 生成目录（`docs/capability-seams.md`、`docs/tool-catalog.md`、`docs/config-catalog.md`）；语料页面覆盖与核验状态登记在 [`catalog.json`](../../catalog.json)。
