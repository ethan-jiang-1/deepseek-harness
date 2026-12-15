# 05 · 特定领域包与 SDK / Headless 变更

这一章按业务领域汇总“删除的包、改名的接口、行为变化”。如果你的插件没有涉及对应领域，可以快速扫过；一旦用到其中某项，务必按对应条款核对。

---

## 1. Web Search & Fetch

| 变化项 | 详情 | 迁移要求 |
|---|---|---|
| **Exa & Perplexity 搜索包删除** | `@deepseek-ai/dsh-web-search-exa` 与 `@deepseek-ai/dsh-web-search-perplexity` 已彻底移除 | 从依赖和组合中删除这两个包；[web-search-default-provider](../../docs/upgrade-guide/v0.2.2-alpha.2/web-search-default-provider/guide.zh.md) |
| **凭据与认证字段重构** | DeepSeek Search / Fetch 移除了共享的 `baseURL`、`apiKeyEnv`、`apiKey` 字段，改为按能力区分的计费方式与有序凭据来源，并跟随 DeepSeek 模型路由取端点 | 更新 `cordis.yml` 中的搜索/抓取插件配置字段；[web-search-credential-modes](../../docs/upgrade-guide/v0.2.2-alpha.2/web-search-credential-modes/guide.zh.md) · [web-search-billing](../../docs/upgrade-guide/v0.2.2-rc.1/web-search-billing/guide.zh.md) |
| **默认搜索路由变化** | `0.2.2-rc.4` 起交付组合不再固定搜索提供方，DeepSeek 模型会话默认回退使用旧版 `deepseek-official` Messages 搜索（记 `web/deepseek-search-llm-request` 事件），且 **端点优先取 `web-search-deepseek.baseURL` / `$DEEPSEEK_SEARCH_BASE_URL` / 官方地址，不跟随模型网关地址**；单次 `web_search` 默认 10 个查询、10 个来源 | **极易踩坑**：如果 DeepSeek 模型指向自定义网关，默认会把网关密钥发往官方搜索端点导致失败；需在菜单选 DeepSeek Search API、设置 `web.searchProvider: deepseek-search-api`，或配 `web-search-deepseek.baseURL`；[web-search-deepseek-model-default](../../docs/upgrade-guide/v0.2.2-rc.4/web-search-deepseek-model-default/guide.zh.md) · [web-search-defaults](../../docs/upgrade-guide/v0.2.1-rc.3/web-search-defaults/guide.zh.md) |
| **`web_fetch` 允许访问私有目标** | HTTP 抓取不再默认拦截内网/私有目标，`HttpFetchProvider` 不再接受地址解析器参数 | 实现了自定义 `HttpFetchProvider` 或依赖内网拦截的安全测试需调整；[web-fetch-private-destinations](../../docs/upgrade-guide/v0.2.1-rc.2/web-fetch-private-destinations/guide.zh.md) |
| **`WebServer` 渲染 index 传入 `Peer`** | 渲染 index 须传入页面所属 `Peer`，`webserver/index-inject` 事件载荷也同步带上该 `Peer` | 监听 `webserver/index-inject` 或直接调用渲染的插件需适配；[webserver-index-peer](../../docs/upgrade-guide/v0.2.1-rc.2/webserver-index-peer/guide.zh.md) |

---

## 2. Office 文档转换与技能

- **`@deepseek-ai/dsh-office-to-pdf` 删除，由 `@deepseek-ai/dsh-office-kit` 取代**（[office-kit-package](../../docs/upgrade-guide/v0.2.2-alpha.3/office-kit-package/guide.zh.md)）：
  - `cordis.yml` 行 `id: office-to-pdf` → `id: office-kit`，`name: '@deepseek-ai/dsh-office-kit'`。
  - `ctx.officeToPdf` → `ctx.officeKit`；Remote 方法 `officeToPdf/render`、`officeToPdf/generation` → `officeKit/render`、`officeKit/generation`。
  - 所有 `OfficeToPdf*` 导出符号全部改名为 `OfficeKit*`。
  - 缺少 LibreOffice Kit 时**不再加载失败**，改为正常注册并在转换时抛 `OfficeKitError`（`code: 'unavailable'`）。
