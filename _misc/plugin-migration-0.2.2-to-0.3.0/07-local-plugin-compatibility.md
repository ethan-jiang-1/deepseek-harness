# 07 · 本机已装插件兼容性核查（迁移后，`0.3.0-rc.2`）

**核查日期**：2026-12-16 复扫（初版为 2026-12-15，当时全局仍是 `0.2.2-rc.5`）。**当前环境**：全局 `@deepseek-ai/dsh` 已是 **`0.3.0-rc.2`**，Node `v24.23.0`；`~/.dsh/profiles/` 现有 `desktop`/`headless`/`sdk`/`web`（没有 deckline）。**结论**：这份清单是当前快照；插件升级/重新装包后要重扫（见 §5 命令）。迁移质量的完整验收方法见 [10](./10-migration-test-playbook.md)，这次升级的源码级坑见 [09](./09-source-diff-audit.md)。

**作用域**：`~/.dsh/profiles/web/`（7 个第三方包）。本仓库产品树不在核查范围——本机运行的不是本仓源码。

---

## 1. 现状盘点

### web profile（`~/.dsh/profiles/web/package.json`）

| 插件 | 已装（当前） | `engines.dsh` | 当前判定 | 仍需注意 |
|---|---|---|---|---|
| `dsh-better-sidebar` | 0.35.1 | `>=0.3.0-rc.1 <0.4.0` | 预检通过 | 已显式设置路由 `auth: "anonymous"`；需验证 0.3.0 下 UI/路径/文件路由 |
| `dsh-client-auto-continue` | 0.24.0 | `>=0.1.0-rc.7 <0.4.0-0` | 预检通过 | `dsh.client.inject` 仍含已删的 `client-ui-settings-plugins`（静默忽略）；两个 `/api/auto-continue-*` 路由未显式写 `auth`，现在默认 `required` |
| `dshmarket` | 1.88.2 | 无（peer 含 `0.3.0-alpha.1`） | 预检通过 | 客户端仍保留死代码注册 `settings.plugins.tab` 与旧 inject（静默）；新页面走 `plugins.tab`/`plugins.bundle.config`，需逐项验收 |
| `dsh-agy-link` | 0.6.170 | 无（peer 全 `*`） | 预检通过 | `appendPluginRecord` 仍从 `dsh-session` 导入 → 翻译记录/ACP notice 静默降级（见 §3） |
| `dsh-bundle-cursor-acp` | 0.1.1（无新版） | `>=0.2.0-rc.1 <0.3.0-0` | **被兼容性预检拦**；当前靠 `compatibility.json` 精确豁免运行 | `compatibility.json` 中 `dsh-bundle-cursor-acp@0.1.1 → 0.3.0-rc.2` 生效；仍用旧 `requestRejection` 有守卫回退 |
| `@arcships/dsh-dim-oauth` | 0.2.2 | 无（peer 无上限） | 预检通过 | 旧 `compatibility.json` 记录 `@arcships/dsh-dim-oauth@0.1.13 → 0.2.0-rc.2` 已过时，可清理；自定义 OAuth 路由默认 auth 需验证 |
| `@quill507/dsh-auto-approval-llm` | 0.0.43 | 无（peer 无上限） | 预检通过 | `dsh.client.inject` 仍引用已删 `client-ui-settings-plugins`（静默忽略）；需验证设置页/审批策略 |

> deckline profile 在本次复扫时已不存在于 `~/.dsh/profiles/`；其旧的 `dsh-plugin-deck-studio` 结论留作历史，不再计入当前状态。若重新创建 deckline，需重新检查 `engines.dsh`。

### web profile 的 bundle 列表（`package.json` 的 `dsh.profile.bundles`）

`@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`、`dshmarket`、`dsh-better-sidebar`、`@quill507/dsh-auto-approval-llm`、`dsh-client-auto-continue`、`@arcships/dsh-dim-oauth`、`dsh-agy-link`、`@deepseek-ai/dsh-experimental-inspector-profile`、`dsh-bundle-cursor-acp`。

> `@deepseek-ai/dsh-cua-bundle` 已从 `bundles` 移除（加载时自动迁移并删除，见 `docs/upgrade-guide/v0.3.0-rc.1/cua-bundle-retired/guide.md`）；`@deepseek-ai/dsh-experimental-inspector-profile` 仍在 0.3.0 存在。CUA 现在通过内置的 `ui-cua` 设置/相关行提供，若之前选过 CUA bundle，应检查 `cordis.patch.yml` 是否已写入 `ui-cua.enabled`。

