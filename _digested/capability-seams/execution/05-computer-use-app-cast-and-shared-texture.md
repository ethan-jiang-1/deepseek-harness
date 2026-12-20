# Computer Use、App Cast 与 Desktop Shared Texture

> **架构师视角**：桌面自动化与命令行执行有着截然不同的故障面——应用句柄、无障碍树（AX/UIA）快照、窗口几何映射、焦点抢占、用户实时输入与系统级键鼠权限全部是**有状态且不可回滚**的外部事实。DSH 不把 Computer Use 暴露为一组无状态的一次性点击工具，而是将其拆为**独占能力缝（`ctx.computerUse`）+ 共享授权与执行内核（`dsh-cua`）+ 原生平台 Helper（macOS Swift / Windows .NET）+ 隔离持久 PTC 运行时（`cua_run_code`）**；同时把人眼可见的实时预览与指针动画解耦到独立的 **App Cast + Shared Texture GPU 直传链路**，做到连续视频帧零 JS 像素拷贝、零模型 Token 消耗、零 KV Cache 扰动。

源码核验入口：`docs/subsystems/computer-use.md`、`docs/subsystems/shared-texture.md`、`packages/bundle/web-app/cua.patch.yml`、`packages/computer-use/computer-use/src/index.ts`、`packages/computer-use/cua/src/index.ts`、`packages/computer-use/cua/src/config.ts`、`packages/computer-use/cua/src/tool-registration.ts`、`packages/computer-use/cua/src/runtime-group.ts`、`packages/computer-use/cua/src/access.ts`、`packages/computer-use/cua/src/application-access.ts`、`packages/computer-use/cua/src/system-input.ts`、`packages/computer-use/cua-macos/README.md`、`packages/computer-use/cua-windows/README.md`、`packages/computer-use/app-cast/src/index.ts`、`packages/computer-use/cua-animations/src/index.ts`、`packages/shared-texture/shared-texture/src/index.ts`、`packages/shared-texture/frame-forwarding/README.md`。

![Computer Use、App Cast 与 Desktop Shared Texture 端到端管线](./figures/cua-app-cast-pipeline.svg)

## 为什么是「能力缝 + 隔离持久 PTC」，而不是一次性裸工具

### 架构分层与默认启用闸门（Watchpoint W1）

在桌面场景下，一次任务往往要连续完成「枚举应用 → 选择目标进程 → 读取并过滤上千节点的无障碍树 → 截屏定位 → 操作控件 → 再次验证状态」。如果把这些步骤做成扁平的单步工具调用，每棵完整 AX 树与每张截图都会灌进模型历史，既迅速烧光上下文窗口，又迫使模型在调用间反复重新发现窗口句柄与快照 ID。

DSH 因此采取四层组合（`packages/bundle/web-app/cua.patch.yml`）：

