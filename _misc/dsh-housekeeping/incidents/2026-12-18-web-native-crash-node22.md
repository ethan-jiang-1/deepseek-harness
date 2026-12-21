# 2026-12-18 · 全局 Web 原生崩溃（跑在 Node 22 上）

## 现象

- 12-18 08:05:52 起 3080 无进程监听（`lsof -nP -iTCP:3080 -sTCP:LISTEN` 为空，curl 秒拒）；用户浏览器（指向 `http://127.0.0.1:3080`）持续 reconnect 空门两天，至 12-20 晚才上报。
- 崩溃现场：`~/.dsh/web.log` 末尾为 libuv 原生栈（`uv__work_done` / `uv__async_io` / `uv__io_poll`），宿主 node 为 **v22.23.5**（pi-node 安装）。日志副本保留在 `~/.dsh/web.log.crash-1218`（`~/.dsh` 内，不入库）。
- 排查时的反例教训：同期 23:14 还观测到一次 WebSocket 1006 断连——那是**另一个 checkout 的实例（50555）被系统空闲休眠杀掉的独立事件**，与本崩溃无关；"浏览器 reconnect" 先查 `lsof` 端口归属，再谈楔死。

## 根因

- 疑似：运行在不受支持的 Node 版本上。`dsh 0.3.0-rc.4` engines 要求 `^24.22.3 || >=26.13.1`，v22.23.5 低于下限；原生栈未逐帧定位。
- 环境陷阱（这是真正要记的）：**`which dsh` 与 `node -v` 可以分属不同 nvm 前缀**。dsh 垫片在 `~/.nvm/versions/node/v24.23.0/bin/`，但 shell PATH 里 `node` 解析到更靠前的 v22.23.5（pi-node 安装），`node <垫片>` 就用 v22 跑了全局包。

## 应对

- 已做：3080 的启动一律前置 `PATH=~/.nvm/versions/node/v24.23.0/bin:$PATH`，使 `node` 与 dsh 垫片同前缀（12-20 起，所有重启均验证 `node -v` ≥ 24.22.3）。
- 已做：崩溃日志副本留存（见上）； [`../00-index.md`](../00-index.md) 的启动口径补充了前缀一致性检查。
- 方向：若 v24 下再现原生栈，按帧定位；样本可对照 `~/.dsh/web.log.crash-1218`。

## 状态

- 已解（2026-12-20 换 v24.23.0 后未再崩溃；12-21/22 的两次楔死是另一事件，见 [`2026-12-21-flood-wedge-recurrence.md`](./2026-12-21-flood-wedge-recurrence.md)）。
