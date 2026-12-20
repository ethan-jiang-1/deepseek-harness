# 01 · Desktop 与 CLI/Web 各做到哪一步：架构分界、平台支持与社区反馈

很多人第一次看仓库里的 `apps/` 目录，会看到 `cli`、`web`、`desktop`、`desktop-host`、`desktop-publisher`、`plugin-market-generator` 六个子包，再加上文档里不时出现的 `standalone` 字样，容易搞不清官方到底发了几套软件。本篇把两份真实应用发布物的工程成熟度、操作系统边界、隔离关系和社区反馈一次摊开。

---

## 一、先拆清词：只有两份可安装应用，且共用同一版本号

首先排掉两个名称干扰项：

- **`sdk-minimal` 的“standalone bundle”**：指 [`docs/architecture.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/architecture.md#application-launch) 里不依赖 `dsh-base` 的精简 SDK Profile 模板，不是独立安装包。
- **会话日志里的“standalone events”**：指 [`docs/subsystems/session.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/session.md) 中挂在对话轮次之外的独立事件记录。
- **`desktop-publisher`、`plugin-market-generator` 与 Python wheel**：`desktop-publisher` 负责桌面端私有发布元数据、灰度与官网发布，`plugin-market-generator` 用于构建插件市场静态索引，都不是终端用户安装的第三套应用；Python SDK 的运行包里面装的依然是同一个 `dsh` CLI 启动器。

