# 04 · 领域包变更

这一章按领域汇总：账号与认证、连接器、IM、Computer Use、Forge、Schedule/LiveShare、Desktop、Workspace、以及一批 MCP/技能/提醒类新包。

---

## 1. 账号与认证（新增 `account/` 组）

- **新增 `@deepseek-ai/dsh-deepseek-auth`**：DeepSeek 模型路由与 web provider 现在**需要这个插件**才能认证。同时移除旧凭证助手：`llm-deepseek` 的 credential helpers、`dsh-llm` 的 API key 检查、路由插件的 `config` 导出、account Agent inspection（`docs/upgrade-guide/v0.2.2-rc.3/deepseek-request-auth/guide.md`）。
  - **服务**：`ctx.deepseekAuth`（新 service），`ctx.credentials` / `ctx.deepseekAccount` 也在（角色与实现有变）。
- **`dsh-deepseek-account` 迁入 `packages/account/deepseek-account`**（0.2.2 在 `credentials/`）；另有 `packages/llm/llm-deepseek-account` 仍在 `llm/`。`packages/api/` 没有 `account-controller`（0.2.1→0.2.2 已删），本轮未恢复。
- **`dsh-deepseek-chat-import` 迁入 `packages/account/deepseek-chat-import`**，并且**不再是可选 bundle**：Web 组合内置该行，入口改到 Settings → General（`docs/upgrade-guide/v0.2.3-alpha.4/deepseek-chat-import-bundle-retired/guide.md`）。
- **迁移**：用 DeepSeek 路由/搜索 provider 的 profile 必须挂 `dsh-deepseek-auth`；从旧 credential helper import 的代码改写；把 `deepseek-chat-import` 从 `OPTIONAL_BUNDLES` 启用的写法删掉。
- **注入/导出细节**：`dsh-llm-deepseek-account`、`dsh-llm-deepseek-api-key`、`dsh-web-deepseek-api`、`dsh-web-search-deepseek` 都新增注入 `deepseekAuth`（缺它时插件停在 pending）；`dsh-llm` 的 `ApiKeyCheck/ApiKeyRejection/assertUsableApiKey/normalizeApiKey` 与 `dsh-llm-deepseek*` 的一批 credential helper 导出删除；`ctx.deepseekAccount.resolveToken/rejectToken` 删除，改用 `ctx.deepseekAccount.resolveRequestCredential(url)`（Host-only）或由 `ctx.deepseekAuth` 在请求时取凭证。`deepseek-chat-import` 成为 Web 组合默认行，归档由 `archive(bytes)` 改为 `archiveFd`、新增 `stagingDirectory`。

---

## 2. 连接器与 IM（新增 `connector/` 组 + `vendor/im/`）

- **新包（`packages/connector/`）**：`dsh-dingtalk`、`dsh-feishu`、`dsh-linear`、`dsh-notion`、`dsh-tencent-docs`、`dsh-tencent-meeting`、`dsh-wecom`、`dsh-upstream-skills`、`dsh-cli-account`。
- **新服务**：`ctx.connectors`、`ctx.connectorAccounts`、`ctx.cliAccounts`、`ctx.upstreamSkills`；客户端 `ui-connectors`、`ui-connector-account`。
- **IM 族**：`dsh-im`、`dsh-im-bundle`、`dsh-im-connector`、`dsh-im-connector-lark`、`dsh-im-connector-qq`、`dsh-im-session-commands`、`dsh-im-telegram-store`；服务 `ctx.im`、`ctx.imConnector`、`ctx.imConnectorController`；客户端 `ui-im-connector`。
  - IM 持久化：新增 `2026-10-28-im-message-source` persistence ack（IM 消息来源字段）；IM 有自己的持久化存储（`im-telegram-store`）。
- **`vendor/im/` 进入 workspace**：IM 依赖的 vendored 包是 workspace 成员。
- **迁移**：使用连接器/IM 的插件按 `ctx.connectors`/`ctx.im` 的服务形状写；`bundle-row-package-selection`（见 01 §5）会影响你替换官方连接器行的方式。连接器账号走 `ctx.connectorAccounts`/`ctx.cliAccounts`。

---

## 3. Computer Use（CUA）