1. **配置开关与偏好层（`ui-cua`，`@deepseek-ai/dsh-cua`）**：仅在 `darwin` 与 `win32` 平台挂载；提供四个 `Volatile<boolean>` 字段——`enabled`（默认 `true`）、`blockSystemInput`（默认 `true`）、`blockPreview`（默认 `false`）、`blockAnimations`（默认 `false`）。`apply()` 在 `ctx.reflect` 上条件提供 `ctx.cuaEnabled`，并发布 `cuaInputPreference`、`cuaPreviewPreference`、`cuaAnimationPreference`，改动某一偏好不会误重载其他偏好的消费者。
2. **条件子组层（`cua-runtime`，`@deepseek-ai/dsh-cua/runtime-group`）**：`ComputerUseGroup` 监听 `ctx.cuaEnabled`。当 `enabled` 关断时，只过滤掉声明 `inject: [cuaEnabled]` 的行（`cua-provider-registry`、`cua-macos`、`cua-windows`、`frame-forwarding`、`app-cast`、`cua-animations`），立即撤回模型工具并保留已持久化的应用授权记录；而独立帧消费者若移除了 `frame-forwarding` 的 `cuaEnabled` 依赖，仍可继续使用帧转发。
3. **独占槽位缝（`ctx.computerUse`，`@deepseek-ai/dsh-computer-use`）**：`ComputerUseRegistry` 仅维护一个互斥的命名 provider 槽，拒绝第二个 provider 注册（哪怕同名），且要求 provider 在释放槽位前先停工具并排干在途工作。该服务刻意不定义通用桌面动作方法或模型可控选择器，避免不同桌面驱动的语义被强行压平。
4. **原生平台执行层与内置技能**：`@deepseek-ai/dsh-cua-macos`（Swift 6 + AppKit/Accessibility/CoreGraphics/ScreenCaptureKit，独立签名应用 `DSH Computer Use.app` / 源码态 `DSH Computer Use Dev.app`）与 `@deepseek-ai/dsh-cua-windows`（.NET 10 + UI Automation，共享 kill-on-close Job 进程 `dsh-cua-windows.exe`）各自调用 `installCua()` 接入共享策略与工具注册；当 `ctx.skills` 存在且 `offerSkill` 为 `true`（默认）时，向技能目录注册内置 `computer-use` 技能（项目级同名技能优先于内置技能，内置技能优先于用户/自定义目录层；且注册在独立于 `blockSystemInput` 热重载的作用域之外，切换系统输入偏好时不反复注销技能）。

### 双模工具注册与隔离持久 PTC 运行时（Watchpoint W3）

`installCuaTools()`（`packages/computer-use/cua/src/tool-registration.ts`）按每个 Agent 的预设动态同步工具形态，使非 PTC 预设也能直接享有保留对象的 TypeScript REPL 体验：

| `agentPreset` 配置与 Agent 形态 | 暴露给模型的工具 | 运行时与对象形态 | 说明 |
|---|---|---|---|
| `agentPreset: 'ptc'`（默认）且 Agent 命中 `ptc` 预设 | 原始 `cua` + 桥接初始化提示词 | 复用 profile 共享 `ctx.ptcRuntime` | 经 `connectCua(() => tools.cua)` 建桥；持久 PTC 保留对象，按次 PTC 每次重建 |
| `agentPreset: 'ptc'` 且 Agent 为其他预设（Standard / Creator / Minimal）或无预设（SDK / headless / ACP） | `cua_run_code`（私有 `PtcToolRegistry`） | `base.isolate('ptcRuntime')` 独占的 `NodePtcRuntime` | 固定 `executionMode: 'persistent-in-memory'`、`scriptPersistence: false`，禁止 `disableNodeApi`；初始化器预装 `globalThis.cua`，程序内 `tools` 仅绑定私有 `cua`（不进入模型直调列表）；用 `inspect(...values)` 显式筛选输出与截图 |
| `chat` 内置预设 | 无 CUA 工具 | 不暴露 | `chat` 预设白名单仅放行 `web_search` 与 `web_fetch` |
| `agentPreset: false` | 全局注册原始 `cua` | 不创建私有 CUA 运行时 | 供不挂 preset registry 但使用 PTC 根注册表的定制 Host 使用 |

私有运行时存在期间，provider 向 Host 发布 **`ctx.cuaPrograms`** 服务：

- `release(agent)`：经私有运行时的 owner release 终止该 Agent 的程序进程、中止在途程序并调用 `releaseInputs(agent)` 释放持键，下一次 `cua_run_code` 自动拉起全新进程并重新执行 `globalThis.cua` 初始化器；**保留** Agent、应用授权记录、原生 helper 连接与目标桌面应用。
- `releaseInputs(agent)`：只释放该 Agent 追踪的按住键鼠输入，保留程序内存变量与应用授权。
- `screenshotRequestTarget(image)`：当显式配置了 `screenshotTarget: { longEdge, maxBytes }`（如无模型路由的 `cua-mcp`）时，返回固定的请求图像目标，确保外部调用方看到的像素尺寸与 provider 映射坐标系的尺寸完全一致。