---

## 2. 预检会拦下的行与当前处置（迁移后复核）

`app-boot` 的兼容性预检在组合交给 Loader 前判定：有 `engines.dsh` 只看它，否则看所有 `@deepseek-ai/dsh*` peer 范围；不匹配的行被加 `disabled` 并打印 `dsh: disabling profile plugin row <id>: <requirement>`。**不是崩溃**，但该行不加载。

| 行 | 触发 | 当前状态/处置 |
|---|---|---|
| `dsh-bundle-cursor-acp` 0.1.1 | `engines.dsh: >=0.2.0-rc.1 <0.3.0-0` | 无新版；`compatibility.json` 已开 `dsh-bundle-cursor-acp@0.1.1 → 0.3.0-rc.2` 精确豁免；若升级运行时需重开或改本地 `engines.dsh` |
| `dsh-better-sidebar` / `dsh-client-auto-continue` / `dshmarket` | 旧版曾触发 | 当前已升级到 0.35.1/0.24.0/1.88.2，预检通过 |
| `@deepseek-ai/dsh-cua-bundle` | 包已退役 | 已从 bundle 列表移除；检查 `ui-cua.enabled` 迁移结果 |

**豁免命令（精确一对 `包@版本 × 运行时`，升版后失效要重开；有崩溃/数据丢失风险，需明确接受）**：

```sh
# 当前已存在，不需要重复执行；升级运行时后若行又被禁用再执行
dsh plugin --profile web allow-version dsh-bundle-cursor-acp@0.1.1 \
  --dsh-version 0.3.0-rc.2 --accept-risk
```

---

## 3. 运行时细节核查（按插件）

> 本节保留最初的源码核查细节；2026-12-16 复扫后的当前版本见 §1 与下面 3.3 的“当前状态”。旧版本行为仍有参考价值，但不要再按旧版本执行升级命令。

### 3.1 `dsh-agy-link` 0.6.155 / 0.6.170（风险低，不阻塞）

**依赖面**（`dist/index.js` 实测）：只有三处 `@deepseek-ai/*`——

- `@deepseek-ai/dsh-llm`：`LlmAdapter`、`LlmError`、`boundContextSummary`、`createUserMessage`（+ `*` 命名空间）
- `@deepseek-ai/dsh-tools`：`defineTool`
- `@deepseek-ai/dsh-session`：**仅一处、动态 import**，用于 `appendPluginRecord`

| 符号 | 0.2.2-rc.5 | 0.3.0-rc.2 |
|---|---|---|
| `LlmAdapter`（abstract class） | `packages/llm/llm/src/index.ts:223` | `index.ts:190` ✔ |
| `LlmError` | 有 | 有，签名不变（非空 message/code 校验） ✔ |
| `boundContextSummary` / `createUserMessage` | `message.ts:129/246` | 仍导出 ✔ |
| `defineTool` | `tools/src/schema.ts:555` | `schema.ts:559`，签名不变 ✔ |
| `tools/pre-execute`（waterfall 事件） | 有 | 一致 ✔ |
| `tools/change` | 有 | 仅 JSDoc 更新 ✔ |
| `webServer.register()` | 有 | 一致 ✔ |
| `ctx.subprocess.spawn(SubprocessSpawnSpec)` | 有 | `subprocess/src/` 两版**零差异** ✔ |

**唯一实际失效点**：

```js
const e = await import('@deepseek-ai/dsh-session')      // 0.2.2: 有 appendPluginRecord
return typeof e.appendPluginRecord === 'function' ? e.appendPluginRecord : null
```

0.3.0 里 `appendPluginRecord` 迁到 **`@deepseek-ai/dsh-session-store`**；`dsh-session` 根入口不再导出它。代码 `try/catch + typeof` 守卫，**不崩**；后果是打印 `translation records unavailable: ... does not provide an export named 'appendPluginRecord'`，`appendPluginRecordTo` / `appendAcpNotice` 返回 `null` → **翻译记录与 ACP notice 写不进会话**（降级）。**0.6.170 也是同样代码**，升级版本不能修。

- **可选修法**（改一处字符串）：`dist/index.js` 里 `import(\`@deepseek-ai/dsh-session\`)` → `import(\`@deepseek-ai/dsh-session-store\`)`。属运行时编译产物，改后被 `pnpm install` 覆盖；要记着或提 PR。
- 客户端 `client.js` 的 `dsh.client.inject` 是 `slots` / `locale` 服务名，Dsh Client 侧无已删包引用；`@deepseek-ai/dsh-client-ui-sidebar-documentpreview` 在 0.3.0 仍存在。

