# 07 · 本机已装插件兼容性核查（`0.3.0-rc.2`）

**核查日期**：2026-12-15。**核查对象**：本机全局 DSH 运行环境（`~/.nvm/.../@deepseek-ai/dsh@0.2.2-rc.5`）下的 profile 与第三方插件。**结论**：这份清单是当时快照；插件升级/重新装包后要重扫（见 §5 命令）。

**作用域**：`~/.dsh/profiles/web/`（7 个第三方包）与 `~/.dsh/profiles/deckline/`（1 个，本地 link）。本仓库产品树不在核查范围——本机运行的不是本仓源码。

---

## 1. 现状盘点

### web profile（`~/.dsh/profiles/web/package.json`）

| 插件 | 已装 | 最新（npm） | `engines.dsh`（已装 → 最新） | 升 0.3.0-rc.2 的判定 |
|---|---|---|---|---|
| `dsh-better-sidebar` | 0.33.0 | **0.35.1** | `>=0.2.2-rc.3 <0.3.0` → **`>=0.3.0-rc.1 <0.4.0`** | **必须升级**；不升会被预检禁用 |
| `dsh-client-auto-continue` | 0.22.0 | **0.24.0** | peer 无上限 → `^0.1.0-rc.7 ... \|\| >=0.3.0-rc.1 <0.4.0-0` | **必须升级**（旧版 `dsh.client.inject` 含已删包） |
| `dshmarket` | 1.87.1 | **1.88.2** | 无 → peer 含 `0.3.0-alpha.1` | **必须升级**（旧版代码注册已删槽 `settings.plugins.tab`） |
| `dsh-agy-link` | 0.6.155 | 0.6.170 | peer 全 `*` | **可升可不升**；不升也能加载，但 `appendPluginRecord` 导入静默降级（见 §3） |
| `dsh-bundle-cursor-acp` | 0.1.1 | 0.1.1（无新版） | `>=0.2.0-rc.1 <0.3.0-0` | **会被预检禁用**；用 `allow-version` 精确豁免后可正常工作（见 §3） |
| `@arcships/dsh-dim-oauth` | 0.2.2 | 0.2.2（无新版） | 无（peer 全 `@deepseek-ai/*` 无上限） | 通过预检；依赖的 `dsh-*` peer 均仍在 0.3.0 |
| `@quill507/dsh-auto-approval-llm` | 0.0.43 | 0.0.43（无新版） | 无（peer 无上限） | 通过预检；`dsh.client.inject` 引用已删包（静默忽略，见 §3） |

### deckline profile（`~/.dsh/profiles/deckline/`）

| 插件 | 已装 | 最新 | `engines.dsh` | 判定 |
|---|---|---|---|---|
| `dsh-plugin-deck-studio`（本地 link：`/Users/bowhead/dsh-deck-studio/plugin/deck-studio`） | 0.2.4 | 0.2.29 | `>=0.2.1-rc.2 <0.3.0`（本地 0.2.4 是 `>=0.1.7-0 <0.3.0`） | **会被预检禁用**；需本地改 `engines.dsh`（或等上游） |

### web profile 的 bundle 列表（`package.json` 的 `dsh.profile.bundles`）

`@deepseek-ai/dsh-base`、`@deepseek-ai/dsh-web-app`、`dshmarket`、`dsh-better-sidebar`、`@quill507/dsh-auto-approval-llm`、`dsh-client-auto-continue`、`@arcships/dsh-dim-oauth`、`dsh-agy-link`、`@deepseek-ai/dsh-experimental-inspector-profile`、`@deepseek-ai/dsh-cua-bundle`、`dsh-bundle-cursor-acp`。

> **注意**：`@deepseek-ai/dsh-cua-bundle` 在 0.3.0 **已退役**（CUA 变内置设置）——这个 bundle 行会在升级后报错/被忽略，需要从 `bundles` 里删掉（见 `docs/upgrade-guide/v0.3.0-rc.1/cua-bundle-retired/guide.md`）。`@deepseek-ai/dsh-experimental-inspector-profile` 需要确认在新版本仍存在。

---

## 2. 会被启动预检拦下的（P0）

`app-boot` 的兼容性预检在组合交给 Loader 前判定：有 `engines.dsh` 只看它，否则看所有 `@deepseek-ai/dsh*` peer 范围；不匹配的行被加 `disabled` 并打印 `dsh: disabling profile plugin row <id>: <requirement>`。**不是崩溃**，但该行不加载。