> **负向边界（Computer Use 不是什么）**
> - **不支持 Linux**：原生 provider 仅覆盖 macOS 14+ 与原生 Windows（`ui-cua` 在非 `darwin`/`win32` 平台默认禁用；第三方实验性 `cua-driver` 适配器独立位于 `packages/experimental/`）。
> - **默认封闭系统级键鼠输入**：`ui-cua.blockSystemInput` 默认 `true`，此时 `useSystemInput` 从 API 说明与工具 Schema 中完全隐藏，模型即便手写该字段也会在审批与原生派发之前被拒（包括先前曾获批的会话）；若原生 provider 行显式配置了 `blockSystemInput`，则以 provider 为准并使 Web 设置页开关变为只读。
> - **不独占桌面、不可回滚、不充当 OS 沙箱**：注册单一 provider 不为单个 Session 锁定物理桌面；取消调用无法撤销桌面已收到的输入；CUA 应用同意只约束 CUA 工具链，不对持久 PTC 或独立授权的 shell 工具施加 OS 级隔离。
> - **独立 MCP stdio 形态**：面向外部 Agent 宿主（如 Codex、Claude Code）的无模型、不叠 `dsh-base` 独立 profile `dsh --profile cua-mcp` 归 runtime-profiles 专题，机制与同意转发见 [`../../runtime-profiles/08-cua-mcp.md`](../../runtime-profiles/08-cua-mcp.md)。

## 权限、审批与安全管线（Watchpoint W2）

### `ctx.cuaAccess` 与两个观测事件

`@deepseek-ai/dsh-cua` 通过 Typert Remote 服务 `ctx.cuaAccess`（`packages/computer-use/cua/src/access.ts`）向浏览器权限页与 Session 面板投影控制面，刻意把快慢不同的查询拆开避免相互阻塞：

- **独立查询与管理**：`applications()` 只读持久存储不碰原生发现、`systemStatus()` 读平台权限与 helper 进程信息（macOS 含 Accessibility/Screen Recording、helper/parent PID 与 responsible application；Windows 含锁屏/截屏可用性/提权状态）、`applicationIcons()` 单独按已存路径拉取 64px PNG 图标；`requestPermission()`、`openSettings()`、`revoke()`、`retryApproval()`、`systemInputConfiguration()`/`setSystemInputBlocked()`、`previewAvailable()`、`animationsAvailable()`、`ptcConfiguration()`/`enablePersistentPtc()` 各自职责单一。
- **实时应用活动流**：`sessionApps(sessionId, signal)` 订阅 `cua/operation-submit`（过滤命名窗口或 `launchApp` 的已授权操作，受管子代理向上汇总至根会话），在内存中维护 `running`（60 秒内活跃且操作中）/ `done`（仍持有句柄）/ `inactive`（无活跃句柄）三种状态，随 Agent 销毁清空，不落盘；`sessionAppIcon()` 单独查图标。

Host 插件通过两个精确分界的时间点事件介入 CUA 动作：

| 事件 | 派发模式 | 触发时机与载荷 | 等待与安全契约 |
|---|---|---|---|
| `cua/operation-submit` | `emit` | 应用同意放行 `appHandle` 后、提交给原生客户端时发一次；含 `sessionId`、`method`、`target`（`appId`/`appName`/`windowId?`）、`useSystemInput?` 与 `finished` Promise（`activate`/`show` 成功时携带解析出的 `windowId`） | 同步通知，不阻塞原生执行；listener 异常只记录日志 |
| `cua/operation-prepare` | `parallel` | **仅当存在 listener 时**才在请求包附带 `"prepare": true`；由原生 Helper 完成**全部前置拒绝检查**、真正动作前瞬间发回；含 `sessionId`、`method`、`windowId?` 与 `input`（`pointer` / `key` / `text`） | **只有带 `pointer` 输入的操作会等待**（上限 2 秒，且不超过请求截止前 1 秒扣除点击/拖拽耗时）；等待期间 Helper **释放全局桌面队列**不阻塞其他连接，等完后重新入队并**复检全部条件**（窗口移动/缩放报 `WINDOW_CHANGED`，用户活跃报 `USER_ACTIVE`）。键盘、松键与其他操作均不等待。注意：`typeText` 与 `paste` 会把明文文本送达所有 listener（可能含密码），只挂载可信监听者 |

