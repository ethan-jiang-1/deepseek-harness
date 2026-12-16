# 06 · 用户视角：升级 `0.3.0` 后的 UI 与 UX 体验变化全景

前五章聚焦「插件开发者升级时要修哪些破坏性接口」；本章切换到**日常使用 DSH Web / Desktop 的终端用户视角**，从 `dsh-v0.2.2-rc.5` → `dsh-v0.3.0-rc.2`（5,068 提交、14,753 个变更路径）中提炼**升级后看得见、摸得着的界面、交互与新功能**。

> 口径：本章区分两类——**默认即得**与**按需开启**（插件页 / 设置）。所有能力都能在 `_digested/` 与对应包 README 里找到机制解释；本章只讲用户感受。

---

## 零、一分钟省流

| 你在 `0.2.2` 里的日常痛点 | `0.3.0` 升级后的直观改善 | 开箱即得？ |
|---|---|---|
| 想从聊天里直接连到公司工具（飞书 / 钉钉 / 企微 / Notion / Linear） | 新增**连接器**（`/plugins` 里挂账号），账号集中管理 | 需挂连接器 |
| 想在 Telegram / QQ / Lark 里让 DSH 干活 | 新增 **IM 机器人接入**（`im`、`im-connector-lark`、`im-connector-qq`、`im-telegram-store`） | 需启用 IM bundle |
| 想让 DSH 读消息 / 朗读回答 | 新增**朗读**（read-aloud）与 **TTS / STT** provider；语音输入默认识别器改「自动」（有 DeepSeek 凭据时走云端） | 需开启 |
| 想在同一个会话里开一条支线讨论 | 新增 **sidechat** 侧边对话 | 需开启 |
| 想远程跑工具 / 文件操作 | **exec-host**（原 workspace-root / remote-ssh）统一成执行宿主，SSH 默认会 provision 一个托管 Node | 需配置 |
| 觉得设置页「内置插件」章节没用 | 该章节删除，插件设置统一出现在 **Plugins 页**；通用设置按组重排 | 是（默认） |
| 觉得聊天视图滚动卡、长会话重 | Client 换到 **React 19**，交互更顺；过程流、会话面板有整理 | 是（默认） |
| 桌面端有多台设备 / 想看设备信息 | 新增**设备列表**（`deviceHub`、`ui-device-info`）与远程配置 | 是（默认） |
| 用 CUA 需要单独开一个 experimental 选项 | CUA 变成**内置 profile 设置**，不再需要可选 bundle | 是（默认） |
| 用 SDK 时想查运行时 Cordis 状态 | SDK profile 新增 `cordis_inspect` 工具（原来要两个工具） | 是 |

---

## 一、开箱即得的 UI / UX 核心改善

### 1. 设置与插件管理

- **Settings → Built-in plugins 章节删除**：插件自己的设置页现在**同时出现在 Plugins 页**（bundle 行或 bundle 页上）与 Settings 里；页面通过 `settings.section.view` 统一渲染。
- **通用设置按组重排**：`display`（权限、动作卡片、transcript 视图、开发者工具、性能用量）、`interaction`（回车发送、快捷键、链接打开）、`data`（session-log-deepseek）、`updates`（当前版本、桌面更新通道）四组，第三方挂在 `settings.general.item` 的新增行仍生效。
- **Plugins 页**：插件详情/发现与长图文说明（沿 0.2.2），可一键更新 npm / Git 插件（失败回滚）。

### 2. 新领域功能

| 能力 | 用户看到什么 |
|---|---|
| **连接器** | 设置 / 插件页里为飞书、钉钉、企微、Notion、Linear、Tencent Docs、Tencent Meetings 挂账号（`ctx.connectors` / `connectorAccounts`）。 |
| **IM** | 在 Telegram / Lark / QQ 的对话里驱动 DSH；IM 会话命令与持久化（一条消息来源字段）。 |
| **语音** | 朗读模型回答（read-aloud）、TTS/STT provider；语音输入默认「自动」，有 DeepSeek 凭据时走云端识别（否则本地 SenseVoice）。 |
| **Sidechat** | 在会话旁开侧边对话。 |
| **执行宿主（exec-host）** | 远程 / SSH 工具执行；SSH 主机默认装一个托管 Node。 |
| **设备** | 设备列表与远程配置（`deviceHub`、`remoteConfig`、`deviceInfo`）。 |
| **共享纹理 / 帧转发** | CUA 画面在新窗口的实时传输（`sharedTexture`、`frameForwarding`、`office-frame-forwarding`）。 |

### 3. 对话与会话

- **聊天视图**：Chat 节点 renderer 有 `usePresentation`；`history` 的渲染更稳、过程流整理。
- **会话面板**：活动面板（activities）改用 `sessionPanelActivities`；面板指示器由插件自绘（旧 `session-panel.indicator` 槽删除）。
- **对话焦点**：按 kind 标记（`conversation-focus-kinds`），切换会话/视图的体验更一致。

### 4. Computer Use

- **CUA 变成内置 profile 设置**：不再需要单独启用 `cua-bundle`。
- macOS：`show()` 区分「显示应用」与「恢复窗口」；其它 Space 窗口能原地显示；被遮挡时报告 `WINDOW_OBSCURED`；用户正在输入时可拒绝前台动作。
- Windows：子树读取中断时返回带标记的部分树；打开 CUA 时可用「用户活动」跳过打扰动作；应用同意按 AUMID 共享。
- **系统输入默认关**：需要显式 opt in 才会要系统鼠标/键盘。
- app-cast 帧率默认 30 → 15（远端窗口预览刷新最少减半）。

### 5. 其它

