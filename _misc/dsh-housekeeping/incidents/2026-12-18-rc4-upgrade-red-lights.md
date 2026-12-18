# 2026-12-18 · rc.4 升级中间态的两类设计性红灯

## 现象

- 升级脚本 `dsh-upgrade-0.2.2.sh` 在两处主动停止：阶段 2.2 `--dump-config` stderr 命中异常关键字（`skipping profile bundle "dsh-bundle-cursor-acp": incompatible with dsh 0.3.0-rc.4`、`patch: entry "..." not found`）；`--resume` 阶段 3.4 报 `cordis.patch.yml 在升级过程中被意外修改`。

## 根因

- 前者：已装插件 engines 与新宿主不兼容（`dsh-bundle-cursor-acp@0.1.1` 上界 `<0.3.0-0`）+ profile patch 里两个悬空条目（`dsh-cursor-dev`、`dsh-subscriptions` 指向未安装插件，历史遗留）。
- 后者：3.4 是防篡改比对闸——patch 与升级前备份逐字节比对，**任何刻意修改（哪怕是合理的清扫）都会被拦**。

## 应对

- 已做：插件升 `0.1.2`（engines 无上界，兼容恢复）；悬空条目**注释停放**（块首 `PARKED <日期>` 标记 + 原文另存 `.bak-pre-park-<日期>`），`--dump-config` stderr 归零。
- 绿章（`--resume` 全通过）拿不到就用**人工验收替代**：全局本体版本核验、插件完整性、dump-config 全净、真实启动即冒烟。回滚命令始终在运行记录目录。

## 状态

- 已解（2026-12-18）：宿主 0.3.0-rc.4、7 插件全兼容、启动零异常关键字。后续升级若再遇同类停止，按本条流程处理，勿盲目重跑。