- **Office 技能改为工具 + 内置资产**（[office-operation-tools](../../docs/upgrade-guide/v0.2.2-alpha.3/office-operation-tools/guide.zh.md) · [office-skill-resources](../../docs/upgrade-guide/v0.2.2-alpha.3/office-skill-resources/guide.zh.md)）：
  - 删除 `office-render`、`office-recalculate`、`office-export-pdf` 三个技能，改为由 `skill-office` 激活 `@deepseek-ai/dsh-tool-office` 工具；删除 `skill-office` 的 `node`/`cli` 配置键、两个 Office CLI 环境变量以及 `DSH_BUNDLED_OFFICE_SKILLS`。

---

## 3. Schedule 定时任务

- **模型工具与 API 全面重写**（[schedule-agent-tools](../../docs/upgrade-guide/v0.2.2-alpha.2/schedule-agent-tools/guide.zh.md) · [schedule-remote-host-tasks](../../docs/upgrade-guide/v0.2.2-alpha.2/schedule-remote-host-tasks/guide.zh.md)）：
  - 移除 `schedule_update`、`schedule_delete` 及 `after_seconds`/`at`/`every_seconds`/`daily`/`weekly`/`cron` 参数。
  - 改为 **`schedule_create`、`schedule_list`、`schedule_view`、`schedule_edit`**，时间统一用 `rrule`（`DTSTART` + `RRULE`），投递目标统一用必填 `target`（`this_session` | `new_once` | `new`）。
  - 权限模型改为**管理宿主全部任务**（不再局限于调用方自己的 Session），且**子代理被禁止调用**（返回 `subagent_session`）。
  - TypeScript 移除了 `scheduleView` 函数及 `ScheduleView`、`ScheduleState`、`ScheduleDeliveryMode`、`Schedule*Value` / `ScheduleUpdate*` 等旧导出类型，改用 `ScheduleService.view / list / edit` 与 `ScheduleCreateRequest / ScheduleEditRequest / ScheduleViewResult / ScheduleListResult / ScheduleEditResult`。

---

## 4. DeepSeek 账号服务

- **`@deepseek-ai/dsh-deepseek-account-platform` 与 `@deepseek-ai/dsh-api-account-controller` 删除**（[account-remote-provider](../../docs/upgrade-guide/v0.2.2-rc.1/account-remote-provider/guide.zh.md) · [account-notification-fields](../../docs/upgrade-guide/v0.2.2-rc.1/account-notification-fields/guide.zh.md)）：
  - 合并为具体服务 **`@deepseek-ai/dsh-deepseek-account`**（`PlatformAccount` 改为 `DeepSeekAccount`，不可按原抽象类方式继承；`/remote`、`/typert` 导入路径同步替换）。
  - 删除 `account-controller` 依赖与配置行；不再手动调用 `installAccountTaskCancellation`；`Remote` 不再暴露内部 token/device 方法。
  - 赠金专用通知方法改为通用账号通知 API，请求改用 Harness 域名。

---

## 5. Git Worktree 与 Forge

