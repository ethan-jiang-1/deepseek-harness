# `0.2.2` 全局升级执行与验收手册（`0.2.1 → 0.2.2-rc.5`）

本手册配套 [`dsh-upgrade-0.2.2.sh`](./dsh-upgrade-0.2.2.sh)，面向从 **`0.2.1` 系列**跨版本升级到 **`0.2.2` 系列（如 `0.2.2-rc.5`）** 的全局安装环境。与历史小步手册（[`01-runbook.md`](./01-runbook.md)）不同，`0.2.2` 是一次跨运行基线与插件契约的破坏性升级。

> **两条铁律不变**：① 只走全局 `npm i -g` + `dsh plugin`，不引用源码仓库；② 必须在**独立终端**执行，不能在正在被升级的 `dsh web` 会话内运行。

---

## 一、高可靠脚本机制与 `0.2.2` 专属守卫

[`dsh-upgrade-0.2.2.sh`](./dsh-upgrade-0.2.2.sh) 按「**全量预检 → 汇总门禁 → 备份 → 停机与静默归档 → 本体升级与多层验证 → 插件与完整性核验**」步步推进：

1. **全量预检汇总报告（先查完所有坑，再决定是否动文件）**：
   - `--dry-run` 严格只读（不在 `$DSH_HOME/backups` 创建任何目录或锁），一次跑完所有检查并输出 **通过 / 警告（WARN）/ 阻断（BLOCK）** 汇总清单与逐项修复建议；存在阻断项时返回非零退出码。
   - 正式升级也会先跑完阶段 0 全量预检，零阻断并经二次确认后才开始写备份与停机。
2. **Node `^24.22.3 || >=26.13.1`、物理前缀与写权限守卫**：
   - 同时校验 `node -v` 满足 `^24.22.3 || >=26.13.1`（24 线 24.22.3+；26 线 26.13.1+）、全局 `dsh` 与 `$(npm prefix -g)/bin` 物理路径一致、以及全局 `npm root -g` / profile / 备份目录可写，防止切完 nvm 后装错前缀或停机后撞权限错。
   - 阶段 0.4 始终向 npm registry 实查 `@deepseek-ai/dsh@<目标>` 存在性与 `engines.node` 要求（以及可选 `--market` 目标版本的存在性与对目标 DSH 的 SemVer 兼容性）。
3. **与 `app-boot` 同源的精确 SemVer 插件预检 + `compatibility.json` 保护**：
   - 复用全局 `dsh` / `npm` 携带的真实 `semver` 模块，按 `packages/boot/app-boot/src/plugin-compatibility.ts` 的相同规则逐个评估已装插件的 `engines.dsh` / `@deepseek-ai/dsh*` peer 声明与 `compatibility.json` 精确豁免，提前标出 `[OK]` / `[EXEMPT]` / `[INCOMPAT]`。
   - 存在 `[INCOMPAT]` 插件时默认阻断并给出 `dsh plugin --profile <p> allow-version ... --accept-risk` 或升级建议；若计划先升本体再处理插件，可显式加 `--allow-incompatible-plugins`。
   - 备份与回滚一并覆盖 `compatibility.json`（与 4 个 profile 核心文件逐一校验 SHA-256）。
4. **`cordis.patch.yml`（profile + home）废弃项扫描与退役 bundle 放行**：
   - 自动忽略纯注释行，同时扫描 profile 级与 `$DSH_HOME/cordis.patch.yml`（以及 `package.json` 和 `DSH_TOOLS_MODE` 环境变量）中已知的 `0.2.2` 已删除包名与已拒绝配置键；命中时默认阻断（调试可用 `--force-compat`）。
   - 阶段 3.3 识别 `RETIRED_BUNDLES`（如 `@deepseek-ai/dsh-experimental-agent-team-profile`），允许 `app-boot` 自动剥离而不误报丢失。
5. **跨 Node 前缀进程探测 + 停机后静默归档 `sessions.tgz`**：
   - 阶段 0.5 / 阶段 1 匹配任意 Node 全局前缀下运行中的目标 profile 全局进程（同时捕获旧 Node 22 与新 Node 24 的 `dsh web`，且不误伤源码 `tsx/esm .../bin.ts` 开发实例）。
   - 启用 `--backup-sessions` 时，阶段 0.5 先校验目标磁盘剩余空间；真正 `tar czf` 安排在**阶段 1.1 停机完全完成后**执行，随后用 `tar tzf` 校验归档可读性并原子落盘，避免热备导致 SQLite / JSONL 撕裂。
