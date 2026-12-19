# 插件货架：逐组图鉴

> [!IMPORTANT]
> harness 包含数百个包，按功能域分组在 `packages/` 下。**不要手动翻 README，优先使用本表定位包及其依赖形态。**

## 新人最高频插件

| 包 | 场景 |
|---|---|
| `tool-bash` / `tool-fs` | 基础执行与 IO |
| `tool-web` | 搜索与抓取 |
| `tool-subagent` | 委派子代理 |
| `compaction-basic` | 历史记录压缩 |

## 目录结构图鉴 (Watchpoints)

*   **core/**: 产品 API 主干——包含 `core/session`（`SessionEvent` 定义与纯函数）、`core/session-store`（`ctx.sessions`）、`core/session-data`（`ctx.sessionData`）、`agent`、`agent-loop`、`tools`（及 `tool-registry-{native,ptc}`）、`system-prompt`、`scope` 等（`docs/architecture.md`、`packages/core/README.md`）。
*   **session/**（与独立 `session-query/`、`typert/` 一级域）: 持久会话数据面——持久化 seam 与后端（`session-persistence-jsonl`、`session-persistence-sqlite`）、相邻格式解码/迁移（`session-format*`）、`session-checkpoint-policy`、投影（`session-projection*`、`session-stats`、`session-turn-outline`）、`working-directory`、标题（`session-title*`）、跨会话消息（`tool-session-control`）与遥测（`session-telemetry*`）（`packages/session/README.md`；另 `session-auto-resume` 为实验可选包）。
*   **api/**: Web BFF 控制层。
*   **llm/**: 模型适配与重试机制。
*   **shell / subprocess / ssh / terminal / ptc-runtime / sandbox**: 命令执行、SSH、终端、PTC 运行时与沙箱（分布在这些一级域目录中）。
*   **computer-use/**: 原生桌面控制族（`computer-use` 注册表 `ctx.computerUse`、`cua` 授权与对象 API `ctx.cuaAccess`、`cua-macos`、`cua-windows`、独立 MCP 入口 `cua-mcp`、窗口预览 `app-cast`、操作动效 `cua-animations`）。
*   **subagent/**: 委派编排。
*   **team/**: 团队协作与共享任务（`agent-team`、`tool-agent-team`）。
*   **account/**: DeepSeek 账号族（浏览器登录、账号授权、请求认证 `ctx.deepseekAuth`、官网对话导入）。
*   **connector/**: 第三方服务连接器插件（`feishu`、`wecom`、`dingtalk`、`tencent-meeting`、`notion`、`tencent-docs`、`linear`）与共享的 `cli-account`（`ctx.cliAccounts`）/ `upstream-skills`（`ctx.upstreamSkills`）服务。
*   **shared-texture/**: 共享纹理 seam（Host `ctx.sharedTexture` 抽象服务、Client 渲染桥与共享类型）。
*   **host/**: WebServer 与静态资源服务。
*   **client/**: 浏览器端 UI 与插件。

*   **[Watchpoint] 依赖链**：若某插件未按预期加载，检查是否缺少其所在 `bundle` 的挂载，或 `Config` 配置字段不匹配。

## 组装与可见性说明

*   **到货档位**：
    *   `base`：随 `dsh-base` 出货且默认开启。
    *   `opt`：随 bundle 出货但默认关闭。
    *   `—`：按需手动安装 (`dsh plugin add`)。
*   **形态定义**：
    *   **Def**：服务定义 (`ctx` 接口)。
    *   **Impl**：Seam 实现。
    *   **Tool**：模型可见的工具注册。

## 查找与验证

> [!TIP]
> 每次代码同步后，应通过分组清点验证 `inventory` 的完整性，确保新增包未被遗漏。

| 路径 | 角色 |
|---|---|
| `packages/<group>/<pkg>/package.json` | 事实来源 |
| `docs/tool-catalog.md` | 工具能力映射 |
| [`harness-idea/claims.json`](../../harness-idea/claims.json) | 包数、服务数与工具包指标 |
| [`catalog.json`](../../catalog.json) | 语料页面覆盖与核验状态 |

> [!NOTE]
> 分组定义遵循 `packages/README.md`。若需开发新插件，先检查是否已存在类似的 `Service Definition`。