- **转正**：`packages/computer-use/` 现有 `cua`、`cua-macos`（原 `experimental-cua-macos`）、`cua-mcp`、`cua-animations`、`cua-windows`、`app-cast`、`computer-use`。**experimental 下不再有 `cua` / `cua-macos` / `cua-bundle`**。
- **`cua-bundle` 退役**（`docs/upgrade-guide/v0.3.0-rc.1/cua-bundle-retired/guide.md`）：CUA 从可选 bundle 变成**内置 profile 设置**。
- **系统输入默认关**（`docs/upgrade-guide/v0.2.3-alpha.3/cua-system-input-default/guide.md`）：profile 必须显式 opt in 才会请求系统鼠标/键盘输入。
- **其它 CUA 行为变更**（均有指南）：`cua-macos-show`（show 区分显示应用与恢复窗口）、`cua-windows-partial-observations`（子树消失时返回带标记的部分树）、`cua-application-authorization`、`cua-macos-other-spaces`、`cua-macos-window-obscured`、`cua-macos-window-watches`、`cua-windows-user-active`、`macos-cua-foreground-input`、`app-cast-frame-rate`（默认 30 → 15）、`windows-cua-identities`（AUMID 共享同意）、`cua-activity-helper`、`cua-held-inputs`、`cua-system-input`、`cua-native-cleanup`（旧 native 构建产物会阻塞 `make clean`）。
- **迁移**：profile 里 `cua-bundle` 的引用删掉；`cua-*` 的旧 experimental 包名换新；依赖 system 输入的补 opt in。
- **自动迁移**：加载 profile 时会把选中的 `@deepseek-ai/dsh-cua-bundle` 转为 `ui-cua.enabled` 设置并改写 `package.json`（未选中则只移除依赖、不启用 CUA）；旧 patch 改由 `@deepseek-ai/dsh-web-app/cua.patch.yml` 提供。`dsh-experimental-cua-macos` 改名 `dsh-cua-macos`；CUA 包迁入 `packages/computer-use/`；`cua-*/types` 删除 `CuaAxOptions`/`CuaFoundAppInfo`/`CuaObservationOptions`/`CuaObservationSink`/`CuaScreenshot`。

---

## 4. Forge（GitHub / GitLab）

- `dsh-forge-gitlab` 新包（`packages/experimental/forge-gitlab`）；`ctx.forge`、`ctx.forgePanel`、`ctx.forgeSession` 仍在。
- 破坏项：`forgePanel.diffBases` 与 `localCommits` 在 Session 之后接 `head` 参数（`docs/upgrade-guide/v0.2.3-alpha.2/forge-local-changes-head/guide.md`）；`reviewLists` 取 repository 的 host，`ForgeReviewHost` 新增必需 `signIn`（`docs/upgrade-guide/v0.2.3-alpha.2/forge-review-lists-host-scope/guide.md`）；`ChangeRequestSummary` 删 `closingIssues`/`closingIssuesTruncated`（`docs/upgrade-guide/v0.2.3-alpha.2/forge-viewer-list-rows/guide.md`）；`ForgeFailure.code` 新增 `tool-missing`（`gh`/`glab` 找不到时），穷尽 switch 不再编译（`docs/upgrade-guide/v0.2.3-alpha.4/forge-tool-missing-failure/guide.md`）；`ForgeViewerQuery` 要求 `state`/`order`/`author`，`ChangeRequestSummary` 要求 `state`/`createdAt`（`docs/upgrade-guide/v0.2.3-alpha.4/forge-viewer-list-queries/guide.md`）；`ForgeFailure.code` 加 `rate-limited`（`docs/upgrade-guide/v0.2.2-rc.4/forge-rate-limited-failure/guide.md`）。
- `forge-session` 不再自己认 `gh` 命令，由 forge provider 注册绑定 change request 的命令；现有 `forgeChangeRequests` checkpoint 会折叠一次（`docs/upgrade-guide/v0.2.2-rc.3/forge-command-rules/guide.md`）；`ForgeProvider` 必须列 `hosts` 且自报名字、`ForgeReadiness` 带登录命令、`ForgeReviewData` 列可提交的评审决定（`docs/upgrade-guide/v0.2.2-rc.3/forge-provider-hosts/guide.md`）。
- **服务签名**：`ctx.forge.register` 返回 registration handle；`readiness` 只要求 repository 的 `forge`/`host`；`watch/refresh`、`forgeSession.watch` 新增 options；`forgePanel.*` 多个方法改为 `SessionId`/`head`/`fresh`/`name`/`fetch` 参数；`ForgeFailure.code` 新增 `rate-limited`/`tool-missing`，`ForgeReadiness.state` 新增 `tool-missing`；`ForgeViewerQuery` 必填 `state/order/author`，`ChangeRequestSummary` 必填 `state/createdAt` 并删除 `closingIssues*`。

