# 核验基线登记

本页是本语料**唯一**的基线家（`CORPUS-CHARTER.md` §2）。各篇正文不再声明「当前基线」，统一链回本页。

判据很简单：同一基线的声明数应为 1。第 2 份起就是维护负债——每轮同步都会多一处要改，而且必然漂移成不一致。

## 当前基线

| 项 | 值 |
|---|---|
| `baseline` | `dsh-v0.3.0-rc.2`（tag commit `3c8592f5417a5cb74e52832ac656260f3a3b58ee`） |
| 登记日期 | 2026-12-15 |
| 含义 | 本轮全量重写与复核时产品树的检出口。各篇具体核验状态与外部/本机时点快照说明见下表 |

## 各篇核验状态

`status` 取值：`reverified`（已按当前 `baseline` 工作树逐条复核源码与文档路径）、`carried`（沿用早期实测读数，仅做结构整理）、`unrecorded`（未登记核验点）。

| 篇 | `verifiedAt` 时的基线 | `status` | 说明 |
|---|---|---|---|
| 01 目录组织 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 02 hooks 对比 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 03 preset 模式 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 04 根入口文档 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 06 变更落位 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 07 借鉴 DSH | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 08 插件 seam | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 10 重度用户体感 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 11 原生开发闭环 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 13 专家插件仓 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 20 Agent Note 质量 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 21 录制会话快照 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 22 规格漂移 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 23 发布物形态 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 24 插件发布与数据 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 25 Workspace | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 26 定制工作台发行 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 27 运行时编排 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 28 探针工作法 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 29 keyless 边界 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 30 Schemastery 与质量实践 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 31 Preset 长期质量 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |
| 32 质量门禁边界与防绕过 | `dsh-v0.3.0-rc.2` | needs-recheck | 按新基线重核中 |

## 版本号能写在哪

- **本页**：写当前基线，唯一一处。
- **正文引用历史 commit 作为证据**：可以，但必须明确作为历史事件（如历史提交、已归档决策记录），不得写成当前基线。
- **正文引用外部文档或本机抽样的当日读数**：可以，明确标出采样日期，不冒充仓库基线。
- **链接 URL**：一律 `blob/master/` 或 `tree/master/`；不把 tag / SHA 写进内容地址。事件与讨论永久链接（`commit/`、`pull/`、`issues/`、`discussions/`）可固定编号或 SHA。

## 版本升级时改什么

| 动作 | 做不做 |
|---|---|
| 改本页的 `baseline` 一处 | 做 |
| 逐条复核受影响结论 | **做**（这是升级的实质工作） |
| 改各篇正文里的基线副本 | 不做（不应存在） |
| 改链接里的 tag 或 SHA | 不做（链接指向 `master`） |
| 把「换了一批 URL」记成「复核完成」 | 不做（改 URL 不等于复核） |