### 分应用授权、连通属性组、首次提示与 30 秒超时

1. **分应用持久化授权（`CuaPermissionStore` + `ApplicationAccess`）**：
   - 决策按 profile 维度落盘至 `$DSH_HOME/storages/cua_permissions_<sha256>.json`（由 profile 文件锁串行化读写）；会话级授权按根对话 + 应用身份存储，跨 DSH 重启与关闭 Computer Use 依然有效，由同根对话下的委派子代理共享（若子代理选中根对话尚未批准的应用，直接以 `APP_APPROVAL_UNAVAILABLE` 失败并引导其通过 `send_message` 请求根 Agent 发起审批）；fork/side 对话需独立授权。
   - **身份匹配与 Windows 连通属性组（`packages/computer-use/cua/src/application-identity.ts`）**：macOS 按大小写敏感的 `macos:bundle-id:<bundleId>`（无 bundle ID 时退回规范可执行文件路径 `macos:executable-path:<path>`）的 SHA-256 精确匹配；Windows 除了授权摘要外，还收集大小写敏感的 AUMID 集合（窗口/包/可选 STA `ApplicationResolver` Shell 解析）与大小写不敏感的可执行路径集合，任一同名属性命中即合并入同一连通组，使共享 AUMID 的启动器与运行时共享同意，且在权限页点击 **Ask again** 时于单次存储事务中清空整个连通组（但匹配绝不会把会话级同意偷偷升级为永久允许）。
2. **首次使用内联提示（`confirmFirstUse`）**：
   - 在挂载了 `ui-cua` 且尚未保存任何应用决策也未确认过首次提示的 profile 上，根 Agent 首次调用 `getApp` 前，Host 通过 `userQuestions` 发出 `cua-first-use` 卡片（Client 侧由 `FirstUseNotice.tsx` 在 composer 内渲染），macOS 额外提示授予辅助功能与屏幕录制权限。
   - 该提示共享 `approvalTimeoutMs` 倒计时（显示在 **Got it** 按钮上）：超时关闭但**不落盘**，下次 `getApp` 会再次出现；任一会话手动确认会 abort `firstUseGate` 同步关闭其他会话打开的提示，并**移除同一次 `getApp` 调用紧随其后的应用审批超时**。
3. **30 秒审批超时与交互保活**：
   - `approvalTimeoutMs` 默认 `30_000` ms（可设为正整数或 `false` 无限等待），但**仅当 profile 挂载 `ui-cua`（存在 `cuaInputPreference`）时生效**——因为只有 `ui-cua` 前端展示 Reject 倒计时并能向 Host 上报交互保活；其他组合忽略超时并无限等待。
   - 切入该 Session、指针移入审批卡片或卡片内键盘操作一旦经 Host 确认即取消超时计时（仍须显式选择）。超时分别返回 `APP_ACCESS_TIMED_OUT` 或 `SYSTEM_INPUT_APPROVAL_TIMED_OUT`，**不保存也不缓存拒绝记录**。三种拒绝与撤销语义互不混淆：权限页撤销已存永久允许（`revoke()`）仅清除 `always` 授权以便未来会话重新询问，**不打断活跃会话**；单次审批选择 **Deny** 仅抛出 `APP_ACCESS_DENIED` 拒绝本次选取，**不关闭活跃连接**；唯有持久化 **Always deny**（`denyAlways()`）会递增同连通属性组的 `revoked` 计数、跨会话中止受影响的活跃句柄与在途操作并关闭对应 `NativeClient` 连接，绝不重放输入。

### 扰动分级、静默输入闸门、平台边界与持键反序释放