- **远程配置与兼容性**：插件版本兼容性由启动预检处理——不兼容插件会被自动禁用并打印提示，不会拖垮整个 profile；需要时可 `allow-version` 精确豁免。
- **持久化**：`SESSION_FORMAT_VERSION` 仍为 4；新事件（CUA 活动/输入通知、side-session 来源、自动恢复来源、todo/latest reminder 来源等）由新版本写入，**旧进程读不了**。

---

## 二、可能影响老习惯的可见变化（别误判为 bug）

1. **设置 → Built-in plugins 不见了**；插件设置改在 Plugins 页找。
2. **系统鼠标/键盘（CUA）默认不再允许**；要用得在 profile 里 opt in。
3. **`apply_patch` 工具默认出现**（在 `edit` 开启的 profile 里）；不想看就 `applyPatch: false`。
4. **`working_directory` 工具没了**，改由 context 插件提供 cwd 行。
5. **`office_*` 工具改名 `document_*`**；office 技能合并成一个 `office`。
6. **`list_agents` 返回对象而非数组**（带 capacity）。
7. **时间上下文文本加了 `system-reminder` 包裹**。
8. **DeepSeek 路由 / web provider 需要 `dsh-deepseek-auth`** 才能认证；旧 credential helper 移除。
9. **`deepseek-chat-import` 不再从「新建会话」旁按钮进**，改到 Settings → General。
10. **`cua-bundle` 退役**：旧的「启用 CUA bundle」步骤作废；CUA 成为内置设置。
11. **桌面更新通道**：nightly 偏好会被重置为 stable，通道项暂时隐藏直到解锁；网站安装器只给 Stable；Development 单独暴露。
12. **`workspace-write` 边界跟随 Session 的工作目录**（worktree 里的 Session 不再写原项目）。
13. **`workspace-changes` 只等 3 秒**（原 30 秒）：慢 git 不再出 changed-files 卡。
14. **pi-ai 目录删了 310 + 22 个 model ID**：某些模型不再可选。
15. **Node 24.22.3 / 26.13.1 以下起不来**。
16. **设置页 / 插件页 / 聊天 / 面板的 DOM 结构变了**：自定义 CSS 或选择器插件可能错位（见 03 §5）。
17. **推荐卡片默认开启**（原 Personalized recommendations bundle 已退役）：Web/SDK 默认挂载 `action-cards` 等六行；回答可能多出 `action-card` 卡片，Settings → General 的开关控制 `action-cards.enabled`。旧 `propose_action` 卡片只作为普通工具行显示。
18. **工具目录变化**：Web `standard` 默认多出 `cordis_inspect`（`tool-cordis`）、`apply_patch`（follow edit）；PTC 默认变成 persistent/scoped REPL 且 `run_code` 说明大改；`run_code` 输出来自 `inspect` 而非返回值。
19. **会话面板换承载**：Session header entries 移入 Session panel；`session-panel-indicator` 槽删除，指示器由插件自绘；活动 API `sessionActivities` → `sessionPanelActivities`。
20. **插件页/设置页**：Built-in plugins 章节和 `settings.plugins.tab` 删除；插件设置出现在 Plugins 页的 bundle/row 页面；General 设置按 group 重排（Display/Interaction/Notifications/Data/Updates）。
21. **登录与 Cookie**：旧 `connection.config.cookieMaxAgeDays` 不再生效；Cookie 由新的 authentication-token 管理；v2 Cookie 可认证页面；所有 Web 路由默认要求认证，自定义公开资源需显式匿名声明。登录页、`/connect`、设备/远程登录流程都应重新验收。
22. **插件事件流/HMR**：匿名 `/plugins/events` 删除，改为认证的 `pluginEvents/follow`；无权限的 Peer（viewer）不会自动收到插件更新；切换 Host release 后页面只提示不热替换，需要刷新。
23. **`ui-react`/React 19**：自定义 Web 组合缺 `ui-react` 会白屏/模块表报错；页面不再自带 React 副本；旧 React 18 插件可能仍显示但交互/渲染异常。

---

## 三、按需开启的能力（插件页 / profile 设置）

| 能力 | 怎么开 |
|---|---|
| IM bundle | 插件页启用 `@deepseek-ai/dsh-im-bundle`（或对应 connector） |
| 语音输入 / 朗读 | 插件页启用 `@deepseek-ai/dsh-experimental-voice-input-bundle` / `@deepseek-ai/dsh-read-aloud-bundle`；语音识别 provider 在 bundle 详情里选（本地 SenseVoice / 自动） |
| Sidechat | 插件页启用 `client-ui-sidechat` |
| 连接器 | 插件页启用对应 `dsh-connector-*` 并在页面里挂账号 |
| Exec host / SSH | profile 的 exec-host 设置；SSH 主机的 bootstrap / Node runtime |
| 共享纹理 / 帧转发 | Desktop 侧产品预加载提供纹理；Web 页面无服务 |
| `dsh-sdk-preset` | SDK 使用 `sdk-preset` profile 名称 |

---

## 四、给非技术读者的三句话

1. **升级后看起来没变坏、还有更多可挂的东西**：连接器、IM、语音、sidechat、exec-host、设备列表都是新能力。
2. **有几处默认行为翻转**：CUA 系统输入默认关、`apply_patch` 默认开、`deepseek-chat-import` 入口换地方、设置页「内置插件」章节没了。
3. **如果要回到旧行为**：`applyPatch: false`、CUA 需要时再 opt in、语音识别选本地 SenseVoice、插件用 `allow-version` 豁免。升级前请先备份 `~/.dsh/profiles/`（见 08）。
