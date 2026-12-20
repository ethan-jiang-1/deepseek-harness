# group 与 isolate realm

> **为什么单独有这一页**：读配置补丁或看 `mountPreset` 时，`group` 和 `isolate` 经常成对出现，结果很多人把它们混为一谈——以为放进一个 `group` 里服务就天然隔离了，或者不知道什么时候必须加 `isolate` 才能让两个并发 session 各用各的 preset 工具。实际上两件事正交：**`group` 管一串条目的生命周期成批装卸，`isolate` 管同名 `ctx` 服务向哪里解析而不污染兄弟/根节点**。分清这两个正交原语，配置多层隔离组合时才不会误漏。
>
> 核验入口：[`vendor/group/README.md`](../../../vendor/group/README.md)、[`vendor/group/src/index.ts`](../../../vendor/group/src/index.ts)、[`vendor/cordis/src/context.ts`](../../../vendor/cordis/src/context.ts)（`isolate`，`:121-125`）、[`docs/cordis-tutorial/06-composition-and-hmr.md`](../../../docs/cordis-tutorial/06-composition-and-hmr.md)（`:21`）。

![group 与 isolate](./figures/isolate-realm.svg)

## group：把一串 entry 当一个单元

`group: true` 的行，`config` 是一份子 entry 列表：

```yaml
- id: tools
  name: '@deepseek-ai/cordis-plugin-group'
  group: true
  config:
    - id: logger
      name: '@deepseek-ai/cordis-plugin-logger-console'
```

- 子 entry 的 id 用 `:` 拼在父 id 后面（`tools:logger`）——patch 打的就是这个拼出来的 id。
- group 行**自身总被视为 enabled**（它只是容器），但禁用它会让子行不再运行（`vendor/group/README.md`）。
- 产品里 `cordis:group` 不自动造 realm；`isolate` 是 entry 的配置项，实现在 `vendor/loader/src/config/isolate.ts:71`，和 group 是两个维度。

## isolate：同一个服务名，换一个实例

`ctx.isolate(name, label?)` 造一个子 ctx：名为 `name` 的服务在这棵子树里按 `label` 解析。**同一个 label 的两次 `isolate()` 共享作用域**，不同的 label 各自解析（`vendor/cordis/src/context.ts:121-125`）；和 `extend`、`intercept` 一样，它只造子 ctx，不改父（[`01-cordis-primitives-and-source-ownership.md`](./01-cordis-primitives-and-source-ownership.md) 的 Context 一节）。

教程里的口径最直观：两个 group 可以各自看到一个配置不同的 `shell` provider，互不影响（`docs/cordis-tutorial/06-composition-and-hmr.md:21`）。

## 什么时候你需要它

- **要同一进程里跑两套「同名不同实现」的子树**：例如一个子系统想用自己的 `shell` / `logger` 提供方，而不动全局的那一个——这是 isolate。
- **要一组 entry 一起装卸、一起被 patch**：这是 group。它不改变服务解析，只改变组合单元。
- **不要用它做 per-agent 隔离**：agent 的作用域是 `agent.ctx` 与 `core/scope` 的事（见 [`../../session-and-loop/00-map.md`](../../session-and-loop/00-map.md) 的 scope 说明），isolate 是配置期的子树划分，不是运行期的 per-agent 上下文。

## 插件作者视角

- 用 group 时先想清楚 id 前缀：`a:b` 会成为 patch 的稳定目标，改名前后的 patch 全部失效。
- 用 isolate 时 Consumer 代码不变——仍然 `ctx.<service>`；变的是它解析到哪个 Provider。所以「为什么我这个插件拿到的 shell 和别处不一样」的答案，通常在它被装进了哪个 isolate 子树。
- 写插件不要自己在 `apply` 里 isolate 一个全局服务：isolate 只作用于新造的子 ctx，父树看不到，你以为改了全局其实没有。