Computer Use 要求模型遵循「最小扰动」四级阶梯：**Level 4** 后台无打扰观察与 `invoke(id)` → **Level 3** 后台恢复最小化窗口 `window.show()` → **Level 2** 前台聚焦 `app.activate()` → **Level 1** 显式系统键鼠 `useSystemInput: true`（受 `blockSystemInput` 与单会话一次 `requireSystemInputApproval` 双闸门限制，且委派子代理禁用系统输入，报 `SYSTEM_INPUT_UNAVAILABLE`）。

| 安全机制 | 平台差异与关键默认配置 | 典型错误码与语义 |
|---|---|---|
| **静默输入闸门（`inputGap`）** | macOS：`show`（500/2000ms `keyboard`）、`activate`（1000/4000ms `keyboard`）、`useSystemInput`（500/1000ms `all`）；Windows：`show: off`、`activate`（1000/4000ms `keyboard`）、`useSystemInput`（500/1000ms `all`，`typeText`/`paste`/`scroll` 固定走系统输入，启动应用走 `activate`） | `USER_ACTIVE`（末次采样用户仍在操作）、`DESKTOP_QUEUE_TIMEOUT`（等待全局桌面槽超时）、`INPUT_GAP_TIMEOUT`（延迟复检无法在截止前确认完整静默窗口）。三者均表示**零桌面副作用已发出**，后续依赖步骤必须停止 |
| **macOS Spaces、遮挡与几何一致性** | 截图与指针派发前前后读取 CG bounds 并与 AX frame 逐像素核对；系统指针还检查顶层命中窗口与 Dock；锁屏拒绝所有 UI 观测与输入 | `WINDOW_ON_OTHER_SPACE`（AX 无法暴露其他桌面空间上的窗口）、`WINDOW_OBSCURED`（另一窗口或 Dock 遮挡目标点，错误含遮挡者与备选区域）、`FOREGROUND_REQUIRED`（系统按键/移动要求应用在前台且指针在窗口内）、`WINDOW_CHANGED`（尺寸变化、Stage Manager 缩放变形或 prepare 等待后窗体变化）、`SESSION_LOCKED` |
| **局部不可读 AX 降级（`hasUnreadableElements`）** | Windows UIA 遍历中元素消失生成 `[One child could not be read.]`（无 ID），枚举中断以 `[Child list incomplete.]` 收尾；macOS 同样隔离 `-25200` / 无效子节点 | 原始 `getState` 置 `hasUnreadableElements: true`，其余可读节点仍保持有效可操作，引导模型改用截图核实缺失区域；仅当窗口根节点自身消失才以 `STALE_SNAPSHOT` 失败 |
| **持续按键/鼠标按住与反序释放（`HeldInputs`）** | `sendKeyEvent(..., 'down')` / `toggleMouse(..., 'down')` 在原生 Helper 记录连接、进程身份与实际输入路由；正常程序与回合结束**保留**持键并通过 `<system-reminder>` 提醒模型（MCP 经工具返回提醒） | 程序异常、用户取消、`cua_reset`、Agent/provider 销毁或连接断开时，调用 `releaseHeldInputs` 将同一连接持有的全部键与鼠按**派发逆序**统一释放；若释放未获原生确认，通过 `agent/error` 上报并封锁该任务后续 CUA 调用 |

## 实时预览与 Desktop GPU 共享纹理链路（Watchpoint W4）

当 Agent 在后台操作桌面窗口时，用户需要实时看见画面与落点，但绝不能为了预览去反复截屏回传 Base64 或干扰模型上下文。DSH 由三个协作包构建了完全旁路的视觉与 GPU 传输管线。

### `app-cast`：文档预览协调、祖先去重与单调时钟对齐

`@deepseek-ai/dsh-app-cast`（`packages/computer-use/app-cast/src/index.ts`）监听打开回合内的 `cua/operation-submit`（命名窗口），把每个独立文档窗口映射为 Desktop 中的无标题栏悬浮预览（默认 `frameRate: 15`、`maxWindowsPerSession: 3`、`minWindowSize: 80` pt、`resizeSettleMs: 120` ms、`idleTimeoutMs: 60000` ms、`turnEndTimeoutMs: 10000` ms）：

