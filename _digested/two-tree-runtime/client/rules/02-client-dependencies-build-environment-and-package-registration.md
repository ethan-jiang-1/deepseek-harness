# 依赖、构建期环境与三处注册面

> **为什么单独有这一页**：新建一个 `packages/client/<name>` 插件包，或是给客户端插件引入一个 npm/workspace 依赖时，哪怕本地类型检查绿了，也经常在 `pnpm run build`、运行时加载或 CI 上突然报错——根源在于**同一个包同时跨了构建期 tsdown、运行时动态模块表和 profile resolution 三个界面**，只写进 `package.json` 的 `dependencies` 往往刚好写错地方。本页把复杂的依赖声明法则压缩成可核对的几条，并钉死起新包缺一不可的三处注册面，避免因为漏填一个注册点而在更晚阶段排查半天。
>
> 核验入口：[`packages/client/AGENTS.md`](../../../../packages/client/AGENTS.md)（「Dependency declaration」、「Build-time browser environment」、「New plugin package checklist」）、[`tsconfig.client.json`](../../../../tsconfig.client.json)、[`packages/bundle/web-app/cordis.patch.yml`](../../../../packages/bundle/web-app/cordis.patch.yml)、[`packages/client/modules/README.md`](../../../../packages/client/modules/README.md)。

## 依赖声明

npm section 描述的是安装与开发关系，每个 build face 各自决定自己的产物里放什么（`packages/client/AGENTS.md`）：[`verify-package-dependencies`](../../../../scripts/verify-package-dependencies.ts) 核对包声明，[`verify-client-packages`](../../../../scripts/verify-client-packages.ts) 核对 Client 载入与模块请求。九条规则如下：

1. **匹配的 Cordis peer**：每个 client 包在 `peerDependencies` 与 `devDependencies` 里保持匹配的 `@deepseek-ai/cordis`（静态包亦然）。
2. **覆盖范围**：`packages/client/` 下的全部包，以及仓库其他位置声明 `dsh.client` 的包（含 `packages/experimental/`）均受覆盖；所有 Host 入口都会被扫描（包括构建在 `src/client/` 之外的 Worker / 子进程入口），仅有 `./client` export 不触发该策略。
3. **Browser 与 type 边仅进 `devDependencies`**：workspace 与第三方 Client import、type-only import、module augmentation、TypeScript project reference、`dsh.client.inject` 与 metadata-only peer 只进 `devDependencies`。
4. **Host 值 import 需分类过的 export**：从 Host 入口到达的 workspace 值，只有列入 `safeHostDependencyExports` 才进 `dependencies`；需要共享身份或状态的 export 列入 `peerRequiredHostExports` 并保持 `peerDependencies` + `devDependencies` 匹配。
5. **只有 Host 运行时库进 `dependencies`**：browser-only 第三方实现无论内联进 `lib/client.js` 还是由 Vite 为静态库合并（静态库编译出的样式表随 `__$dsh_client_module_manifest` 携带），一律留在 `devDependencies`（分发到浏览器的代码仍受开源许可证披露约束）。
6. **各构建面独立声明 externality**：动态浏览器半边使用 baseline（`PLATFORM_MODULES`）加 `dsh.client.external`；静态链接 face externalize 每个裸 specifier；Node face externalize 生产 `dependencies`（[`packages/client/tsdown.client.ts`](../../../../packages/client/tsdown.client.ts)）。在 npm section 之间挪动包名不得悄悄改变 bundle 内容。
7. **发布的 payload 必须闭合**：每个相对 runtime import 与产出的 asset 都必须被 `files` 覆盖（由 `publint` 检查）。
8. **仅根 manifest 声明 React 类型包**：`@types/react` 与 `@types/react-dom` 只放在根 `package.json` 的 `devDependencies`（包级 pnpm 链接会拖慢 JSX 检查），各包在导入时仍声明 `react` / `react-dom`。
9. **包内图片、字体与依赖样式表资产**：包自有资产放在 `src/client/assets/`，TS/CSS 用相对 `import` 或 `url()` 引用（支持扩展名 `.svg` / `.png` / `.webp` / `.jpg` / `.jpeg` / **`.woff2` / `.woff` / `.ttf` / `.otf`**）；被导入的第三方依赖样式表里的资产（如字体、图标）同样受支持，构建后统一产出到 **`lib/assets/vendor/<dep>/`**（其中 `@font-face` 只保留首个 `url()`）。包必须在 `exports` 声明 `"./assets/*": "./lib/assets/*"` 且在 `files` 包含 `lib/assets`，运行时由 `/plugins/<package>/assets/` 资产路由携带内容摘要版本提供（`packages/client/AGENTS.md`、`packages/client/modules/README.md`）。

## 新包必须补的三处注册面

起一个 `packages/client/<name>` 插件包时，**三处注册面缺一不可，缺任一处会在不同的、更晚的点失败**（`packages/client/AGENTS.md`）：

1. [`tsconfig.client.json`](../../../../tsconfig.client.json) 聚合里的 `references` 条目；
2. [`packages/bundle/web-app/cordis.patch.yml`](../../../../packages/bundle/web-app/cordis.patch.yml) 的 browser roster 段落里的一条 `dsh.client` 行；
3. [`packages/bundle/web-app/package.json`](../../../../packages/bundle/web-app/package.json) 里的依赖条目——profile boot 通过计算出的 runtime resolution 解析裸行名，没有任何 manifest 声明的行会在导入时失败。

配套的 manifest 与流程语义：`dsh.client` 声明里 `platform: 'web'` 恒定且要求包有 `./client` export；`immediately: true` 只给 stage-one 预取的基础设施行；`inject` 列的是信息性包名边（preflight 展示与 HMR diff），**不**排 entry 激活或 `apply` 顺序，激活顺序只由 Cordis fiber 对 service 的 `inject` 等待决定。新包骨架还包括 `package.json`（包名 `@deepseek-ai/dsh-client-<name>`、exports `.`/`./client`/`./src/*`/`./package.json` 及可选 `./assets/*`、`dsh.client` manifest、`files`）、`tsconfig.json`（继承 `tsconfig.base.client.json`）、`tsdown.config.ts`（`clientBundle(import.meta.dirname, ['lib/types/index.js'])`）、空 node 半边 `src/index.ts`、CSS Modules 时的 `src/css-modules.d.ts` 以及 `README.md`。要在本地 `dsh web` 上验证，需先 `pnpm --filter <pkg> bundle` 重建 bundle，因为 registry 服务的是 `lib/client.js` 而非源码。

## 构建期浏览器环境

Client 代码可静态读 `process.env.DSH_CLIENT_*`，每个被引用的值都是公开产物内容（`packages/client/AGENTS.md`）。共享构建环境 helper（`scripts/client-build-environment.ts`）让 Vite、动态 tsdown bundle 与客户端 Node 半边拿到同一批构建值（`dev:web` 也会为源码 Host 启动注入它们），未设置的变量求值为 `undefined` 且不暴露动态查找或枚举。一次完整构建会向 `.dsh-build/client-build-environment.json` 写入公开值与全部 client 产物（`apps/web/dist/**/*` 与各包 `lib/client*.js{,.map}`、`lib/assets/**/*`）的摘要记录，发布打包与 built Web 测试均校验该摘要。需要在构建后改变的开关必须走 runtime configuration，而非 build-time 变量。