- **Worktree 命名改变**：自动生成的 worktree 名称从 `worktree-<uuid>` 改为 `dsh-<session-based>`；归档 Session 时可自动清理干净工作树并保留分支（[generated-worktree-names](../../docs/upgrade-guide/v0.2.1-rc.3/generated-worktree-names/guide.zh.md) · [archive-worktrees](../../docs/upgrade-guide/v0.2.2-rc.1/archive-worktrees/guide.zh.md)）。
- **Forge API 收紧**：`ForgeProvider.diff` 与 `ctx.forge.diff` **必须传入 head 提交**；`ChangeRequestSnapshot` 新增必填概览与 `threadsTruncated`；`ChangeRequestCheck` 新增必填 `rerun`；`ForgeFailure` 新增 `stale` / `unsupported` / `unknown` 错误码（[forge-pinned-diff](../../docs/upgrade-guide/v0.2.2-rc.1/forge-pinned-diff/guide.zh.md) · [forge-change-request-overview](../../docs/upgrade-guide/v0.2.2-rc.1/forge-change-request-overview/guide.zh.md) · [forge-review-reads](../../docs/upgrade-guide/v0.2.2-rc.1/forge-review-reads/guide.zh.md) · [forge-git-permissions](../../docs/upgrade-guide/v0.2.2-alpha.2/forge-git-permissions/guide.zh.md)）。
- **插件页入口合并**：独立的 Git 工作树开关合入 Forge 变更请求卡片（[forge-worktree-entry](../../docs/upgrade-guide/v0.2.2-alpha.2/forge-worktree-entry/guide.zh.md)）。

---

## 6. Computer Use（CUA）

如果你的插件扩展 CUA 驱动或调用 CUA 工具，变化密集：
- **相对坐标区间收缩**：接受 `0~999` 整数，**拒绝原端点 `1000`**（[cua-relative-coordinates](../../docs/upgrade-guide/v0.2.1-rc.2/cua-relative-coordinates/guide.zh.md)）。
- **默认 PTC 作用域**：独立原生 CUA 组合需显式选择全局工具注册（[cua-preset-scope](../../docs/upgrade-guide/v0.2.1-rc.2/cua-preset-scope/guide.zh.md)）。
- **应用授权存储迁移**：从 profile 配置迁到按 profile 隔离的持久存储（[cua-consent-storage](../../docs/upgrade-guide/v0.2.1-rc.2/cua-consent-storage/guide.zh.md)）。
- **macOS Helper 身份与 Bundle ID 授权**：Helper 拥有独立 Bundle ID（源码开发版也是独立 ID），终端授权不再适用；macOS 应用授权改为按区分大小写的 Bundle ID（或无 Bundle ID 时的可执行路径）共享许可，旧签名/路径授权及 `allowedApps` 导入记录需重新批准；`mouseMove` 悬停默认要求 AX 备用界面，否则返回 `HOVER_UNAVAILABLE`；原生应用/窗口 API 改用显式窗口与字符串元素 ID（[cua-bundle-id-consent](../../docs/upgrade-guide/v0.2.1-rc.3/cua-bundle-id-consent/guide.zh.md) · [computer-use-helper-permissions](../../docs/upgrade-guide/v0.2.1-rc.3/computer-use-helper-permissions/guide.zh.md) · [cua-source-dev-helper](../../docs/upgrade-guide/v0.2.2-alpha.2/cua-source-dev-helper/guide.zh.md) · [cua-hover-ax-only](../../docs/upgrade-guide/v0.2.2-rc.1/cua-hover-ax-only/guide.zh.md) · [cua-native-platform](../../docs/upgrade-guide/v0.2.2-rc.1/cua-native-platform/guide.zh.md) · [cua-ax-read-limits](../../docs/upgrade-guide/v0.2.2-rc.1/cua-ax-read-limits/guide.zh.md)）。

---

## 7. Terminal、Sandbox、Auto Review、SDK / Headless

1. **Terminal**：
   - `TerminalBackendCleanupError` 改继承 `TerminalError`（带 `CLEANUP_FAILED`），不再继承 `AggregateError`（[terminal-backend-cleanup-error](../../docs/upgrade-guide/v0.2.2-rc.1/terminal-backend-cleanup-error/guide.zh.md)）。
   - 持久终端开关移出插件页（仍在 profile 配置可用）；实验终端 bundle 改为在 Web 侧栏打开，配置行用 `optional-terminal-panel` 替换 `optional-terminal-bash` / `optional-terminal-pwsh`（[persistent-terminal-controls](../../docs/upgrade-guide/v0.2.1-rc.2/persistent-terminal-controls/guide.zh.md) · [terminal-bundle-sidebar-backend](../../docs/upgrade-guide/v0.2.2-rc.1/terminal-bundle-sidebar-backend/guide.zh.md)）。