- **macOS 伴随进程共享录屏权限**：Host 通过 `ctx.cuaCompanionLauncher.startCompanion('app-cast', socket, signal)` 请求已签名的 `DSH Computer Use.app` 校验同 Team 签名并拉起内置子进程 `Contents/Helpers/dsh-app-cast-helper`（以 Unix socket 作 stdio、fd 3 作就绪握手）。macOS 将子进程的屏幕捕获归因于启动它的父应用，因此复用 Computer Use 既有的 Screen Recording 授权，DSH Desktop 本体无需二次申请权限。Windows 无分应用录屏授权，直接启动 `app-cast` 捕获进程。
- **macOS 双源祖先去重与 Windows 属主归并**：macOS 上每个查看连接拥有独立捕获 helper，活跃窗口变化时 `presentations()` 同时对照 **WindowServer** 与 **Accessibility** 两套层级；只要任一层级发现同进程活跃祖先即隐藏子窗口预览（若两套层级父子反转则双双隐藏），被隐藏窗口保留通道与独立计时器，父预览关闭后若子窗口仍活跃即重新显现；同时识别 macOS 窗口共享指示条并映射回对应文档窗口。Windows 上菜单与附属面板直接复用属主文档的预览。
- **系统单调时钟对齐合帧**：macOS ScreenCaptureKit（`CaptureSession.swift` 系统 uptime 时钟）与 Windows WGC/D3D11（`CaptureSession.h` `steady_clock`）在稳态下都按系统单调时钟上帧间隔的整数倍提交帧，使同 `frameRate` 的多个预览同步抵达，让 Chromium 在单次合成中一并完成渲染。
- **浮层与拖拽遮罩（Drag Shield）**：Client 注册一个 `shell.overlay`（z-index 65，高于右侧边栏浮层 60、低于窄窗抽屉与菜单 70）；`Panel.tsx` 在拖拽移动或四角等比缩放（240–720 px 长边、各轴不超过视口 60%）期间给手柄打上 `data-dragging`，在嵌入页面/HTML 预览上方覆盖透明遮罩，防止 Chromium 提前丢失 pointer capture 后释放事件落进 iframe 导致卡死；越界拖拽带阻尼并在松手时缓动回弹（系统开启减少动态效果时停在边缘）。

### `ctx.appCastOverlays` 缝与 `app-cast.overlay` 槽：免二次录屏的虚拟指针

`@deepseek-ai/dsh-cua-animations`（`packages/computer-use/cua-animations/src/index.ts`）维护独立原生绘制进程 `dsh-cua-animator`（macOS Metal + SkyLight，Windows D3D12 + WinEvent，本身不需要无障碍或录屏权限），在被操作窗口上绘制穿透点击的钴蓝色边框与指针（监听 `cua/operation-prepare` 同步发送 `point` 等待指针到达后再派发真实点击，监听 `cua/operation-submit` 结算发送 `settle` 保持边框 60 秒、指针 30 秒，回合结束或销毁发 `clear`）。

为了让悬浮预览里同样能看到虚拟指针，且**绝不额外捕获动画窗口或把指针烧录进视频流**，两包通过前后端配对缝协作：

1. **Host 侧 `ctx.appCastOverlays`**：`cua-animations` 注册唯一键 `key: 'cua-pointer'`。订阅本身从不拉起 `dsh-cua-animator` 进程；只有真正有动作指令时才启动并回放活跃订阅。共享预览（如点击弹出菜单）自动跟随组内最近访问窗口，`cursor` 事件附带相对文档左上角的 `rect`。
2. **Client 侧 `app-cast.overlay` 具名插槽**：`packages/computer-use/cua-animations/src/client/index.ts` 向 `ctx.slots` 注册 `name: 'app-cast.overlay', key: 'cua-pointer'`。组件 `Pointer.tsx` 用 `PointerCue` 校验坐标、时长与 `startedAt`，挂载时计算一次相对 `startedAt` 的已流逝偏移，将 `--from`、`--at`、`--delta`、`--begin`、`--press`、`--travel`、`--drag`、`--hold` 写入 CSS 变量，由 CSS 在本地独立插值按下、滑动与涟漪效果——**完全不受预览 `frameRate` 制约**；窗口纯几何变动复用同一 `sequence`，不重播动画；且真实操作派发从不等待前端预览。