---

## 5. Schedule / LiveShare / 其它可选能力

- Schedule：`ctx.schedule`、`tool-schedule` 仍在（Layout 无破坏性改动）；`schedule-release` 相关见 `plan`？无。
- LiveShare：`liveshare-plugin-offer-waits-for-bundles`（等到 plugin manager 报告 bundle 后才 offer 插件方法，且绝不 offer 核心 profile bundle 的组件）（`docs/upgrade-guide/v0.2.3-alpha.3/liveshare-plugin-offer-waits-for-bundles/guide.md`）。
- `dsh-personalized-recommendations` bundle 退役；推荐卡片并入 Web 组合（`docs/upgrade-guide/v0.2.2-rc.5/personalized-recommendations-bundle-retired/guide.md`）。
- `dsh-experimental-ptc-runtime-python` 删除（见 01/02）。
- 新 `dsh-client-ui-sidechat`（`ctx.sidechat`）、`dsh-read-aloud` / `dsh-read-aloud-bundle` / `dsh-text-to-speech*` / `dsh-speech-to-text-deepseek`（`ctx.readAloud`、`ctx.textToSpeech`）。
- `dsh-latest-reminder`、`dsh-timeline`、`dsh-shared-texture`（+ `dsh-frame-forwarding`、`dsh-office-frame-forwarding-bundle`）、`dsh-llm-mock`、`dsh-mcp-account`（`ctx.mcpAccounts`）、`dsh-sandbox-policy-git`、`dsh-sdk-preset`。
- `dsh-util-bwrap`、`dsh-util-file-operations`、`dsh-util-text-search` 是 `util/` 拆分出的工具包。

---

## 6. Desktop 与窗口/文件功能

- **Desktop 通道收敛**（`docs/upgrade-guide/v0.2.3-alpha.2/desktop-channel-convergence/guide.md`）：升级时把无版本 `settings.json` 迁到版本 1；无版本 nightly 偏好重置为 stable 并把 Update channel 隐藏直到解锁；打包与发布工作流默认 stable + 显式 channel 勾选。
- **Desktop 三通道**（`docs/upgrade-guide/v0.2.3-alpha.3/desktop-three-channels/guide.md`）：Development 单独暴露；Nightly 隐藏；网站安装器只给 Stable。
- **Desktop 文件操作**见 03 §7（`desktopFiles` Remote、`nativeOpen` 移到 workspace-files）。
- **Windows CUA 身份**：共享应用同意按 AUMID / 可执行路径聚合（见 §3）。
- 桌面 `ppkg` 打包：新增 `package:desktop:linux:x64` / `:local` 脚本（根 `package.json`）。

---

## 7. Workspace 与 Worktree

- `workspace-write` 边界跟随 Session 的工作目录而不是原项目，worktree 里的 Session 不能再写原项目（`docs/upgrade-guide/v0.2.2-rc.4/workspace-write-boundary-follows-root/guide.md`）。
- archive worktree 清理规则（`docs/upgrade-guide/v0.2.2-rc.5/archive-worktrees-without-sandbox-policy/guide.md`）。
- `workspace-root` 改名为 exec-host 的一部分（见 02 §8）。
- `create_worktree` 模型工具删除，`enter_worktree` 兼做（`docs/upgrade-guide/v0.2.2-rc.3/create-worktree-tool-merged/guide.md`）。

---

## 8. MCP、技能与提醒

