# 2026-12-22 · 会话树组级归档（28 → 20 组）

- **目标与版本**：运行态数据 `~/.dsh/sessions/`（全局 dsh **0.3.0-rc.4** 的会话根）。
- **改动内容**：8 个外部工具/临时目录的项目组 `mv` 进 `~/.dsh/sessions-archive/`：`--private-tmp--`、`--Users-bowhead-zzz--`、`--Users-bowhead-mattpocock-skills--`、`--Users-bowhead-OpenSpec--`、`--Users-bowhead-pstack--`、`--Users-bowhead-pi-mono--`、`--Users-bowhead-ZCode--`、`--Users-bowhead-opencode--`（合计 69 会话）。`ai_dsh_*`（活跃插件开发）与 `ai_dev_*`（自家项目）全部原样。
- **原因**：削减 `findLog` 全树遍历成本（每次遍历的组级探测 28 → 20，约 -30%），缓解 [`../../incidents/2026-12-21-flood-wedge-recurrence.md`](../../incidents/2026-12-21-flood-wedge-recurrence.md) 的洪水楔死；用户当日明确指示。
- **与 12-18 口径的张力（如实记录）**：[`../../00-index.md`](../../00-index.md) 曾裁定 `sessions-archive/` 保留空目录（清扫走删除路线）。本次按用户指示重新启用归档位，用途不同——不是清扫，是组级成本削减；MANIFEST 在归档目录内。
- **恢复（revert）**：`mv ~/.dsh/sessions-archive/<组名> ~/.dsh/sessions/` 逐组移回即可，无需其他操作。
- **丢弃条件**：无固定期限；`findLog` 根治项发版生效后，若组级成本不再是问题，可按用户裁定并入清扫轮一并删除。
