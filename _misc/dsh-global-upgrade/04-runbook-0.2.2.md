# `0.2.2` 全局升级执行与验收手册（`0.2.1 → 0.2.2-rc.5`）

本手册配套 [`dsh-upgrade-0.2.2.sh`](./dsh-upgrade-0.2.2.sh)，面向从 **`0.2.1` 系列**跨版本升级到 **`0.2.2` 系列（如 `0.2.2-rc.5`）** 的全局安装环境。与历史小步手册（[`01-runbook.md`](./01-runbook.md)）不同，`0.2.2` 是一次跨运行基线与插件契约的破坏性升级。

> **两条铁律不变**：① 只走全局 `npm i -g` + `dsh plugin`，不引用源码仓库；② 必须在**独立终端**执行，不能在正在被升级的 `dsh web` 会话内运行。

---

## 一、与 `0.2.1` 升级脚本的核心差异（先看这 5 条）

1. **Node 运行时硬门槛升至 `>= 24.9.0` + 前缀对齐**：
   - `dsh 0.2.2` 放弃 Node 22。如果你此前在 Node 22 下全局安装过 `@deepseek-ai/dsh`，必须先切到 Node `>= 24.9.0`（例如 `nvm use 24`）并在当前 Node 24 全局前缀重新安装 `@deepseek-ai/dsh`，否则 `which dsh` 仍会指向 Node 22 旧目录。
   - `dsh-upgrade-0.2.2.sh` 在阶段 0.1 会同时校验 `node -v >= 24.9.0` 与 `dirname $(which dsh) === $(npm prefix -g)/bin`。
2. **`cordis.patch.yml` 废弃项静态预检**：
   - 阶段 0.3 自动扫描 `cordis.patch.yml` 中会在 `0.2.2` 启动失败的已删除包名与已拒绝配置键（例如 `experimental-agent-team*`、`office-to-pdf`、`deepseek-account-platform`、`maxMembers`、`maxParallelSubCalls` 等）。命中时须对照 [0.2.1 → 0.2.2 插件迁移手册](../plugin-migration-0.2.1-to-0.2.2/00-index.md) 清理。
3. **自动退役 bundle 放行**：
   - 若 profile 此前装过 `@deepseek-ai/dsh-experimental-agent-team-profile`，`0.2.2` `app-boot` 启动时会自动从 `dsh.profile.bundles` 剥离它。`dsh-upgrade-0.2.2.sh` 阶段 3.3 识别 `RETIRED_BUNDLES`，不会将其误判为“意外丢失 bundle”。
4. **Session 存储前向不兼容（强烈建议备份 `~/.dsh/sessions`）**：
   - `0.2.2` 写入的 `team/mode`、`subagent/catalog` v3 和带 `ownerName` 的 `team/task` 会被 `0.2.1` 旧版拒绝。执行跨线升级时建议加上 `--backup-sessions` 参数。
5. **第三方旧插件可能因源码接口变化在运行期被禁用或报错**：
   - 即使 `engines.dsh` / `peerDependencies` 声明范围满足，若旧插件用到了 `useAnchoredPosition`、`Menu.getAnchorRect`、`ctx.menus`、`system-prompt/assemble` 的 `tools`、`ja/es/fr` 语言重复注册等被移除接口，仍会在启动或 UI 打开时报错（见 [插件迁移手册](../plugin-migration-0.2.1-to-0.2.2/00-index.md)）。

---

## 二、标准执行步骤

```sh
# 1. 在独立终端先切换到 Node >= 24.9.0，并确认全局 npm 前缀一致
nvm use 24
node -v                      # 期望 >= v24.9.0
which dsh                    # 若仍指向 v22 前缀，先停旧 web 再在 v24 下装一遍 dsh

# 2. 先只读预检（检查 Node 前缀、已装插件声明、cordis.patch.yml 废弃项、运行中进程）
cd /Users/bowhead/deepseek-harness/_misc/dsh-global-upgrade
./dsh-upgrade-0.2.2.sh --dry-run --to 0.2.2-rc.5

# 3. 确认预检无阻断项后正式执行（推荐加 --backup-sessions 归档会话）
./dsh-upgrade-0.2.2.sh --to 0.2.2-rc.5 --backup-sessions
```

如需指定其他 profile（如 `headless` 或 `sdk`）或顺带升级 `dshmarket`：

```sh
./dsh-upgrade-0.2.2.sh --profile web --to 0.2.2-rc.5 --market 1.73.7 --backup-sessions
```

回滚（退回 `meta.txt` 记录的 `prev_version` 与四个 profile 文件）：

```sh
./dsh-upgrade-0.2.2.sh --rollback
```

> **回滚警示**：如果升级后你在 `0.2.2` 下新建或跑过包含 `team/mode` / `subagent` v3 的会话，退回 `0.2.1` 后请用备份目录中的 `sessions.tgz` 还原 `~/.dsh/sessions`，不要让 `0.2.1` 直接读写 `0.2.2` 产出的新会话。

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
   - 确认 7 个自定义 provider 与 `agent-default-model` 仍在模型选择器中正常出现且可发通消息。