- MCP 新包：`dsh-mcp-account`（`ctx.mcpAccounts`）；`dsh-mcp-manager` 仍在。`ctx.mcpClientHost` 新服务。
- `dsh-upstream-skills`：base bundle 新行；若组合里 `skill` 行被 disable 会出现 boot 警告（`docs/upgrade-guide/v0.2.2-rc.3/upstream-skills-base-row/guide.md`）。
- Office 技能：`office-docx`、`office-pptx`、`office-xlsx` 删除，合并为单一 `office` 技能；`tool-office` 默认只在 `office` 上激活（`docs/upgrade-guide/v0.2.2-rc.5/office-single-skill/guide.md`）。
- `dsh-latest-reminder` 是新的最新版本提醒来源（`2026-11-25-latest-reminder-source` persistence ack）。
- **Action Cards**：`propose_action` 工具删除，卡片来自回答里的 `action-card` block；`ActionCardKind` 去 `skill`/`invitation`；`cardId` 替代 `callId`；`ActionCardError` 删除；`action-cards` 配置只剩 `enabled`（`queuedMessageLimit` 被忽略）；新提案不再把旧卡片标为 `replaced`（`independent-action-cards`）。Web/SDK 默认挂载相关六行。
- **Message Feedback**：`feedback/committed` 删除，冷读/冷写删除；`list/put/delete` 先解析 live Session，`list` 会 resume；需要 `sessionProjections`，冷会话还需要 session controller；`MessageFeedbackSessionNotFound` 删除。
- **Plan / User Questions**：`plan:policy` 进入后保留，`plan:status` 增量变化；`exit_plan_mode` 改用 `PlanModeError` 码（`PLAN_NOT_ACTIVE`/`PLAN_STATE_UNAVAILABLE`/`PLAN_REVIEW_INTERRUPTED`），计划缺 `#` 标题先抛 `ToolArgsError`；`AskUserQuestionIntent` 的 approval `always` 改 `remember: { approve, reject }`，answerer 非 HarnessError 变 `PROVIDER_ERROR`。
- **Agent Team**：任务只能 pending 且依赖完成后 claim，否则 `TEAM_TASK_BLOCKED`；投影损坏 `TEAM_STATE_CORRUPT`；写范围重叠仅警告；工具改用 `AgentToolRegistry`。
- **MCP**：`dsh-mcp-client` 删除 `ReconnectSchema`/`SERVER_NAME_PATTERN`/`assertTemplateSyntax`/`connectionStatusOf`/`probeServer`/`resolveReconnectPolicy` 等导出；新增 `toolLoading: 'eager'|'on-demand'`（默认 eager）、`catalogDescriptionMaxLength`、OAuth 配置及 `ctx.mcpAccounts`/`mcp-account` 行；SDK 不挂 `mcp-account`，OAuth 只用已保存授权；`mcp-manager` 的 OAuth/凭据需要 credentials 注入。
- **Office/附件**：`office_*`→`document_*`（含 `document_render` 的 `renderer` 参数）；`office-kit` 新增 `renderers`（office 默认 `['libreoffice']`，PDF 默认 `['poppler','libreoffice']`）和 `poppler` 配置；`ImageRequestTarget` 改 `maxImageBytes` + `imageTargetBytes`，DeepSeek `imageMaxBytes` 改名 `imageTargetBytes`（`pi-image-resize-defaults`）。
- **Worktree**：`create_worktree` 并入 `enter_worktree`/`exit_worktree`；`ctx.worktrees.cleanupOf`/`forgePanel.worktreeCleanup` 接收 `SessionId`；`restore` 的 `onPhase` 不再收到 `fetch`；归档清理不再使用创建者 sandbox 策略。
- **Skill**：新增 `SkillError`（`SKILL_INVALID_DEFINITION/SKILL_NOT_FOUND/SKILL_NOT_MODEL_INVOCABLE/SKILL_READ_FAILED`）、`SkillLookupOptions.host`、`SkillResourceBase` 的 `host`；`tool-skill` 新增 `excludedSkills`，catalog 不再因工具被限制而清空，远程 host 查询不缓存。

---

## 9. 测试资产与新门禁（仓库级，非运行时）

- DSH 仓新增 `verify-*` 门禁：`verify-empty-catch`、`verify-typed-errors`、`verify-css-selectors`、`verify-theme-attributes`、`verify-cordis-root`、`verify-no-nested-ternary`、`verify-no-new-deprecated-api-uses`、`verify-compiler-parity`、`verify-typescript-compiler`、`verify-exec-host-functions`、`verify-client-package-consumer-types`、`verify-doc-ownership`；`run-gates` 新增 `ci-build`、`ci-coverage-shard`、`ci-bench-prebuilt`、`ci-consumers-prebuilt`、`ci-web-snapshot-prebuilt`。
- 如果插件仓库仿照 DSH 的门禁体系（`.agents/skills/dsh-*` 模板），按需同步这些名字；**不影响插件运行时**。