真正面向用户分发、能“装成应用”的只有 **Desktop** 和 **CLI / Web（`@deepseek-ai/dsh`）**。两者并不是“桌面壳自己定一套版本号、内核另走一套”，而是遵循严格的**同版本整体发布**原则——[`apps/desktop/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/README.md#key-technical-decisions) 明确写明 Electron 壳与 `@deepseek-ai/dsh` 永远保持完全相同的版本号，哪怕桌面壳一行代码没改，内核升级就是一次完整的 Desktop 发版。

两套壳在工程实现上的核心差异，在于**谁提供运行时底座**：

1. **Desktop 把整套运行环境全包圆了**
   - **渲染与通信**：Electron 主进程加载打包好的 `dsh-app://app/` 前端资源，子进程以 `ELECTRON_RUN_AS_NODE=1` 拉起共享的 Profile 运行器（`desktop-host`），默认监听 `127.0.0.1` 的操作系统随机端口（因此绝不会跟本地 `dsh web` 的 `3080` 端口撞车）。HTTP 与 WebSocket 请求经过主进程认证后转发给该 Host，渲染层拿不到任何裸文件系统、Shell 或原始 Electron IPC 权限。
   - **自带离线工具链**：安装包内嵌独立的 Node.js、pnpm 以及预装好 `numpy`、`pandas`、`python-docx`、`python-pptx`、`openpyxl`、`Pillow` 等依赖库的 Python 环境。首次触发 `load_workspace_dependencies` 工具时，这套环境会直接离线解压到 `$DSH_HOME/dsh-runtimes/dsh-primary-runtime` 下供 Office 技能和工作区脚本使用，完全不要求用户电脑装过 Node 或 Python。
   - **内置桌面操控与三类官方可选扩展**：在 `dsh-web-app`（Web 与 Desktop 共用）中，桌面操控（Computer Use / `ui-cua` via `cua.patch.yml`）在 macOS 与 Windows 上**默认开启**（`enabled: true`，并默认注册内置 `computer-use` 技能），不再属于需额外开启的可选包；其余官方扩展统一登记在 [`@deepseek-ai/dsh-official-bundles`](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/util/official-bundles/src/bundles.ts) 中，分为 **19 个随安装包附带、默认关闭的可选 Bundle（`OPTIONAL_BUNDLES`）**、**2 个按需安装的官方子智能体 Bundle（`ON_DEMAND_BUNDLES`：`subagent-claude-code`、`subagent-codex`）** 以及 **7 个按需单独安装的官方连接器 Bundle（`CONNECTOR_BUNDLES`：`feishu`、`wecom`、`dingtalk`、`tencent-meeting`、`notion`、`tencent-docs`、`linear`）**。
   - **生命周期与更新闭环**：支持关闭窗口退驻后台（Windows 带系统托盘与首次隐藏提示，macOS 留驻 Dock）；按 `⌘Q` 或点退出前会向 Host 查询是否有运行中的智能体、排队消息或定时提醒并弹窗确认。后台按约 10 分钟（±20% 抖动，失败指数退避至 1 小时）轮询更新源；点重启安装前会先锁定新请求、排空在途任务，若停机或替换失败会自动恢复当前版本的 Host。
2. **CLI / Web 轻量复用你本机的 Node 环境**
   - 通过 `npm install -g @deepseek-ai/dsh`（或 `pnpm add -g`）装进你当前的 Node 环境（如 nvm 目录）。
   - `dsh` 是全仓库唯一受支持的 Node 应用启动器：敲 `dsh web` 在本机起 Web 服务（默认 `3080`）并用任意浏览器打开同一套前端界面；敲 `dsh --profile headless "任务"` 跑单次无头任务；敲 `dsh --profile sdk` 或 `acp` 则通过标准输入输出对接自动化客户端。
   - 需要跨机器远程访问、挂 TLS 证书或接反向代理时，只能用 `dsh web`（支持 `--host`、`--port`、`--public-url`、`--trusted-host` 等参数），Desktop 明确不做对外监听。

---

## 二、操作系统与芯片架构支持边界

Desktop 的打包脚本（[`apps/desktop/scripts/package-target.ts`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/scripts/package-target.ts)）定义了四个固定构建目标：`mac-arm64`、`mac-x64`、`win-x64` 与 `linux-x64`；其中面向生产的 COS 发布通道（[`apps/desktop/packaging/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/packaging/README.md)、[`apps/desktop/publishing/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/publishing/README.md)）当前仅覆盖 macOS 与 Windows，Linux x64 仅启用 `test`/`nightly` 测试更新源。各平台真实可用状态如下：

| 平台与架构 | Desktop 官方支持 | 工程细节与使用建议 |
|---|---|---|
| **macOS Apple Silicon（`mac-arm64`）** | ✅ 主力同步跟版 | 官方下载页标注需 macOS 13+；完成 Apple 签名、公证与 Hardened Runtime（含麦克风系统权限声明）；自动更新走 `zip` + 所选通道 feed（`stable-mac.yml` / `develop-mac.yml` / `nightly-mac.yml`），首次安装走固定地址 `dsh-latest-macos-arm64.dmg`（要求内嵌 `stable` 通道构建） |
| **macOS Intel（`mac-x64`）** | ✅ 支持，但发版偶有滞后 | 同样提供固定下载包 `dsh-latest-macos-x64.dmg` 与签名公证（附带 Rosetta 所需可执行内存权限），但构建推进可能慢于主力（例如 `2026-10-25` 实测快照中，`mac-arm64` 与 `win-x64` 更新源已同步至 `0.2.1-rc.3`，而 `mac-x64` 仍停在 `0.2.1-rc.1`） |
| **Windows x64（`win-x64`）** | ✅ 主力同步跟版 | 采用硬件令牌（EV）对全部可执行文件与 `.dll`/`.pyd` 逐一签名校验；NSIS 安装器限制当前用户目录安装，卸载器会清理 `%APPDATA%` 下的 Electron 数据与更新缓存，但**绝不触碰 `~/.dsh`（或 `DSH_HOME`）里的用户数据** |
| **Windows on ARM（`win32-arm64`）** | ❌ 无原生包 | 解包开发态虽能启动窗口，但内置的 Python 依赖载荷固定为 `x64`，调用 `load_workspace_dependencies` 时可能因架构校验（对比载荷架构与宿主 `process.arch`）被拒绝 |
| **Linux x64（`linux-x64`）** | ⚠️ 仅 `test`/`nightly` 测试包（生产未启用） | [`apps/desktop/package.json`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/package.json) 提供官方打包脚本 `package:linux:x64`（根命令 `package:desktop:linux:x64`），并配有 GitHub Actions 打包流 [`.github/workflows/linux-package.yml`](https://github.com/deepseek-ai/deepseek-harness/blob/master/.github/workflows/linux-package.yml)，在 `dsh-linux-package` 自托管节点上构建官方 `AppImage` 并生成 `nightly-linux.yml` 测试更新源；但按 [`apps/desktop/packaging/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/packaging/README.md)，Linux 留存与发布目前仅支持 `test` 预设与 `nightly` 通道，生产 COS 通道及其他 Linux 通道尚未启用（无 ARM64 桌面包）。**Linux 生产用户仍应直接使用 `@deepseek-ai/dsh` + `dsh web`**，核心 Agent 与插件能力完全一致 |

### 三通道更新模型（`stable` / `develop` / `nightly`）

Desktop 的自动更新由三个显式通道组成（见 [`apps/desktop/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/README.md#local-desktop-settings) 与 [`apps/desktop/publishing/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/publishing/README.md#publish-feeds)）：

- **`stable`**（`stable.yml` / `stable-mac.yml`）：**默认通道**。若本地 `desktop/settings.json` 未保存通道，且安装包未标记 `dshDesktopUpdateChannel: develop`，客户端即使用 `stable`；旧版或未解锁的 `nightly` 选择也会回落到 `stable`。固定地址 `dsh-latest-*` 安装包仅允许使用内嵌 `stable` 通道的构建。
- **`develop`**（`develop.yml` / `develop-mac.yml`）：公开可选通道；若安装包标记 `dshDesktopUpdateChannel: develop` 且未保存通道偏好，则默认选择 `develop`。
- **`nightly`**（`nightly.yml` / `nightly-mac.yml` / `nightly-linux.yml`）：**默认锁定**，需在 **Settings → General** 中连续点击 **Current version** 5 次并在风险提示中确认，才会向壳级 `desktop/settings.json` 写入 `"version": "1"` 与 `updates.channelUnlocked: true`。

每个安装包发布时**只生成其所选通道对应的 YAML**，三个通道均独立于版本后缀——`stable` 同样可以投递 prerelease/RC 版本，并不存在 `stable` 之外额外生成其他通配 feed 的机制。

---

## 三、Desktop 与全局 CLI 共存：哪里天然隔离，哪里默认互通？

在同一台电脑上既用 nvm 装了全局 `@deepseek-ai/dsh`，又装了 Desktop 应用，两者的关系可以精确切分为两层：

1. **可执行层、插件依赖与界面设置：完全独立**
   - Desktop 跑自己的 `app.asar/dsh` 和内置 pnpm，独占 `$DSH_HOME/profiles/desktop` 及它的写锁；全局 `dsh web` 跑 nvm 里的包，读写 `$DSH_HOME/profiles/web`。两边升级互不跟随，在一边装坏了插件也绝不会连累另一边。
   - **应用设置默认按 Profile 分开（存在第 3 层 Home 覆写时例外）**：虽然 [`apps/desktop/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/README.md#known-limitations) 的已知限制里有一句旧表述把 `settings` 列在共享项里，但按当前源码实现，前端设置面板（`configEditor`）默认读写各自 Profile 下的 `profiles/<name>/cordis.patch.yml`（`$DSH_HOME` 根下只剩早期版本迁移后留下的 `.imported` 标记），因此正常情况下改 Desktop 的设置不会改动 `dsh web` 的设置。**例外**：当 `$DSH_HOME/cordis.patch.yml` 已覆写某个由 Bundle 或 Profile 声明的条目 `config`（且无命令行 `--patch` 覆写）时，`ConfigEditor.target()` 会把保存**重定向写入 `$DSH_HOME/cordis.patch.yml`**，此时修改或重置会对共享该 `$DSH_HOME` 的所有 Profile 生效。
   - **唯一需要注意的命令行开关**：Desktop 菜单里的 `Manage dsh Command…` 会在 macOS 创建 `/usr/local/bin/dsh`（或在 Windows 写入用户 `PATH`），把终端里的 `dsh` 指向桌面端内置运行时。如果你不想让它盖过 nvm 里的 `dsh`，别点安装，或者点 `Remove` 即可无损恢复原状。
2. **用户数据层（`$DSH_HOME`）：默认共享**
   - 只要没改环境变量 `DSH_HOME`，两边默认都指向 `~/.dsh`，共同读写里面的会话历史（`sessions/`）、API 密钥与登录凭据（`.credentials.yaml`）、工作区注册表（`storages/workspace.json`）以及二进制附件（`attachments/`）。
   - 对大多数把 Desktop 和 CLI 当作“同一个工作台的两种入口”的用户来说，这种互通正是想要的效果；但如果你想拿其中一边当“不怕搞坏的插件实验室”，就必须按 [`03-isolated-lab-and-cli-upgrade.md`](./03-isolated-lab-and-cli-upgrade.md) 拆开两个根目录。

---

## 四、社区真实反馈：认可什么，抱怨什么？

结合 GitHub 生态数据与 Hacker News 上的两轮热门讨论（开发者预览贴与桌面版上线贴，以下量化读数均为 `2026-10-25` 实测快照，仅反映当时热度量级：仓库约 26 万 Star、npm `@deepseek-ai/dsh` 周下载约 33.3 万次、GitHub 带 `dsh-plugin` 标签仓库逾 2.2 万个），真实用户对这两份发布物的评价高度集中：

- **最受认可的两点**：
  1. **降低日常启动门槛**：重度用户在保持同一套 Harness 能力的前提下，把“开终端敲命令起服务”变成了“点一下 Dock 图标直接干活”，并且遇到缺顺手小功能（比如快捷键缩放字号）第一反应就是直接让内置 Agent 写个插件补上。
  2. **架构可塑性高**：技术讨论里评价最高的是底层的全插件化 Cordis 组装模型，不少人把它比作“Agent Harness 里的 Emacs”。
- **吐槽最集中的三件事**：
  1. **桌面端默认开启产品分析遥测**：[`apps/desktop/README.md`](https://github.com/deepseek-ai/deepseek-harness/blob/master/apps/desktop/README.md#application-overview) 写明桌面端启用了遵循收集策略的产品分析（提供界面实时开关，而纯 `dsh web` 默认不包含该遥测）。在意这一点的用户除了在设置里关掉，也常在首次启动前直接往 `$DSH_HOME/cordis.patch.yml` 写入禁用规则（具体写法见 [`02` 篇](./02-plugin-install-and-dev-bypass.md)）。
  2. **Electron 体积与资源占用争议**：300 MB 级的安装包（含完整 Node + Python 科学计算与文档依赖库）让偏爱轻量原生应用的开发者觉得笨重——这类用户直接退回 `dsh web` 即可避开 Electron 开销。
  3. **官方不内置插件市场带来的找包与信任成本**：由于官方坚持不内置中心化市场源（`"DSH ships no index source"`），社区自发长出了多个第三方插件目录站与 JSON 索引源，质量参差不齐。保守用户倾向于只开官方按需组件（On-demand Official）或用 Creator 模式让模型在本地自写自用，而不轻易安装陌生第三方包。

> 核验状态见 [核验基线登记](../00-baseline.md)。