2. **Sandbox**：`@deepseek-ai/dsh-sandbox` **移除了 `SandboxUnsupportedPolicyError` 导出**（[sandbox-unsupported-policy-error](../../docs/upgrade-guide/v0.2.1-rc.4/sandbox-unsupported-policy-error/guide.zh.md)）。
3. **Auto Review**：跨输入与历史识别 `user-source` 指令；应用关闭时保留权限预设（[auto-review-user-sources](../../docs/upgrade-guide/v0.2.1-rc.2/auto-review-user-sources/guide.zh.md) · [auto-review-shutdown](../../docs/upgrade-guide/v0.2.1-rc.2/auto-review-shutdown/guide.zh.md)）。
4. **SDK / Headless / Desktop**：
   - `sdk-minimal` 在持久化检查点失败时会直接停止模型与工具调度（[sdk-minimal-checkpoints](../../docs/upgrade-guide/v0.2.1-rc.2/sdk-minimal-checkpoints/guide.zh.md)）。
   - `sdk` profile 现已内置桌面工具与上下文（`present`、`ask_user_question`、`tool-schedule`、`file-reference-local`、`deliverable-file-references`、`time-context`），需按新协议回答 `onUserQuestion`/`on_user_question` 或在自定义组合禁用不需要的项（[sdk-desktop-context](../../docs/upgrade-guide/v0.2.1-rc.2/sdk-desktop-context/guide.zh.md)）。
   - `sdk.run` 开始识别原生 `/命令`（[sdk-run-commands](../../docs/upgrade-guide/v0.2.2-alpha.2/sdk-run-commands/guide.zh.md)）。
   - `headless` 组合如果禁用了命令行提供方，必须显式提供沙箱策略配置（[headless-policy-composition](../../docs/upgrade-guide/v0.2.1-rc.2/headless-policy-composition/guide.zh.md)）。
   - Desktop 正式更新渠道由 `latest` 更名为 `stable`（[desktop-stable-channel](../../docs/upgrade-guide/v0.2.2-alpha.2/desktop-stable-channel/guide.zh.md)）。

---

## 下游 Agent 必读源码与参考索引

- **各领域包参考与子系统文档**：
  - Web Search & Server：[子系统 web.zh.md](../../docs/subsystems/web.zh.md) · [子系统 web-server.zh.md](../../docs/subsystems/web-server.zh.md)
  - Office：[packages/document/office-kit/README.zh.md](../../packages/document/office-kit/README.zh.md) · [子系统 office-kit.zh.md](../../docs/subsystems/office-kit.zh.md)
  - Schedule：[packages/schedule/schedule/README.zh.md](../../packages/schedule/schedule/README.zh.md) · [子系统 schedule.zh.md](../../docs/subsystems/schedule.zh.md)
  - Account：[packages/account/deepseek-account/README.zh.md](../../packages/account/deepseek-account/README.zh.md)（0.3.0 迁入 account/） · [子系统 credentials.zh.md](../../docs/subsystems/credentials.zh.md)
  - Forge & Worktrees：[子系统 forge.zh.md](../../docs/subsystems/forge.zh.md) · [子系统 worktrees.zh.md](../../docs/subsystems/worktrees.zh.md)
  - CUA / Terminal / Sandbox：[子系统 computer-use.zh.md](../../docs/subsystems/computer-use.zh.md) · [子系统 terminal.zh.md](../../docs/subsystems/terminal.zh.md) · [子系统 sandbox.zh.md](../../docs/subsystems/sandbox.zh.md)
