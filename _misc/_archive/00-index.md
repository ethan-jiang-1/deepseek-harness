# `_archive` · 使命已结束的语料归档

2026-12-22 设立。收容历史使命已结束、不再日常维护的子目录；**只进不出**——恢复某个子目录就是把它 `mv` 回 `_misc/` 顶层并更新 [`../00-index.md`](../00-index.md)。除相对链接随迁移加深一层外，内容保持原样。

| 子目录 | 原性质 | 归档理由（2026-12-22） |
|---|---|---|
| [`_references/`](./_references/00-index.md) | 冻结存档 | 外部文献原样副本，无待办；保留原样即正确做法（宪章 `_misc` 例外条款） |
| [`_scratch/`](./_scratch/00-index.md) | 可丢弃草稿本 | 已无活跃草稿；`.gitignore` 的只跟踪索引规则随迁 |
| [`_eval_harness/`](./_eval_harness/00-index.md) | 自包含评估方法 | 方法已沉淀完毕，待有新仓库体检任务时再取用 |
| [`dimagent-oauth/`](./dimagent-oauth/00-index.md) | 长期 vendor 参考 | DimAgent 插件运维稳定、日常手册使命结束；插件本体仍在 `cordis.patch.yml` 启用，运维问题需再查时回到这里 |

归档不改变各自的内容性质：`_references/` 仍按宪章视为冻结存档（引用其中的固定 SHA 是文献的一部分，不是过期链接）；`_scratch/` 正文仍不入库（`.gitignore` 已随迁至 `_archive/_scratch/` 规则）。
