# 五张横切清单

> [!IMPORTANT]
> 本专题作为「反查索引」，将分散在各包的 `ctx` 服务、模型工具与命令收拢至此，避免重复造轮子。

## 清单索引

| 需求侧面 | 索引节 |
|---|---|
| 核心 `ctx` 服务 | 3.1 节（139 条，权威清单见 `docs/capability-seams.md`） |
| 模型工具暴露面 | 3.2 节（39 个工具包，权威清单见 `docs/tool-catalog.md`） |
| Bundle 清单 | 3.3 节（`packages/util/official-bundles/src/bundles.ts`） |
| Preset 模式与技能组件 | 3.4 节（五个预设 `standard` / `ptc` / `minimal` / `cordis` / `chat` 与自带技能） |

## 3.1 ctx 服务清单 (Watchpoints)

*   **[Watchpoint]**：全仓共 139 个核心/扩展 `ctx` 成员（核对见 `claims.json` 与 `docs/capability-seams.md`）；若 P:C 比率异常或 P=0，检查是否缺少 Provider 注册、走事件 waterfall，或该服务仅用于占位。

## 3.2 模型工具可见性

不同 `profile` 暴露的工具集差异（39 个工具包映射见 `docs/tool-catalog.md`）：
*   **base / headless / sdk / acp**：在 host 平面默认挂载全套基础工具（`tool-bash`/`pwsh`、`tool-fs` 等；`sdk-app` 另开启 `tool-plugin-manager`、`tool-document`、`tool-schedule`、`tool-ask-user` 与 `present`）。
*   **web / desktop**：在 host 平面关闭由 preset 接管的工具行，按会话选中的 Preset 重新编排。
*   **sdk-minimal**：独立窄树，只暴露持久 shell + `read_image` + `working_directory`（不叠 `dsh-base`；`working_directory` 工具在 0.3.0 已删除，改由 `working-directory-context` 提供 cwd 行）。

## 3.3 交付单元 (Bundle)

*   **shipped profile templates**：`acp`、`web`、`headless`、`sdk`、`sdk-preset`、`sdk-minimal`（`PROFILE_TEMPLATES`）；对应 bundle：`dsh-base`、`dsh-web-app`、`dsh-headless`、`dsh-sdk-app`、`dsh-sdk-preset`、`dsh-acp-app`、`dsh-sdk-minimal`。
*   **可选 / 按需 / 连接器 / 退役清单**：`OPTIONAL_BUNDLES`（19 条，随安装出货、默认关）、`ON_DEMAND_BUNDLES`（2 条：`claude-code`、`codex`）、`CONNECTOR_BUNDLES`（7 条：飞书 / 企微 / 钉钉 / Tencent Meetings / Notion / Tencent Docs / Linear）、`RETIRED_BUNDLES`（4 条），定义单点在 `packages/util/official-bundles/src/bundles.ts`。

## 3.4 Preset 模式与随包技能

*   **五个 shipped preset**：`standard` / `ptc` / `minimal` / `cordis`（Creator mode）/ `chat`（0.3.0 新增），定义在 `packages/bundle/web-app/presets/*.patch.yml`（机制归 [`../../delegation-and-orchestration/preset-composition-and-contract-placement/`](../../delegation-and-orchestration/preset-composition-and-contract-placement/00-map.md)）。
*   **随包创作技能**：`@deepseek-ai/dsh-agent-preset` 携带统一技能包 `skills/dsh-doc/`（另与仓内 `.agents/skills/` 中 23 个开发工作流技能分工）。

> [!NOTE]
> 查看 `catalog.json` 获取最新的包数与覆盖状态。