### 3.2 `dsh-bundle-cursor-acp` 0.1.1（预检被拦，但运行面最干净）

- **唯一阻塞**：`engines.dsh: >=0.2.0-rc.1 <0.3.0-0`（无新版可升）。
- **Host 依赖**：`{ LlmAdapter }`、`{ LlmError }`、`ReasoningEffortId`、`ToolCallId`（后两者为类型）+ `@deepseek-ai/schemastery` 的 `Schema`，均在 0.3.0 且签名不变。
- **`ctx.subprocess.spawn`**：`subprocess/src/` 零差异；插件 `inject: ['llm', 'subprocess']` 两服务仍在。
- **Client**：手写 ESM、零外部 UI 依赖；只 `require('react')` / `require('react-dom')`，使用 `createPortal`（React 19 仍存在，不是被删 API）。
- **用到的槽**：`settings.section`（0.3.0 保留）、`conversation.input.right`（0.3.0 保留，`ui-conversation/.../contract/slots.ts`）；`ctx.get('modelDirectories')` 服务在 0.3.0 仍在。
- **第三方 SDK**：`@agentclientprotocol/sdk`、`@modelcontextprotocol/sdk` 非 DSH 接口，不受影响；DSH 的 `packages/acp/` 仍在。
- **处置**：`allow-version` 豁免即可运行；想彻底免豁免，可在本地把该包 `package.json` 的 `engines.dsh` 改成 `>=0.2.0-rc.1 <0.4.0-0`（或从 `.tgz` 重装）。
- **当前状态（2026-12-16）**：`compatibility.json` 已有 `dsh-bundle-cursor-acp@0.1.1 → 0.3.0-rc.2` 豁免；它在当前 web profile 中加载。Host 的 `rejectViaConnection` 对 `requestRejection` 有 `typeof` 守卫，会回退本地检查；仍需实机验证反代/远程/本地来源下的路由。

### 3.3 其它插件（当前状态 / 需继续注意）

- **`dsh-better-sidebar` 0.35.1**：已从 `dsh-session/surface` 迁移；peer 全部 `^0.3.0-rc.1`，预检通过。新版本显式给 `/sidebar/*` 路由加了 `auth: "anonymous"`（旧版没有），并带有自己的 fence；需验证 0.3.0 下 UI、文件树、Worktree、路径解析和 `/sidebar/bundle`。它还导入了新包 `client-ui-sidechat`/`timeline`（可选功能），确认对应的 bundle/服务在 profile 中是否齐全。
- **`dsh-client-auto-continue` 0.24.0**：已升级，预检通过；但 `package.json` 的 `dsh.client.inject` 仍保留已删 `@deepseek-ai/dsh-client-ui-settings-plugins`（静默忽略）。另外 `/api/auto-continue-bridge` 与 `/api/auto-continue-action` **未显式写 `auth`**，现在默认 `required`：在已登录页面测试 SSE/action 是否可达，并检查未登录时按预期拒绝。
- **`dshmarket` 1.88.2**：已升级，预检通过；客户端 bundle 里仍保留旧 `settings.plugins.tab` 注册（`slots.inject` 等不到声明，静默）以及旧 `client-ui-settings-plugins` inject；它同时注册了新的 `plugins.tab`/`plugins.bundle.config`。需要验证 Discover/已安装/设置页实际出现的是新入口，旧入口没有造成阻塞。
- **`@quill507/dsh-auto-approval-llm` 0.0.43**：`dsh.client.inject` 含已删 `client-ui-settings-plugins`（静默忽略）；无新版。需实机验证设置页/审批面板、`permission-presets`/`user-approval` 策略在新会话与恢复会话中的行为。
- **`@arcships/dsh-dim-oauth` 0.2.2**：peer 全是 `>=0.1.1-rc.2` 无上限，预检通过；实现面（`dsh-llm`、`dsh-llm-pi-ai`、`dsh-attachment`）仍在 0.3.0。`compatibility.json` 里 `@arcships/dsh-dim-oauth@0.1.13 → 0.2.0-rc.2` 的旧豁免记录已过时，可清理。它的自定义 OAuth 路由未显式声明 `auth`，需验证本地登录流程在默认 `required` 下可用。
- **`dsh-agy-link` 0.6.170**：`appendPluginRecord` 仍从 `@deepseek-ai/dsh-session` 动态导入，降级行为未修（见 §3.1）；`ctx.connection` 旧方法有 `typeof` 守卫。需验证翻译、媒体/打开路由、ACP。
- **`dsh-plugin-deck-studio`**：当前 `~/.dsh/profiles/` 中无 deckline profile；如果重新创建，按旧结论处理（本地 `engines.dsh` 上限或豁免）。