| 行 | 触发 | 处置 |
|---|---|---|
| `dsh-better-sidebar` 0.33.0 | `engines.dsh: >=0.2.2-rc.3 <0.3.0` | 升 `0.35.1`（声明 `>=0.3.0-rc.1 <0.4.0`） |
| `dsh-bundle-cursor-acp` 0.1.1 | `engines.dsh: >=0.2.0-rc.1 <0.3.0-0` | 无新版；`allow-version` 豁免 + 自改 `engines.dsh` |
| `dsh-plugin-deck-studio` 0.2.4（deckline） | `engines.dsh: ... <0.3.0` | 本地改上限后重 link（上游 0.2.29 仍是 `<0.3.0`） |
| `@deepseek-ai/dsh-cua-bundle` | 包已退役 | 从 web profile 的 `bundles` 删除 |

**豁免命令（精确一对 `包@版本 × 运行时`，升版后失效要重开；有崩溃/数据丢失风险，需明确接受）**：

```sh
dsh plugin --profile web allow-version dsh-bundle-cursor-acp@0.1.1 \
  --dsh-version 0.3.0-rc.2 --accept-risk
dsh plugin --profile deckline allow-version dsh-plugin-deck-studio@0.2.4 \
  --dsh-version 0.3.0-rc.2 --accept-risk
```

---

## 3. 运行时细节核查（按插件）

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

### 3.3 其它插件（需升级 / 需注意）

- **`dsh-better-sidebar` 0.33.0**：导入 `@deepseek-ai/dsh-session/surface`（`foldSurface`、`isSurfaceEligibleType`）——0.3.0 的 `dsh-session` **已删 `/surface`**，会 `ERR_PACKAGE_PATH_NOT_EXPORTED`；0.35.1 已修（声明 `>=0.3.0-rc.1`、peer 全部 `^0.3.0-rc.1`）。**必须升**。
- **`dsh-client-auto-continue` 0.22.0**：`dsh.client.inject` 含已删 `@deepseek-ai/dsh-client-ui-settings-plugins`；0.24.0 已声明支持 `0.3.0-rc.1`。**必须升**。
- **`dshmarket` 1.87.1**：客户端仍 `slots.register({ name: "settings.plugins.tab", ... })`（client.js:27007），该槽在 0.2.3-alpha.1 删除 → 那个 tab 不再渲染；1.88.2 的 peer 含 `0.3.0-alpha.1`，**必须升**。
- **`@quill507/dsh-auto-approval-llm` 0.0.43**：`dsh.client.inject` 含已删 `client-ui-settings-plugins`（模块图静默忽略，不崩）；无新版。**需实机验证**其设置页/审批面板是否还正常。
- **`@arcships/dsh-dim-oauth` 0.2.2**：peer 全是 `>=0.1.1-rc.2` 这类无上限范围（`@deepseek-ai/dsh-llm`、`dsh-attachment`、`dsh-client-ui-settings` 等），**无 `engines.dsh` 时按 peer 判，全部满足 0.3.0-rc.2**，预检通过；实现面（`dsh-llm`、`dsh-llm-pi-ai`、`dsh-attachment`）在 0.3.0 仍在。`compatibility.json` 里 `@arcships/dsh-dim-oauth@0.1.13 → 0.2.0-rc.2` 的旧豁免记录可留着（只对那个精确对生效）。
- **`dsh-plugin-deck-studio` 0.2.4**：只用 `@deepseek-ai/cordis` 与 `dsh-subagent` 的文本提示（`lib/tools.js:2088` 提到 `dsh-subagent-spawn-in-process` / `tool-subagent`，两者 0.3.0 仍在）；Node 侧风险低。它的 `dsh.client.inject: ["renderer","layout","sidebar"]` 服务名在 0.3.0 仍存在。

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
| `dsh-better-sidebar` 0.33.0 | 必须升 0.35.1；不升会被预检禁用 + `/surface` 导入报错 | **P0** |
| `dsh-client-auto-continue` 0.22.0 | 必须升 0.24.0 | **P0** |
| `dshmarket` 1.87.1 | 必须升 1.88.2（否则丢 Plugins 页设置 tab） | **P0** |
| `dsh-bundle-cursor-acp` 0.1.1 | 预检被禁用；`allow-version` 后正常（最干净的运行面） | **P1** |
| `dsh-agy-link` 0.6.155/0.6.170 | 能跑；`appendPluginRecord` 降级（一行改可选修） | **P2** |
| `@quill507/dsh-auto-approval-llm` 0.0.43 | 预检通过；一个已删包的 inject 静默忽略 | **P2** |
| `@arcships/dsh-dim-oauth` 0.2.2 | 预检通过；旧豁免记录可清理 | **P2** |
| `dsh-plugin-deck-studio` 0.2.4 | 预检被禁用（deckline）；改上限或等上游 | **P1** |
| `@deepseek-ai/dsh-cua-bundle` bundle 行 | 包已退役，从 bundles 删 | **P1** |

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
- 本机全局 `@deepseek-ai/dsh` 当前是 `0.2.2-rc.5`（同一小版本），源码仓 HEAD 也是 `0.2.2-rc.5` 线，两者一致；升级后要分别处理。