### `ctx.sharedTexture` 与 `frame-forwarding`：GPU 句柄跨进程直传

Desktop GPU 帧传输刻意将「抽象能力缝」「插件侧多通道转发」「Electron 内部传输」三层隔离：

| 层级与包 | 公开面与排他约束 | 核心职责与安全/资源不变量 |
|---|---|---|
| **共享纹理能力缝** `@deepseek-ai/dsh-shared-texture` | Host 抽象服务 `SharedTexture`（`claim()` 独占唯一认领）+ 无 Cordis 依赖 `./types` + Client `./client`（把 `dshDesktop.textures` 投影为 Client `ctx.sharedTexture`） | Host/Client 各自独立编译面（`tsconfig.host.json` / `tsconfig.client.json`），隔离 `Context.sharedTexture` 声明；非 Desktop 宿主两面 `ctx.get('sharedTexture')` 均返回 `undefined`，插件**看不到** Mach 端口、Win32 句柄或 Electron API |
| **多通道帧转发** `@deepseek-ai/dsh-frame-forwarding` | 独占 Host `ctx.sharedTexture.claim()` 与 Client `onFrame` 消费者；Host 提供 `channel() → { tx, rx }`，Client 提供 `connect(rx) → FrameRx` | 协议版本 2；`tx` 含 256-bit 随机密钥与不可猜测端点（macOS Mach 服务 / Windows 仅限本用户拒绝远程的命名管道），验证 `transferable-tx` 与 `producer-local-handles` 能力及内核发送方 PID；每通道单 producer 连接，上限 `maxFrames: 3`，全窗口共享 `maxBytes`（默认 `auto` = max(256 MiB, 50% 物理内存)）；Windows 跨 GPU 适配器时经 `adapterLuid()` 与 Chromium 合成器对齐并在接收器完成转储 |
| **Desktop 原生跳板与预加载桥** `apps/desktop/` + `apps/desktop-host/` | Host 原生 `dsh_shared_texture_sink_v2` C ABI（上限 128 未结算帧、8192×8192）→ `shared-texture-hop.node` → Electron Main `ingress` → IPC `DESKTOP_IPC.sharedTexture` → Preload `dshDesktop.textures` | 接收器直接在原生 C++ 调用 `sink.present()`，像素全程不经 Host JS；Main 侧 `SharedTextureImportCache`（32 槽、3000 ms 空闲回收）对轮换的 `IOSurfaceRef` / NT 句柄只向 Electron 导入一次并用 `setReleaseSyncToken` 保护 GPU 同步；Preload 校验 `codedSize` 与 `visibleRect` 后走 `sharedTexture.subtle.finishTransferSharedTexture`，以 `SharedTextureLease` 借出 DOM `VideoFrame`；`FrameRx.mount()` 将克隆帧写入 `MediaStreamTrackGenerator` 驱动 `<video>`，并由 `setContentWindow` / `setContentView`（坐标限定 ±2²⁴、缩放 `(0, 64]`）结合 `overflow: hidden` 实现内容窗口裁切与定位 |

**严格信用归还与失效隔离**：Producer 的帧信用只在 Renderer 释放 `SharedTextureLease` **且** Electron 确认读取该纹理的 GPU 工作完成后（`DESKTOP_IPC.sharedTextureReleased`）才归还。若遭遇 Chromium GPU 进程退出、Renderer 崩溃、跨文档导航或窗口关闭，Main 立即触发 `invalidated` 结算——接收器先停通道再释放本地引用，永不把未确认纹理的信用还给 Producer，随后转发器将该通道永久标为 `lost`；拥有者重新探测 `capabilities()` 并开辟新通道即可恢复。

