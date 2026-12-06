# build 期：类型图与两族产物

> **为什么单独有这一页**：理解了声明期的 `@Remote` 装饰器后，紧接着的疑问通常是：**TypeScript 类型只在编译期存在，为什么运行时 Gateway 也能做 Zod 参数校验、浏览器客户端也能只拿 `/remote` stub 而不把整个 Node Service 实现打包进前端？** 秘密都在 build 期的 `typert` 代码生成器把编译器模型抽成了一份独立的 `TypeGraph`，再分头发出 Host 反射与 Client stub 两族产物。本页说明两族产物分别长什么样、为什么不在运行期现分析源码、以及包构建没跑完时为何会在加载期报错。
>
> 核验入口：[`docs/subsystems/typert.md`](../../../../docs/subsystems/typert.md)、[`docs/api-gateway.md`](../../../../docs/api-gateway.md)、[`packages/typert/README.md`](../../../../packages/typert/README.md)。决策记录：`.agents/notes/implemented/architecture/2026-08-02-typert-remote-method-calls.md`、`.agents/notes/implemented/architecture/2026-07-27-compiler-independent-typert-model.md`。

## 两族产物怎么来

generation 是 opt-in 且只发生在 build：包声明 export 条目、跑构建，产物出现在 `lib/`；它从不在活的 agent session 里运行（`packages/typert/generator/README.md:12`、`:28`）。整个 generator 建立在一个分离上：`WorkspaceAnalyzer` 从 face 聚合 tsconfig 播种出的 TypeScript program 读出模型，产出 `FaceModel` 与 `TypeGraph`；`FaceModelEmitter` 只消费该模型、永远拿不到 compiler 节点（`packages/typert/generator/README.md:93`）。`check` 模式对语法/语义诊断、缺失公开标注、私有跨包引用，以及模型无法无损保留的声明合并直接 fail（`packages/typert/generator/README.md:112`）。

单包发出的文件在 `docs/api-gateway.md:110-116` 有逐项归属：

| 文件 | 消费者 | 内容 |
|------|--------|------|
| `typert.host.js` | Host Loader | Host 面运行期反射、严格 invocation descriptor 与 schema 注册值 |
| `typert.host.d.ts` | Host 类型系统 | Host 面生成声明 |
| `typert.remote-client.js` | `api-remotes` | 可 mount 的 `TypertRemoteContribution`，含严格 descriptor 与运行期 codec |
| `typert.remote-client.d.ts` | Client 类型系统 | 对 `TypertRemoteNamespaceMap` 与 `TypertRemoteScopeMap` 的声明合并，加 Client-safe 类型引用 |
| `typert.remote-client.d.ts.map` | 编辑器 | 把生成的方法属性映射回 Host 包里对应的 Remote 方法声明 |

`FaceModelEmitter` 发出的可执行 JS 含受支持的 Zod schema 与 `TYPERT` contribution，声明文件里的 schema 通过包的公开导出被标成 `z.ZodType<SourceType>`；不支持的 Zod 投影以 `TypertEmitError` 指名构造失败，而不是把源码类型摊平或弱化（`packages/typert/generator/README.md:116`、`:44`）。Host 面若含 Remote 方法，额外发出 `typert.remote-client.*` 这份 Host-for-Client 投影（`packages/typert/generator/README.md:116`）。声明源映射让 `ctx.remote.goals.create` 后面的生成属性导航回 Host 源方法，编辑器不会停在生成的 `.d.ts`（`docs/api-gateway.md:116`、`:120`）。发布负载门禁校验权威格式（`scripts/publication-payload.ts:8-17`、`scripts/publication-payload.spec.ts:5-18`）：由于生成的 `./remote` 声明附带指向 Host 源码的 `sourceMappingURL` 且包同时发布 `src`，`expectedDshPackageFiles` 要求声明合法 `./remote` 导出对的包将 `lib/typert.remote-client.js`、`lib/typert.remote-client.d.ts` 与 `lib/typert.remote-client.d.ts.map` 连同 `src` 一起收入发布 `files` 清单（`scripts/check-workspace-constraints.ts:377-382`）。

**新鲜度门禁是「重跑一遍 Host 契约」而不是单独的 verify 脚本。** `scripts/` 里没有 `gen-typert` / `verify-typert`；`scripts/run-gates.ts:682-686` 定义的 `typert-contracts` gate 就是 Host 契约编译，而 `typecheck`、`lint`、`doc-typecheck` 三个消费者显式 `needs: ['typert-contracts']`，各自跑 `*:contracts-ready` 变体（`scripts/run-gates.ts:436-445`）。顺序由契约决定：Host lib 阶段先 `tsc -b tsconfig.host.json` 再 `tsdown --env.DSH_BUILD_FACE host`，generator 在该 tsdown pass 里以 Host 聚合为唯一 program 种子运行；Client lib 阶段随后消费新生成的 Remote 声明与运行期贡献，不再启动 Typert（`docs/api-gateway.md:102`、`:106`；根脚本 `package.json:26-28`）。generator 另外校验每个贡献包的 `package.json`：`./typert`、`./client/typert`，以及有 Remote 方法时的 `./remote` 必须指向精确的生成文件，`files` 必须包含它们，指错或缺失直接 fail build（`packages/typert/generator/README.md:116`、`:44`）；`scripts/check-workspace-constraints.ts:371-382` 在仓库层强制同一份 export/file 映射。改了 Remote 签名（装饰器、导出名、namespace、参数、返回值、lookup、Context、取消签名）后必须按序重跑 `pnpm run build:lib`，只改方法体不重跑（`docs/api-gateway.md:154-160`）。

**source 启动走一条显式的弱化路径。** `node --import tsx/esm` 启动的 Host 不执行 Typert compiler，但装饰器 initializer 仍把方法名与调用方式记在 Service 原型的 versioned descriptor 上，`TypertRemoteService` 或 `bindTypertRemote()` 仍提供显式绑定，所以 Gateway 能在不启动 `ts.Program` 的前提下构造弱化的临时 descriptor（`docs/api-gateway.md:138`）。该路径只从活函数解析简单参数名：命中已注册 lookup 的 `parameter` 就用其 wire 字段并在 Host 解析对象，其余参数只做无环、JSON-safe 检查；`@RemoteScope` 直接用已注册 Host Context provider 的 wire 字段（`docs/api-gateway.md:140`）。Client 端永远从最近一次生成的 `lib/typert.remote-client.*` 拿类型、codec 与注册值，并拒绝 mount 缺少严格 codec 的 SRC descriptor（`docs/api-gateway.md:142`）。