### 3.4 静默风险总表（不报错但功能没了）

| 位置 | 表现 | 检测 |
|---|---|---|
| `dsh.client.inject` 里已删包 | 模块加载时**静默跳过**（`graphRows.get(name)` 为 `undefined` 就 `continue`） | 启动后逐个打开设置页 / 面板 |
| `settings.plugins.tab` 槽 | 注册成功但不显示 | 看 Plugins 页有没有该 tab |
| `dsh-session/surface` 导入 | `ERR_PACKAGE_PATH_NOT_EXPORTED`（硬报） | stderr / 加载报错 |
| `appendPluginRecord` 动态 import | 日志一行，功能降级 | 看 agent 日志 |

---

## 4. 判定摘要

| 插件 | 判定 | 严重度 |
|---|---|---|
| `dsh-better-sidebar` 0.35.1 | 预检通过；旧 `/surface` 问题已修 | 需按 [10](./10-migration-test-playbook.md) 做 UI/路由验收 |
| `dsh-client-auto-continue` 0.24.0 | 预检通过；`dsh.client.inject` 仍含已删包（静默）；路由默认 `auth` 需验收 | **P2** |
| `dshmarket` 1.88.2 | 预检通过；旧槽/旧 inject 残留（静默），新页面需验收 | **P2** |
| `dsh-bundle-cursor-acp` 0.1.1 | 被预检禁用；当前靠 `compatibility.json` 精确豁免加载 | **P1**（需持续维护豁免/本地改上限） |
| `dsh-agy-link` 0.6.170 | 能跑；`appendPluginRecord` 仍降级（一行改可选修） | **P2** |
| `@quill507/dsh-auto-approval-llm` 0.0.43 | 预检通过；一个已删包的 inject 静默忽略 | **P2** |
| `@arcships/dsh-dim-oauth` 0.2.2 | 预检通过；旧豁免记录可清理 | **P2** |
| `dsh-plugin-deck-studio` | 当前无 deckline profile，未计 | — |
| `@deepseek-ai/dsh-cua-bundle` | 已从 bundles 移除；确认 CUA 设置迁移结果 | 已完成（需功能验收） |

---

## 5. 复扫命令（插件装/升后重跑）

```sh
# 当前 web profile 的插件 + 版本
python3 - <<'EOF'
import json, os
p = os.path.expanduser('~/.dsh/profiles/web')
d = json.load(open(p + '/package.json'))
for name in d['dependencies']:
    m = json.load(open(f'{p}/node_modules/{name}/package.json'))
    print(name, m.get('version'), '| engines.dsh:', (m.get('engines') or {}).get('dsh'))
EOF

# 每个插件里对 @deepseek-ai/* 的 import 面
cd ~/.dsh/profiles/web/node_modules
for p in <插件>; do grep -rhoE "@deepseek-ai/[a-z0-9/-]+" "$p" --include=*.js --include=*.mjs 2>/dev/null | sort -u; done

# 这些包在目标 tag 里是否还在
git ls-tree -r --name-only dsh-v0.3.0-rc.2 packages | grep -E '/<包名>/package\.json'

# 已删槽/包硬编码
rg -n "settings\.plugins\.tab|client-ui-settings-plugins|client-ui-settings-plugin-inventory|dsh-session/surface" ~/.dsh/profiles/web/node_modules --glob '*.js'

# 预检实际结果：启动后看 stderr 的 "disabling profile plugin row"
```

---

## 6. 不在本清单里（提醒）

- 本仓库 `_digested/`、`_faq_on_digested/` 里的读数与这份清单**不是一回事**：那些对着本仓 tag 核；本清单对着 `~/.dsh/profiles/` 的实机环境核。升级本仓产品树不会改 `~/.dsh/profiles/`。
- 本机全局 `@deepseek-ai/dsh` 2026-12-16 已是 **`0.3.0-rc.2`**，源码仓工作树也已对齐 `dsh-v0.3.0-rc.2`；`~/.dsh/profiles/` 与源码仓仍是两个作用域。07 的当前快照只覆盖 `~/.dsh/profiles/web/`，未覆盖 `desktop`/`headless`/`sdk` 中的其他测试/配置。