6. **并发互斥锁、状态机异常汇报与高可靠回滚**：
   - 变更模式获取 `$DSH_HOME/backups/.dsh-upgrade.lock` 互斥锁（带失效 PID 自动清理），防止双终端并发升级。
   - 全程通过 `set -Eeuo pipefail` + `ERR / INT / TERM / EXIT` trap 追踪所在阶段与变更状态（`clean` / `backup_created` / `host_stopped` / `host_upgraded` / `plugin_mutating` / `done`）；任何异常或 Ctrl-C 中断都会清理冒烟进程与临时文件、释放锁，并打印精确阶段、变更状态、日志目录与一键回滚命令。
   - `--rollback` 自动读取 `meta.txt` 中的 `profile`（防止跨 profile 误覆盖）、校验旧版在 registry 存在、恢复全部元数据与依赖后追加 `--dump-config` 复验。

---

## 二、标准执行步骤

```sh
# 1. 在独立终端先切换到 Node ^24.22.3 || >=26.13.1，并确认全局 npm 前缀一致
nvm use 24
node -v                      # 期望 v24.22.3+ 或 v26.13.1+
which dsh                    # 须与 $(npm prefix -g)/bin/dsh 一致

# 2. 先只读全量预检（零文件写入，输出通过/警告/阻断汇总）
cd /Users/bowhead/deepseek-harness/_misc/dsh-global-upgrade
./dsh-upgrade-0.2.2.sh --dry-run --to 0.2.2-rc.5 --backup-sessions

# 3. 确认预检 0 阻断后正式执行（推荐加 --backup-sessions 在停机后静默归档 sessions）
./dsh-upgrade-0.2.2.sh --to 0.2.2-rc.5 --backup-sessions
```

常用扩展选项：

```sh
# 指定非 web profile 并跳过自定义 provider 断言
./dsh-upgrade-0.2.2.sh --profile headless --to 0.2.2-rc.5 --skip-providers

# 顺带升级 dshmarket（自动校验新版对 0.2.2 的兼容性，升级后追加配置与冒烟复验）
./dsh-upgrade-0.2.2.sh --profile web --to 0.2.2-rc.5 --market 1.74.0 --backup-sessions

# 若存在 SemVer 未适配 0.2.2 的旧插件但仍想先升本体（启动时会被禁用，随后自行升级或豁免）
./dsh-upgrade-0.2.2.sh --to 0.2.2-rc.5 --backup-sessions --allow-incompatible-plugins

# 回滚（自动从 meta.txt 对齐原 profile 与 prev_version，并做回滚后 --dump-config 复验）
./dsh-upgrade-0.2.2.sh --rollback
```

> **回滚警示**：如果升级后你在 `0.2.2` 下新建或跑过包含 `team/mode` / `subagent` v3 的会话，退回 `0.2.1` 后请按回滚脚本提示用备份目录中的 `sessions.tgz` 还原 `~/.dsh/sessions`，不要让 `0.2.1` 直接读写 `0.2.2` 产出的新会话。

---

## 三、`0.2.2` 启动后重点验收项

除保留常规启动日志、端口、`cordis.patch.yml` 完整性与模型发送验收外，`0.2.2` 必须额外实机点验以下 5 项：

1. **第三方旧插件加载与 UI 交互**：
   - 启动日志无 `startup failed`、`disabling profile plugin`、`TEAM_INVALID_CONFIG`、`is no longer supported`。
   - 若装有 `dsh-better-sidebar`、`dshmarket`、`dsh-client-ui-skill-explorer` 等前端插件，重点打开侧栏、右键菜单、设置页与技能面板，确认浏览器 Console 无未捕获异常（排查是否受 `ui-primitives` CSS 锚定或 `ui-context-menu` 重构影响）。
2. **Agent Teams 新形态**：
   - 新会话输入区模型菜单出现 **使用智能体团队 / Enable agent teamwork** 开关（默认关）；开启后 `Subagents` 面板下方显示共享任务板。
3. **文件系统默认策略变化**：
   - `write` / `edit` 默认不再强制要求先 `read`；`standard` preset 默认可见 `apply_patch` 工具。
4. **Web 搜索路由与凭据**：
   - 若使用自定义 DeepSeek 网关，在「网页搜索与获取」设置页或对话中测试一次 `web_search`，确认未因 `0.2.2-rc.4` 的 `deepseek-official` 默认回退而误把密钥发往官方端点。
5. **自定义 `cordis.patch.yml` 与内置 preset 覆盖**：
   - 确认自定义 provider 与 `agent-default-model` 仍在模型选择器中正常出现且可发通消息。