## 源码入口速查

| 路径 | 角色 |
|---|---|
| `packages/bundle/web-app/cua.patch.yml` | Web / Desktop 的 `ui-cua` 与 `cua-runtime` 条件组合清单 |
| `packages/computer-use/computer-use/src/index.ts` | `ComputerUseRegistry`（`ctx.computerUse` 独占单槽注册） |
| `packages/computer-use/cua/src/index.ts` | `installCua`、工具执行流水线、`cua/operation-submit` 与 `cua/operation-prepare`、偏好发布 |
| `packages/computer-use/cua/src/config.ts` | `CuaConfigFields`（`approvalTimeoutMs`、`agentPreset`、`offerSkill`、`standaloneRunCode` 等） |
| `packages/computer-use/cua/src/tool-registration.ts` | `installCuaTools`、双模切换、隔离 `NodePtcRuntime` 与 `ctx.cuaPrograms` |
| `packages/computer-use/cua/src/runtime-group.ts` | `ComputerUseGroup`（按 `ctx.cuaEnabled` 过滤子组行） |
| `packages/computer-use/cua/src/access.ts` | `CuaAccess` Typert Remote 控制面与 `sessionApps` 实时流 |
| `packages/computer-use/cua/src/application-access.ts` | `ApplicationAccess`、首次提示 `confirmFirstUse`、30 秒超时与撤销 |
| `packages/computer-use/cua/src/application-identity.ts` | Windows AUMID / 可执行路径连通属性组计算 |
| `packages/computer-use/cua/src/system-input.ts` | `SystemInputControl`（单会话系统键鼠审批与 `SYSTEM_INPUT_APPROVAL_TIMED_OUT`） |
| `packages/computer-use/cua/src/client/FirstUseNotice.tsx` | 首次 `getApp` 前的 composer 内联提示与倒计时卡片 |
| `packages/computer-use/cua-macos/native/README.md` | Swift Helper 协议、Spaces/遮挡检查、`inputGap`、`HeldInputs` 与伴随进程启动 |
| `packages/computer-use/cua-windows/README.md` | .NET UIA Helper、连通属性、局部不可读降级（`hasUnreadableElements`）与 `inputGap` |
| `packages/computer-use/app-cast/src/index.ts` | `AppCast`、`ctx.appCastOverlays`、macOS 祖先去重与预览生命周期 |
| `packages/computer-use/app-cast/src/client/Panel.tsx` | 悬浮预览窗口、拖拽遮罩（`data-dragging`）与阻尼回弹 |
| `packages/computer-use/cua-animations/src/index.ts` | 监听 `cua/*` 驱动 `dsh-cua-animator` 并注册 `cua-pointer` 叠层源 |
| `packages/computer-use/cua-animations/src/client/Pointer.tsx` | `app-cast.overlay` 虚拟指针组件（CSS 本地单调时序插值） |
| `packages/shared-texture/shared-texture/src/index.ts` | Host 抽象 `SharedTexture` 服务与 `SharedTextureClaim` |
| `packages/shared-texture/frame-forwarding/src/host/forwarder.ts` | Host 多通道帧转发、配额门控与原生 sink 挂载 |
| `apps/desktop/native/shared-texture/shared-texture-sink.h` | `dsh_shared_texture_sink_v2` 跨模块 C ABI 契约 |
| `apps/desktop/src/shared-texture/import-cache.ts` | Electron Main 侧 32 槽纹理导入缓存与 GPU 同步令牌保护 |
| `apps/desktop/src/shared-texture/preload.ts` | `dshDesktop.textures` 预加载桥、`codedSize`/`visibleRect` 校验与 `VideoFrame` 租约 |

> 承重词按 [`canon/GLOSSARY.md`](../../canon/GLOSSARY.md) 的 DSH 原文用；本页自己的分类与指标不是 DSH 的词。
