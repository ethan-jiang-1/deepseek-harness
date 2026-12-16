#!/usr/bin/env bash
# DSH 全局安装高可靠升级脚本（0.2.2 系列专用：0.2.1 → 0.2.2-rc.5 / 0.2.2+）
#
#   ./dsh-upgrade-0.2.2.sh --dry-run                 只读全量预检（汇总所有阻断项与警告，不写任何文件）
#   ./dsh-upgrade-0.2.2.sh --to 0.2.2-rc.5           步步为营执行升级（含锁、备份、校验、冒烟与异常汇报）
#   ./dsh-upgrade-0.2.2.sh --rollback [备份目录]      回滚到指定或最近一次升级前状态（自动匹配 profile）
#   ./dsh-upgrade-0.2.2.sh --resume [备份目录]        宿主已是目标版本，只补插件与完整性阶段
#
# 设计原则：
#   1. 只改 ${DSH_HOME}（默认 ~/.dsh）与全局 npm 安装，不使用源码仓库。
#   2. 预检阶段把所有阻断项一次性查完再决定是否动文件，不走一半才撞墙。
#   3. 任何未预期异常/中断都由 ERR/INT/TERM/EXIT trap 汇报当前阶段、变更状态与精确回滚命令。
#   4. 历史 0.2.1 线升级请使用同目录下的 ./dsh-upgrade-0.2.1.sh。

# ============================================================ CONFIG
DIST_TAG="newest"
TARGET_VERSION=""
PROFILE_NAME="web"
MARKET_TARGET=""
PROVIDERS="micu openrouter zai moonshotai-cn teamorouter opencode-go yovole dimagent-oauth"
ASSUME_YES=0
BACKUP_SESSIONS=0
SKIP_PROVIDERS=0
ALLOW_INCOMPATIBLE_PLUGINS=0
FORCE_COMPAT=0
# ============================================================

set -Eeuo pipefail
umask 022

# 运行状态机（供 ERR/INT/TERM/EXIT 异常汇报与清理使用）
CURRENT_STAGE="参数解析"
MUTATION_STATE="clean" # clean | backup_created | host_stopped | host_upgraded | plugin_mutating | rolling_back | done
FAIL_REPORTED=0
SMOKE_PID=""
LOCK_DIR=""
LOCK_OWNED=0
RUN_DIR_READY=0
TEMP_FILES=()
BLOCKERS=()
WARNINGS=()

need_value() {
	local opt="$1" val="${2:-}"
	if [ -z "$val" ]; then
		printf '参数错误：%s 需要一个取值\n' "$opt" >&2
		exit 2
	fi
	case "$val" in
	-*)
		printf '参数错误：%s 缺少取值（后面跟的是 %s）\n' "$opt" "$val" >&2
		exit 2
		;;
	esac
	printf '%s' "$val"
}

usage() {
	cat <<'EOF'
DSH 全局安装高可靠升级脚本（0.2.2 系列专用）

  推荐流程：
    1) ./dsh-upgrade-0.2.2.sh --dry-run --to 0.2.2-rc.5
    2) ./dsh-upgrade-0.2.2.sh --to 0.2.2-rc.5 --backup-sessions

  常用模式（互斥）：
    默认（无模式参数）               执行完整升级（阶段 0 → 3）
    --dry-run                        只读全量预检：输出通过/警告/阻断汇总，不创建任何备份或运行目录
    --rollback [备份目录]            回滚（默认最近一次 pre-upgrade-* 备份，自动对齐 meta.txt 中的 profile）
    --resume [备份目录]              本体已是目标版本，只补插件与完整性验证阶段

  安全与行为开关：
    --backup-sessions                停机后归档 $DSH_HOME/sessions → sessions.tgz 并校验包完整性（跨 0.2.1→0.2.2 强烈推荐）
    --allow-incompatible-plugins     允许存在 SemVer 不满足目标版本的已装插件继续升级（启动将被 app-boot 禁用，需随后升级或 allow-version）
    --force-compat                   允许 cordis.patch.yml 命中 0.2.2 废弃项时仍继续（仅用于调试，常规应先清理）
    --skip-providers                 跳过阶段 2.2 的自定义 provider 存在性断言（适用于 headless/sdk 或自定义环境）
    --yes, -y                        非交互确认；仅当预检零阻断项时才继续

  临时覆盖文件头 CONFIG：
    --to 0.2.2-rc.5                  指定目标版本（需 >= 0.2.2-alpha.1；0.2.1 线请用 dsh-upgrade-0.2.1.sh）
    --dist-tag latest                指定 dist-tag（默认 newest = max(next, latest)）
    --profile web                    指定 profile（默认 web）
    --market 1.74.0                  顺带升级 dshmarket 到指定精确版本
    --providers "a b c"              覆盖 provider 核对清单（也支持 --opt=value 写法）
EOF
}

MODE="upgrade"
MODE_SET=0
PROFILE_EXPLICIT=0
GIVEN_DIR=""

set_mode() {
	local next="$1"
	if [ "$MODE_SET" = "1" ] && [ "$MODE" != "$next" ]; then
		printf '参数错误：模式参数冲突（已指定 --%s，不能同时指定 --%s）\n' "$MODE" "$next" >&2
		exit 2
	fi
	MODE="$next"
	MODE_SET=1
}

while [ "$#" -gt 0 ]; do
	case "$1" in
	--dry-run) set_mode "dry-run" ;;
	--yes | -y) ASSUME_YES=1 ;;
	--backup-sessions) BACKUP_SESSIONS=1 ;;
	--skip-providers) SKIP_PROVIDERS=1 ;;
	--allow-incompatible-plugins) ALLOW_INCOMPATIBLE_PLUGINS=1 ;;
	--force-compat) FORCE_COMPAT=1 ;;
	--to)
		TARGET_VERSION="$(need_value --to "${2:-}")"
		shift
		;;
	--to=*)
		TARGET_VERSION="$(need_value --to "${1#--to=}")"
		;;
	--dist-tag)
		DIST_TAG="$(need_value --dist-tag "${2:-}")"
		shift
		;;
	--dist-tag=*)
		DIST_TAG="$(need_value --dist-tag "${1#--dist-tag=}")"
		;;
	--profile)
		PROFILE_NAME="$(need_value --profile "${2:-}")"
		PROFILE_EXPLICIT=1
		shift
		;;
	--profile=*)
		PROFILE_NAME="$(need_value --profile "${1#--profile=}")"
		PROFILE_EXPLICIT=1
		;;
	--market)
		MARKET_TARGET="$(need_value --market "${2:-}")"
		shift
		;;
	--market=*)
		MARKET_TARGET="$(need_value --market "${1#--market=}")"
		;;
	--providers)
		PROVIDERS="$(need_value --providers "${2:-}")"
		shift
		;;
	--providers=*)
		PROVIDERS="$(need_value --providers "${1#--providers=}")"
		;;
	--resume)
		set_mode "resume"
		if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then
			GIVEN_DIR="$2"
			shift
		fi
		;;
	--resume=*)
		set_mode "resume"
		GIVEN_DIR="${1#--resume=}"
		;;
	--rollback)
		set_mode "rollback"
		if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then
			GIVEN_DIR="$2"
			shift
		fi
		;;
	--rollback=*)
		set_mode "rollback"
		GIVEN_DIR="${1#--rollback=}"
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		printf '未知参数：%s（用 --help 查看用法）\n' "$1" >&2
		exit 2
		;;
	esac
	shift
done

# 校验 profile 名称，防路径穿越或空白
if ! printf '%s' "$PROFILE_NAME" | grep -qE '^[A-Za-z0-9._-]+$' || [ "$PROFILE_NAME" = "." ] || [ "$PROFILE_NAME" = ".." ]; then
	printf '参数错误：非法的 profile 名称：%s\n' "$PROFILE_NAME" >&2
	exit 2
fi

DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
BACKUP_ROOT="$DSH_HOME_DIR/backups"
HOME_PATCH="$DSH_HOME_DIR/cordis.patch.yml"

init_profile_paths() {
	PROFILE_DIR="$DSH_HOME_DIR/profiles/$PROFILE_NAME"
	PATCH="$PROFILE_DIR/cordis.patch.yml"
	PKG="$PROFILE_DIR/package.json"
	LOCK="$PROFILE_DIR/pnpm-lock.yaml"
	WORKSPACE="$PROFILE_DIR/pnpm-workspace.yaml"
	COMPAT_FILE="$PROFILE_DIR/compatibility.json"
}
init_profile_paths

FORBIDDEN_LOG_FATAL='startup failed|Plugins waiting for services|pending \(waiting for service|TEAM_INVALID_CONFIG|is no longer supported'
FORBIDDEN_LOG_COMPAT='disabling profile plugin|incompatible with dsh'
RETIRED_BUNDLES='@deepseek-ai/dsh-experimental-agent-team-profile @deepseek-ai/dsh-experimental-schedule-bundle'

STAMP="$(date +%Y%m%d-%H%M%S)-$$"
RUN_DIR="$BACKUP_ROOT/dsh-upgrade-022-run-$STAMP"
SUMMARY="$RUN_DIR/summary.txt"
BACKUP_DIR=""
NPM_CACHE_DIR=""
DSH_BIN=""
CURRENT_VERSION=""
PREV_VERSION=""
PLUGINS_BEFORE=""
BUNDLES_BEFORE=""
HOST_ALREADY=0
PRE_PATCH_PROVIDERS=""

# ============================================================ 日志、状态与 Trap

step() {
	CURRENT_STAGE="$*"
	printf '\n\033[1m== %s\033[0m\n' "$*"
	note "STAGE: $*"
}
say() { printf '   %s\n' "$*"; }
warn() { printf '\033[33m   ! %s\033[0m\n' "$*"; }
ok() { printf '\033[32m   + %s\033[0m\n' "$*"; }
err_msg() { printf '\033[31m   x %s\033[0m\n' "$*" >&2; }

add_blocker() {
	local title="$1" hint="${2:-}"
	err_msg "[阻断] $title"
	[ -n "$hint" ] && printf '     建议：%s\n' "$hint" >&2
	BLOCKERS+=("$title${hint:+ | 建议：$hint}")
	note "BLOCKER: $title"
}

add_warning() {
	local msg="$1"
	warn "$msg"
	WARNINGS+=("$msg")
	note "WARN: $msg"
}

note() {
	if [ "$RUN_DIR_READY" = "1" ] && [ -d "$RUN_DIR" ]; then
		printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >>"$SUMMARY" 2>/dev/null || true
	fi
	return 0
}

ensure_run() {
	[ "$MODE" = "dry-run" ] && return 0
	[ "$RUN_DIR_READY" = "1" ] && return 0
	mkdir -p "$RUN_DIR"
	: >"$SUMMARY" 2>/dev/null || true
	RUN_DIR_READY=1
	note "init stamp=$STAMP mode=$MODE profile=$PROFILE_NAME dsh_home=$DSH_HOME_DIR"
}

register_temp() {
	TEMP_FILES+=("$1")
}

mutation_state_desc() {
	case "$MUTATION_STATE" in
	clean) echo "尚未修改任何文件或运行中进程（环境完全干净）" ;;
	backup_created) echo "已生成备份但尚未停机或升级本体（环境未改动）" ;;
	host_stopped) echo "已停止 dsh web，尚未覆盖本体或 profile（可直接重启 dsh web）" ;;
	host_upgraded) echo "全局本体已变更，profile 尚未全部校验完成（强烈建议核对或执行回滚）" ;;
	plugin_mutating) echo "正在修改 profile 插件依赖，可能处于半完成状态（强烈建议执行回滚）" ;;
	rolling_back) echo "回滚执行中途失败（请检查日志后手工核对 dsh --version 与 profile 文件）" ;;
	done) echo "全部阶段已完成" ;;
	*) echo "$MUTATION_STATE" ;;
	esac
}

stop_smoke_pid() {
	local pid="$SMOKE_PID"
	SMOKE_PID=""
	[ -n "$pid" ] || return 0
	if kill -0 "$pid" 2>/dev/null; then
		kill "$pid" 2>/dev/null || true
		local i=0
		while [ "$i" -lt 10 ]; do
			kill -0 "$pid" 2>/dev/null || return 0
			sleep 0.5
			i=$((i + 1))
		done
		kill -9 "$pid" 2>/dev/null || true
	fi
}

release_lock() {
	if [ "$LOCK_OWNED" = "1" ] && [ -n "$LOCK_DIR" ] && [ -d "$LOCK_DIR" ]; then
		rm -rf "$LOCK_DIR" 2>/dev/null || true
	fi
	LOCK_OWNED=0
}

cleanup_on_exit() {
	local exit_code="${1:-$?}"
	trap - EXIT
	stop_smoke_pid
	if [ "${#TEMP_FILES[@]}" -gt 0 ]; then
		local tf
		for tf in "${TEMP_FILES[@]}"; do
			[ -n "$tf" ] && rm -f "$tf" 2>/dev/null || true
		done
	fi
	release_lock
	exit "$exit_code"
}

on_err() {
	local exit_code="$1" line_no="$2" cmd="$3"
	[ "$FAIL_REPORTED" = "1" ] && exit "$exit_code"
	FAIL_REPORTED=1
	trap - ERR
	printf '\n\033[31m== 异常中断（未捕获错误）\033[0m\n' >&2
	printf '   所在阶段：%s\n' "$CURRENT_STAGE" >&2
	printf '   脚本行号：%s（退出码 %s）\n' "$line_no" "$exit_code" >&2
	printf '   失败命令：%s\n' "$cmd" >&2
	printf '   变更状态：%s\n' "$(mutation_state_desc)" >&2
	note "UNEXPECTED_ERROR stage=$CURRENT_STAGE line=$line_no code=$exit_code state=$MUTATION_STATE cmd=$cmd"
	if [ "$RUN_DIR_READY" = "1" ]; then
		printf '   运行记录：%s\n' "$RUN_DIR" >&2
	fi
	if [ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ] && [ "$MUTATION_STATE" != "clean" ] && [ "$MUTATION_STATE" != "backup_created" ]; then
		printf '   建议回滚：%s --rollback %s\n' "$0" "$BACKUP_DIR" >&2
	fi
	exit "$exit_code"
}

on_signal() {
	local sig="$1"
	FAIL_REPORTED=1
	trap - ERR
	printf '\n\033[33m== 收到中断信号（%s），正在安全清理退出\033[0m\n' "$sig" >&2
	printf '   中断阶段：%s\n' "$CURRENT_STAGE" >&2
	printf '   变更状态：%s\n' "$(mutation_state_desc)" >&2
	note "INTERRUPTED signal=$sig stage=$CURRENT_STAGE state=$MUTATION_STATE"
	if [ "$RUN_DIR_READY" = "1" ]; then
		printf '   运行记录：%s\n' "$RUN_DIR" >&2
	fi
	if [ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ] && [ "$MUTATION_STATE" != "clean" ] && [ "$MUTATION_STATE" != "backup_created" ]; then
		printf '   如需回滚：%s --rollback %s\n' "$0" "$BACKUP_DIR" >&2
	fi
	exit 130
}

trap 'cleanup_on_exit "$?"' EXIT
trap 'on_err "$?" "${BASH_LINENO[0]}" "$BASH_COMMAND"' ERR
trap 'on_signal INT' INT
trap 'on_signal TERM' TERM

fail() {
	local reason="$1" hint="${2:-}"
	FAIL_REPORTED=1
	trap - ERR
	if [ "$MODE" != "dry-run" ]; then
		ensure_run
	fi
	printf '\n\033[31m== 停止：%s\033[0m\n' "$reason" >&2
	[ -n "$hint" ] && printf '   建议：%s\n' "$hint" >&2
	printf '   所在阶段：%s\n' "$CURRENT_STAGE" >&2
	printf '   变更状态：%s\n' "$(mutation_state_desc)" >&2
	note "FAILED stage=$CURRENT_STAGE state=$MUTATION_STATE reason=$reason"
	if [ "$RUN_DIR_READY" = "1" ]; then
		printf '   运行记录：%s\n' "$RUN_DIR" >&2
	fi
	if [ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ] && [ "$MUTATION_STATE" != "clean" ] && [ "$MUTATION_STATE" != "backup_created" ]; then
		printf '   回滚命令：%s --rollback %s\n' "$0" "$BACKUP_DIR" >&2
	fi
	exit 1
}

acquire_lock() {
	[ "$MODE" = "dry-run" ] && return 0
	mkdir -p "$BACKUP_ROOT"
	LOCK_DIR="$BACKUP_ROOT/.dsh-upgrade.lock"
	if mkdir "$LOCK_DIR" 2>/dev/null; then
		LOCK_OWNED=1
		cat >"$LOCK_DIR/owner" <<EOF
pid=$$
mode=$MODE
profile=$PROFILE_NAME
stamp=$STAMP
EOF
		return 0
	fi
	local owner_pid="" owner_info=""
	if [ -f "$LOCK_DIR/owner" ]; then
		owner_pid="$(sed -n 's/^pid=//p' "$LOCK_DIR/owner" | head -1 || true)"
		owner_info="$(tr '\n' ' ' <"$LOCK_DIR/owner" || true)"
	fi
	if [ -n "$owner_pid" ] && kill -0 "$owner_pid" 2>/dev/null; then
		fail "检测到另一个升级脚本实例正在运行（PID ${owner_pid}）" \
			"锁目录：${LOCK_DIR}（${owner_info}）。请等待其结束，切勿并发升级。"
	fi
	warn "发现失效的升级锁（原进程 ${owner_pid:-未知} 已不在），正在清理并重新加锁"
	rm -rf "$LOCK_DIR"
	if mkdir "$LOCK_DIR" 2>/dev/null; then
		LOCK_OWNED=1
		cat >"$LOCK_DIR/owner" <<EOF
pid=$$
mode=$MODE
profile=$PROFILE_NAME
stamp=$STAMP
EOF
		return 0
	fi
	fail "无法获取升级互斥锁：$LOCK_DIR" "请检查 $BACKUP_ROOT 权限或并发进程。"
}

confirm() {
	[ "$ASSUME_YES" = "1" ] && return 0
	if [ ! -t 0 ]; then
		FAIL_REPORTED=1
		printf '\n\033[31m   需要交互确认「%s」，但标准输入不是终端。\033[0m\n' "$1" >&2
		printf '   请在独立交互终端重跑，或显式传入 --yes。\n' >&2
		exit 3
	fi
	printf '\n\033[36m   %s [y/N] \033[0m' "$1"
	local answer=""
	read -r answer || answer=""
	case "$answer" in
	y | Y | yes | YES) return 0 ;;
	*)
		printf '   已取消（变更状态：%s）\n' "$(mutation_state_desc)"
		exit 0
		;;
	esac
}

# ============================================================ 基础工具函数

require_cmds() {
	local missing="" c
	for c in "$@"; do
		command -v "$c" >/dev/null 2>&1 || missing="$missing $c"
	done
	if [ -n "$missing" ]; then
		fail "缺少必需的系统命令：$missing" "请确认 PATH 正常并已安装对应工具。"
	fi
}

sha_of() { shasum -a 256 "$1" | cut -d' ' -f1; }
bytes_of() { wc -c <"$1" | tr -d ' '; }
is_valid_semver() { printf '%s' "$1" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'; }

dsh_version() {
	dsh --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?' | head -1 || true
}

plugin_version() {
	node -e '
const fs = require("fs"), path = require("path");
const p = path.join(process.argv[1], "node_modules", process.argv[2], "package.json");
try {
  const v = JSON.parse(fs.readFileSync(p, "utf8")).version;
  process.stdout.write(typeof v === "string" && v ? v : "missing");
} catch {
  process.stdout.write("missing");
}
' "$PROFILE_DIR" "$1" 2>/dev/null || echo "missing"
}

profile_plugins() {
	node -e '
const fs = require("fs");
const p = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
process.stdout.write(Object.keys(p.dependencies || {}).join("\n"));
' "$PKG"
}

profile_bundles() {
	node -e '
const fs = require("fs");
const p = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
process.stdout.write((((p.dsh || {}).profile || {}).bundles || []).join("\n"));
' "$PKG"
}

is_retired_bundle() {
	local target="$1" b
	for b in $RETIRED_BUNDLES; do
		[ "$b" = "$target" ] && return 0
	done
	return 1
}

profile_has_web_app() {
	if [ "$PROFILE_NAME" = "web" ]; then
		return 0
	fi
	printf '%s\n' "$BUNDLES_BEFORE" | grep -qx -- '@deepseek-ai/dsh-web-app'
}

redact_url_token() {
	printf '%s' "$1" | sed -E 's/([?&]token=)[^&[:space:]]+/\1<redacted>/g'
}

resolve_dsh_bin() {
	local raw
	raw="$(command -v dsh 2>/dev/null || true)"
	if [ -z "$raw" ]; then
		DSH_BIN=""
		return 1
	fi
	DSH_BIN="$(cd "$(dirname "$raw")" && pwd -P)/$(basename "$raw")"
	return 0
}

# 解析可用于精确校验的 semver 包路径（复用全球 dsh 或 npm 自带 semver，避免影子实现）
resolve_semver_module() {
	node -e '
const fs = require("fs"), path = require("path");
const dshBin = process.argv[1] || "";
const npmRoot = process.argv[2] || "";
const npmBin = process.argv[3] || "";
const searchPaths = [];
if (dshBin) {
  try {
    const real = fs.realpathSync(dshBin);
    searchPaths.push(path.resolve(path.dirname(real), ".."));
  } catch {}
}
if (npmRoot) searchPaths.push(path.join(npmRoot, "@deepseek-ai", "dsh"), npmRoot);
if (npmBin) {
  try {
    const realNpm = fs.realpathSync(npmBin);
    searchPaths.push(path.resolve(path.dirname(realNpm), ".."));
  } catch {}
}
for (const base of searchPaths) {
  try {
    const resolved = require.resolve("semver", { paths: [base] });
    process.stdout.write(resolved);
    process.exit(0);
  } catch {}
}
' "$DSH_BIN" "$(npm root -g 2>/dev/null || true)" "$(command -v npm 2>/dev/null || true)" 2>/dev/null || true
}

# 检查 Node >= 24.22.3（或 26.13.1+）与 dsh/npm 全局前缀物理路径一致性（防 nvm 跨大版本装错前缀）
check_node_and_prefix() {
	local require_node24="${1:-1}"
	local node_ver npm_prefix npm_bin_real dsh_dir_real
	node_ver="$(node -v)"
	if [ "$require_node24" = "1" ]; then
		if ! node -e '
const [cur] = process.argv.slice(1);
const [m, n, p] = cur.replace(/^v/, "").split("-")[0].split(".").map(Number);
const ok = m === 24 ? (n > 22 || (n === 22 && p >= 3)) : m >= 26 && (m > 26 || n > 13 || (n === 13 && p >= 1));
if (!ok) process.exit(10);
' "$node_ver" 2>/dev/null; then
			add_blocker "0.3.0 系列要求 Node ^24.22.3 || >=26.13.1，当前为 ${node_ver}" \
				"先用 nvm 切到 24.22.3+（如 nvm install 24 && nvm use 24）或 26.13.1+，并确保当前前缀下存在全局 dsh。"
		fi
	fi

	npm_prefix="$(npm prefix -g 2>/dev/null || true)"
	if [ -z "$DSH_BIN" ]; then
		add_blocker "PATH 中找不到 dsh 可执行文件" \
			"若刚切换到 Node 24（nvm use 24），请先确认旧 Node 22 的 dsh web 已停止，再检查 PATH 或安装全局 @deepseek-ai/dsh。"
		return 0
	fi
	if [ -n "$npm_prefix" ] && [ -d "$npm_prefix/bin" ]; then
		npm_bin_real="$(cd "$npm_prefix/bin" && pwd -P)"
		dsh_dir_real="$(cd "$(dirname "$DSH_BIN")" && pwd -P)"
		if [ "$dsh_dir_real" != "$npm_bin_real" ]; then
			add_blocker "dsh 所在目录 ($dsh_dir_real) 与当前 npm 全局前缀 ($npm_bin_real) 不一致" \
				"npm i -g 会安装到 ${npm_prefix}，但 PATH 会继续命中旧前缀。请核对 nvm/PATH 或在当前前缀统一安装。"
		fi
	fi
}

check_write_permissions() {
	local npm_root parent_backup
	npm_root="$(npm root -g 2>/dev/null || true)"
	if [ -n "$npm_root" ]; then
		if [ -d "$npm_root/@deepseek-ai/dsh" ] && [ ! -w "$npm_root/@deepseek-ai/dsh" ]; then
			add_blocker "无权写入全局 dsh 安装目录：$npm_root/@deepseek-ai/dsh" \
				"请修复目录属主（不要使用 sudo 跑 npm i -g）。"
		elif [ -d "$npm_root" ] && [ ! -w "$npm_root" ]; then
			add_blocker "无权写入全局 npm node_modules：$npm_root" \
				"请修复目录权限或切换到用户级 nvm 前缀。"
		fi
	fi
	if [ -d "$PROFILE_DIR" ] && [ ! -w "$PROFILE_DIR" ]; then
		add_blocker "无权写入 profile 目录：$PROFILE_DIR" "请检查文件权限。"
	fi
	if [ -d "$BACKUP_ROOT" ]; then
		[ -w "$BACKUP_ROOT" ] || add_blocker "无权写入备份目录：$BACKUP_ROOT" "请检查目录权限。"
	else
		parent_backup="$(dirname "$BACKUP_ROOT")"
		[ -d "$parent_backup" ] && [ -w "$parent_backup" ] || add_blocker "无法创建备份目录：$BACKUP_ROOT" "请检查 $parent_backup 权限。"
	fi
}

# 匹配任意 Node 全局前缀下的 dsh <profile> / dsh --profile <profile> 进程（排除源码 tsx/bin.ts 与 shell 包装器）
dsh_profile_pids() {
	ps -Ao pid=,command= | awk -v prof="$PROFILE_NAME" -v self="$$" '
		$1 == self { next }
		$0 ~ /tsx\/esm/ || $0 ~ /apps\/cli\/src\/bin\.ts/ { next }
		$2 ~ /(^|\/)(sh|bash|zsh|grep|awk|sed|tee)$/ { next }
		{
			# 匹配全局安装的 .../bin/dsh <prof> 或 .../bin/dsh --profile <prof> 或 .../bin/dsh --profile=<prof>
			cmd = $0
			if (cmd ~ /(^|[[:space:]])\/[^[:space:]]*\/bin\/dsh([[:space:]]|$)/ || cmd ~ /(^|[[:space:]])@deepseek-ai\/dsh\/lib\/bin\.js([[:space:]]|$)/) {
				if (index(cmd, "dsh " prof " ") > 0 || cmd ~ ("dsh " prof "$") ||
				    index(cmd, "bin.js " prof " ") > 0 || cmd ~ ("bin.js " prof "$") ||
				    index(cmd, "--profile " prof " ") > 0 || cmd ~ ("--profile " prof "$") ||
				    index(cmd, "--profile=" prof " ") > 0 || cmd ~ ("--profile=" prof "$")) {
					print $1
				}
			}
		}
	' || true
}

describe_pids() {
	local pid port args
	for pid in $1; do
		args="$(ps -o command= -p "$pid" 2>/dev/null | cut -c1-120 || true)"
		port="$(lsof -nP -p "$pid" -a -iTCP -sTCP:LISTEN 2>/dev/null | awk 'NR>1 { print $9 }' | tr '\n' ' ' || true)"
		printf '   %-9s %s\n' "PID $pid" "${args:-<已退出>}"
		[ -n "${port// /}" ] && printf '   %-9s listen=%s\n' "" "$port"
		[ -n "${port// /}" ] && note "running pid=$pid listen=$port"
	done
}

ancestor_pids() {
	local pid="$PPID" guard=0
	while [ -n "$pid" ] && [ "$pid" != "0" ] && [ "$pid" != "1" ] && [ "$guard" -lt 64 ]; do
		echo "$pid"
		pid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ' || true)"
		guard=$((guard + 1))
	done
}

check_not_inside_dsh_web() {
	local target ancestor t
	target="$(dsh_profile_pids)"
	[ -z "$target" ] && return 0
	for ancestor in $(ancestor_pids); do
		for t in $target; do
			if [ "$ancestor" = "$t" ]; then
				add_blocker "当前 shell 是正在运行的全局 dsh $PROFILE_NAME (PID $t) 的后代进程" \
					"必须在独立终端（如系统 Terminal / iTerm2）里执行升级或回滚，否则停机步骤会直接杀掉当前会话。"
				return 1
			fi
		done
	done
	return 0
}

stop_all_dsh_profile() {
	local pids remaining pid i
	pids="$(dsh_profile_pids)"
	if [ -z "$pids" ]; then
		ok "没有需要停止的全局 dsh $PROFILE_NAME 进程"
		return 0
	fi
	say "正在向全局 dsh $PROFILE_NAME 发送 SIGTERM：$(printf '%s' "$pids" | tr '\n' ' ')"
	for pid in $pids; do kill "$pid" 2>/dev/null || true; done
	remaining=""
	for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
		remaining="$(dsh_profile_pids)"
		[ -z "$remaining" ] && break
		sleep 1
	done
	if [ -n "$remaining" ]; then
		warn "SIGTERM 15 秒后仍存活：$(printf '%s' "$remaining" | tr '\n' ' ')，升级为 SIGKILL"
		for pid in $remaining; do kill -9 "$pid" 2>/dev/null || true; done
		sleep 2
		remaining="$(dsh_profile_pids)"
	fi
	if [ -n "$remaining" ]; then
		fail "仍有全局 dsh $PROFILE_NAME 进程未能停止：$(printf '%s' "$remaining" | tr '\n' ' ')" \
			"若它由 launchd / pm2 / 外部守护进程自动拉起，请先停掉守护服务再重试。"
	fi
	ok "全局 dsh $PROFILE_NAME 进程已全部停止"
}

probe_npm_cache() {
	local log
	log="$(mktemp -t dsh-upgrade-cache-probe)"
	register_temp "$log"
	if npm view @deepseek-ai/dsh version >/dev/null 2>"$log"; then
		return 0
	fi
	if grep -qE "EPERM|_cacache" "$log"; then
		add_warning "默认 npm 缓存存在属主/权限异常，本次后续 npm 命令改用备用缓存 $HOME/.npm-cache-dsh（不使用 sudo）"
		NPM_CACHE_DIR="$HOME/.npm-cache-dsh"
	else
		local first_err
		first_err="$(grep -m1 -E 'npm error|ERR!|EAI_AGAIN|ENOTFOUND|ETIMEDOUT|ECONNREFUSED|404|403' "$log" 2>/dev/null || head -n 1 "$log" 2>/dev/null || true)"
		add_warning "npm registry 探测异常（${first_err:-未知错误}）；请检查网络、代理或 npm registry 配置"
	fi
	if [ "$RUN_DIR_READY" = "1" ] && [ -d "$RUN_DIR" ]; then
		cp "$log" "$RUN_DIR/npm-cache-probe.log" 2>/dev/null || true
	fi
	return 0
}

npm_view() {
	if [ -n "$NPM_CACHE_DIR" ]; then
		npm view "$@" --cache "$NPM_CACHE_DIR"
	else
		npm view "$@"
	fi
}

npm_install_host() {
	ensure_run
	local version="$1" log="$RUN_DIR/npm-install.log" status
	say "执行：npm i -g @deepseek-ai/dsh@$version"
	set +e
	if [ -n "$NPM_CACHE_DIR" ]; then
		npm i -g "@deepseek-ai/dsh@$version" --cache "$NPM_CACHE_DIR" 2>&1 | tee "$log"
	else
		npm i -g "@deepseek-ai/dsh@$version" 2>&1 | tee "$log"
	fi
	status="${PIPESTATUS[0]}"
	set -e
	[ "$status" -eq 0 ] && return 0
	if [ -z "$NPM_CACHE_DIR" ] && grep -qE "EPERM|_cacache" "$log"; then
		warn "npm 缓存属主异常，自动切换备用缓存 $HOME/.npm-cache-dsh 重试一次（不使用 sudo）"
		NPM_CACHE_DIR="$HOME/.npm-cache-dsh"
		set +e
		npm i -g "@deepseek-ai/dsh@$version" --cache "$NPM_CACHE_DIR" 2>&1 | tee -a "$log"
		status="${PIPESTATUS[0]}"
		set -e
		[ "$status" -eq 0 ] && return 0
	fi
	err_msg "npm i -g @deepseek-ai/dsh@${version} 失败（退出码 ${status}），末尾日志："
	tail -n 20 "$log" >&2 || true
	return "$status"
}

latest_backup() {
	[ -d "$BACKUP_ROOT" ] || return 0
	local d
	while IFS= read -r d; do
		if [ -f "$d/meta.txt" ]; then
			printf '%s\n' "$d"
			return 0
		fi
	done < <(find "$BACKUP_ROOT" -maxdepth 1 -name 'pre-upgrade-*' -type d 2>/dev/null | sort -r)
	return 0
}

resolve_target() {
	if [ -n "$TARGET_VERSION" ] && ! is_valid_semver "$TARGET_VERSION"; then
		fail "指定的目标版本号不合法：$TARGET_VERSION" "期望形如 0.2.2-rc.5 或 0.2.2。"
	fi
	if [ -n "$TARGET_VERSION" ]; then
		say "目标版本（显式指定）  ${TARGET_VERSION}"
	else
		local tag="$DIST_TAG" resolved=""
		if [ "$tag" = "newest" ]; then
			resolved="$(npm_view @deepseek-ai/dsh dist-tags --json 2>/dev/null |
				node -e '
					const raw = require("fs").readFileSync(0, "utf8");
					let data = {};
					try { data = JSON.parse(raw || "{}"); } catch {}
					const cand = [data.next, data.latest].filter(v => typeof v === "string" && /^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$/.test(v));
					const parse = v => {
						const idx = v.indexOf("-");
						const core = (idx === -1 ? v : v.slice(0, idx)).split(".").map(Number);
						const pre = idx === -1 ? null : v.slice(idx + 1).split(".");
						return { core, pre };
					};
					const cmp = (a, b) => {
						const pa = parse(a), pb = parse(b);
						for (let i = 0; i < 3; i++) if (pa.core[i] !== pb.core[i]) return pa.core[i] - pb.core[i];
						if (!pa.pre && !pb.pre) return 0;
						if (!pa.pre) return 1;
						if (!pb.pre) return -1;
						for (let i = 0; i < Math.max(pa.pre.length, pb.pre.length); i++) {
							const x = pa.pre[i], y = pb.pre[i];
							if (x === undefined) return -1;
							if (y === undefined) return 1;
							const nx = /^\d+$/.test(x) ? Number(x) : null;
							const ny = /^\d+$/.test(y) ? Number(y) : null;
							if (nx !== null && ny !== null) { if (nx !== ny) return nx - ny; continue; }
							if (nx !== null) return -1;
							if (ny !== null) return 1;
							if (x !== y) return x < y ? -1 : 1;
						}
						return 0;
					};
					if (cand.length) {
						cand.sort(cmp);
						process.stdout.write(cand[cand.length - 1]);
					}
				' || true)"
		else
			resolved="$(npm_view @deepseek-ai/dsh "dist-tags.$tag" 2>/dev/null || true)"
			resolved="$(printf %s "$resolved" | head -1 | tr -d '"[:space:]')"
		fi
		if [ -z "$resolved" ]; then
			say "当前 registry 上的 dist-tags："
			npm_view @deepseek-ai/dsh dist-tags --json 2>/dev/null >&2 || true
			add_blocker "无法从 npm registry 解析目标版本（dist-tag=${tag}）" \
				"请检查网络连接，或用 --to <版本号>（如 --to 0.2.2-rc.5）显式指定。"
			return 1
		fi
		TARGET_VERSION="$resolved"
		if ! is_valid_semver "$TARGET_VERSION"; then
			add_blocker "registry 返回的不是合法 SemVer：$TARGET_VERSION" "请改用 --to <版本号> 显式指定。"
			return 1
		fi
		say "目标版本（dist-tag ${tag}）  $TARGET_VERSION"
	fi

	# 版本线守卫：0.1.x / 0.2.1 应走历史脚本；>= 0.2.3 提醒核对新版脚本
	local line_flag
	line_flag="$(node -e '
const [m, n] = process.argv[1].split("-")[0].split(".").map(Number);
if (m === 0 && n < 2) console.log("old");
else if (m === 0 && n === 2) {
  const patch = Number(process.argv[1].split("-")[0].split(".")[2]);
  if (patch < 2) console.log("old");
  else if (patch > 2) console.log("newer");
  else console.log("ok");
} else {
  console.log("newer");
}
' "$TARGET_VERSION")"
	if [ "$line_flag" = "old" ]; then
		add_blocker "目标版本 ${TARGET_VERSION} 属于 0.2.1 或更早版本线" \
			"请改用同目录下的 ./dsh-upgrade-0.2.1.sh。"
	elif [ "$line_flag" = "newer" ]; then
		add_warning "目标版本 ${TARGET_VERSION} 已超出 0.2.2 系列，请确认是否有更新版本的专用升级脚本或新破坏性变更"
	fi
}

# 用与 app-boot/src/plugin-compatibility.ts 完全一致的规则评估已装插件对 TARGET_VERSION 的兼容性
scan_plugins_022_compat() {
	local semver_path report_out incompat_list="" line status name ver detail
	semver_path="$(resolve_semver_module)"
	if [ -z "$semver_path" ]; then
		add_warning "未找到可复用的 semver 包，阶段 0.2 将只打印声明摘要，无法做精确 SemVer 判定"
	fi

	report_out="$(node -e '
const fs = require("fs"), path = require("path");
const [profileDir, targetVersion, compatPath, semverPath, marketTarget] = process.argv.slice(1);
let semver = null;
if (semverPath) {
  try { semver = require(semverPath); } catch {}
}
const pkg = JSON.parse(fs.readFileSync(path.join(profileDir, "package.json"), "utf8"));
let exemptions = {};
if (fs.existsSync(compatPath)) {
  try {
    const raw = JSON.parse(fs.readFileSync(compatPath, "utf8"));
    if (raw && typeof raw === "object" && !Array.isArray(raw)) exemptions = raw;
  } catch {
    console.log("WARN_COMPAT\tcompatibility.json 解析失败（JSON 损坏）");
  }
}
const deps = Object.keys(pkg.dependencies || {});
for (const name of deps) {
  const mPath = path.join(profileDir, "node_modules", name, "package.json");
  if (!fs.existsSync(mPath)) {
    console.log(`MISSING\t${name}\tmissing\t目录不存在`);
    continue;
  }
  const m = JSON.parse(fs.readFileSync(mPath, "utf8"));
  const ver = typeof m.version === "string" ? m.version : "unknown";
  if (name === "dshmarket" && marketTarget) {
    console.log(`UPGRADING\t${name}\t${ver}\t将由 --market 升级至 ${marketTarget}（阶段 0.4 校验新版兼容性）`);
    continue;
  }
  const engines = m.engines && typeof m.engines === "object" ? m.engines : {};
  const peers = m.peerDependencies && typeof m.peerDependencies === "object" ? m.peerDependencies : {};
  const hasEngineDsh = Object.prototype.hasOwnProperty.call(engines, "dsh");
  const dshPeers = Object.entries(peers).filter(([k]) => k === "@deepseek-ai/dsh" || k.startsWith("@deepseek-ai/dsh-"));
  if (!hasEngineDsh && dshPeers.length === 0) {
    console.log(`OK\t${name}\t${ver}\t无 dsh 版本约束`);
    continue;
  }
  if (!semver || !targetVersion) {
    const summary = hasEngineDsh ? `engines.dsh=${engines.dsh}` : `peers(${dshPeers.length}): ${dshPeers.slice(0,2).map(([k,v])=>k+"@"+v).join(", ")}`;
    console.log(`UNKNOWN\t${name}\t${ver}\t${summary}`);
    continue;
  }
  const unmet = [];
  const checkRange = (range) => typeof range === "string" && range.trim() !== "" && semver.satisfies(targetVersion, range, { includePrerelease: true });
  if (hasEngineDsh) {
    if (!checkRange(engines.dsh)) unmet.push(`engines.dsh=${engines.dsh}`);
  } else {
    for (const [k, range] of dshPeers) {
      const req = (range === "workspace:^" || range === "workspace:~" || range === "workspace:*") ? targetVersion : range;
      if (!checkRange(req)) unmet.push(`${k}@${range}`);
    }
  }
  if (unmet.length === 0) {
    const summary = hasEngineDsh ? `engines.dsh=${engines.dsh}` : `全部 ${dshPeers.length} 个 dsh peer 满足`;
    console.log(`OK\t${name}\t${ver}\t${summary}`);
  } else {
    const key = `${name}@${ver}`;
    const list = Array.isArray(exemptions[key]) ? exemptions[key] : [];
    const exempted = list.includes(targetVersion);
    const preview = unmet.slice(0, 3).join(", ") + (unmet.length > 3 ? ` 等共 ${unmet.length} 项` : "");
    console.log(`${exempted ? "EXEMPT" : "INCOMPAT"}\t${name}\t${ver}\t不满足 ${targetVersion}: ${preview}`);
  }
}
' "$PROFILE_DIR" "$TARGET_VERSION" "$COMPAT_FILE" "$semver_path" "$MARKET_TARGET")"

	while IFS=$'\t' read -r status name ver detail; do
		[ -n "$status" ] || continue
		case "$status" in
		WARN_COMPAT)
			add_warning "$name"
			;;
		OK)
			printf '   \033[32m[OK]\033[0m       %-36s %-10s %s\n' "$name" "$ver" "$detail"
			;;
		UPGRADING)
			printf '   \033[36m[UPGRADE]\033[0m  %-36s %-10s %s\n' "$name" "$ver" "$detail"
			;;
		EXEMPT)
			printf '   \033[33m[EXEMPT]\033[0m   %-36s %-10s %s（已有 compatibility.json 豁免）\n' "$name" "$ver" "$detail"
			add_warning "插件 ${name}@${ver} 依赖 compatibility.json 豁免运行在 ${TARGET_VERSION}，请实机验收"
			;;
		UNKNOWN)
			printf '   \033[33m[CHECK]\033[0m    %-36s %-10s %s\n' "$name" "$ver" "$detail"
			;;
		INCOMPAT)
			printf '   \033[31m[INCOMPAT]\033[0m %-36s %-10s %s\n' "$name" "$ver" "$detail"
			incompat_list="${incompat_list}${name}@${ver} "
			;;
		MISSING)
			printf '   \033[31m[MISSING]\033[0m  %-36s %-10s %s\n' "$name" "$ver" "$detail"
			;;
		esac
	done <<<"$report_out"

	if [ -n "$incompat_list" ]; then
		local hint_cmds="" pkg_at_ver
		for pkg_at_ver in $incompat_list; do
			hint_cmds="${hint_cmds}dsh plugin --profile $PROFILE_NAME allow-version $pkg_at_ver --dsh-version $TARGET_VERSION --accept-risk; "
		done
		if [ "$ALLOW_INCOMPATIBLE_PLUGINS" = "1" ]; then
			add_warning "已通过 --allow-incompatible-plugins 放行不兼容插件：${incompat_list}（启动时将被 app-boot 禁用，升级后请升级这些插件或显式豁免）"
		else
			add_blocker "以下已装插件的 SemVer 声明不满足 ${TARGET_VERSION}，升级后会被 app-boot 启动禁用：${incompat_list}" \
				"方案 A（推荐）：先确认这些插件是否有支持 0.2.2 的新版；方案 B：加 --allow-incompatible-plugins 先升本体，升完后再升级插件或按需豁免（${hint_cmds%%; }）"
		fi
	fi

	if [ -f "$COMPAT_FILE" ]; then
		local existing_exempt_count
		existing_exempt_count="$(node -e '
const fs = require("fs");
try {
  const d = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
  process.stdout.write(String(Object.keys(d || {}).length));
} catch { process.stdout.write("invalid"); }
' "$COMPAT_FILE")"
		say "compatibility.json 现有豁免条目：${existing_exempt_count}（注意：旧 DSH 版本的豁免不会自动继承到 ${TARGET_VERSION}）"
	fi
	add_warning "即使 SemVer 声明通过，0.2.2 删改了 UI/Context/Tools/Team 接口；升级后务必按 04-runbook-0.2.2.md 实机验收每个已装插件"
}

# 扫描 profile / home 的 cordis.patch.yml、package.json 及环境变量中已知的 0.2.2 废弃项（忽略纯注释行）
scan_patch_022_compat() {
	local file="$1" label="$2" hits=""
	[ -f "$file" ] || return 0
	hits="$(awk '
		/^[[:space:]]*#/ { next }
		{
			line = $0
			sub(/[[:space:]]+#.*$/, "", line)
			if (line ~ /dsh-experimental-(agent-team|tool-agent-team|client-ui-agent-team|agent-team-profile)|dsh-office-to-pdf|dsh-deepseek-account-platform|dsh-api-account-controller|dsh-web-search-(exa|perplexity)|ui-deepseek-model-label-1017|maxMembers[[:space:]]*:|maxMessageBytes[[:space:]]*:|disposalTimeoutMs[[:space:]]*:|freshProvider[[:space:]]*:|forkProvider[[:space:]]*:|maxParallelSubCalls[[:space:]]*:/) {
				printf "%d:%s\n", NR, $0
			}
		}
	' "$file" || true)"
	if [ -n "$hits" ]; then
		printf '   命中详情（%s）：\n' "$label" >&2
		printf '%s\n' "$hits" | sed 's/^/     /' >&2
		note "patch_022_hits($label)=yes"
		if [ "$FORCE_COMPAT" = "1" ]; then
			add_warning "${label} 命中 0.2.2 已删除包或已拒绝配置键（已由 --force-compat 放行）"
		else
			add_blocker "${label} 命中 0.2.2 已删除包或已拒绝配置键，直接启动 0.2.2 将报错" \
				"按 _misc/plugin-migration-0.2.1-to-0.2.2/00-index.md 清理后再升级（若执意调试可加 --force-compat）。"
		fi
	else
		ok "${label} 未命中已知 0.2.2 废弃包名或已拒绝配置键"
	fi

	# 额外提示：若 patch 里引用了 dsh-tools 且包含 mode:，或者引用了 tool-agent-team 且包含 interrupt:
	if awk '!/^[[:space:]]*#/ && /dsh-tools/' "$file" | grep -q . && awk '!/^[[:space:]]*#/ && /^[[:space:]]+mode[[:space:]]*:/' "$file" | grep -q .; then
		add_warning "${label} 同时出现 dsh-tools 与 mode: 字段——0.2.2 的 dsh-tools 已拒绝 mode 配置，请核对是否属于 dsh-tools"
	fi
}

scan_env_022_compat() {
	if [ -n "${DSH_TOOLS_MODE:-}" ]; then
		add_warning "当前环境变量设置了 DSH_TOOLS_MODE=${DSH_TOOLS_MODE}，0.2.2 已移除该开关（改用 tool-executor-native/ptc 插件）"
	fi
	if [ -f "$DSH_HOME_DIR/.env" ] && grep -qE '^[[:space:]]*DSH_TOOLS_MODE=' "$DSH_HOME_DIR/.env"; then
		add_warning "$DSH_HOME_DIR/.env 中设置了 DSH_TOOLS_MODE，0.2.2 已不再读取它"
	fi
}

# 阶段 0.4：验证目标版本（主机 + 可选 dshmarket）在 registry 上真实存在并核对 engines.node / peer 兼容
verify_registry_targets() {
	local dsh_meta_json dsh_reg_ver dsh_node_req semver_path
	dsh_meta_json="$(npm_view "@deepseek-ai/dsh@$TARGET_VERSION" version engines --json 2>/dev/null || true)"
	if [ -z "$dsh_meta_json" ]; then
		add_blocker "npm registry 上查不到 @deepseek-ai/dsh@${TARGET_VERSION}" \
			"请确认版本号拼写、网络/代理状态或 npm registry 配置。"
		return 1
	fi
	semver_path="$(resolve_semver_module)"
	read -r dsh_reg_ver dsh_node_req < <(node -e '
const raw = process.argv[1];
let d = {};
try { d = JSON.parse(raw); } catch {}
if (Array.isArray(d)) d = d[d.length - 1] || {};
const v = typeof d === "string" ? d : (d.version || "");
const nodeReq = (d && d.engines && d.engines.node) ? String(d.engines.node) : "";
console.log(`${v}\t${nodeReq}`);
' "$dsh_meta_json" | awk -F'\t' '{ print ($1 == "" ? "-" : $1), ($2 == "" ? "-" : $2) }')

	if [ "$dsh_reg_ver" != "$TARGET_VERSION" ]; then
		add_blocker "registry 返回的版本 (${dsh_reg_ver}) 与目标 (${TARGET_VERSION}) 不一致" \
			"请检查 npm registry 缓存或换用精确版本号。"
	else
		say "@deepseek-ai/dsh@${TARGET_VERSION}  已确认存在（engines.node=${dsh_node_req}）"
		note "registry dsh=$dsh_reg_ver engines.node=$dsh_node_req"
		if [ "$dsh_node_req" != "-" ] && [ -n "$semver_path" ]; then
			if ! node -e '
const semver = require(process.argv[1]);
const cur = process.argv[2].replace(/^v/, "");
const req = process.argv[3];
if (!semver.satisfies(cur, req, { includePrerelease: true })) process.exit(1);
' "$semver_path" "$(node -v)" "$dsh_node_req" 2>/dev/null; then
				add_blocker "当前 Node $(node -v) 不满足 @deepseek-ai/dsh@${TARGET_VERSION} 的 engines.node (${dsh_node_req})" \
					"请先切换到满足 ${dsh_node_req} 的 Node 版本。"
			fi
		fi
	fi

	if [ -n "$MARKET_TARGET" ]; then
		if ! is_valid_semver "$MARKET_TARGET"; then
			add_blocker "--market 的版本号不合法：${MARKET_TARGET}" "期望精确版本号（如 1.74.0）。"
			return 1
		fi
		local market_json market_ver market_compat_res
		market_json="$(npm_view "dshmarket@$MARKET_TARGET" version engines peerDependencies --json 2>/dev/null || true)"
		if [ -z "$market_json" ]; then
			add_blocker "npm registry 上查不到 dshmarket@${MARKET_TARGET}" "请检查版本号或 registry。"
			return 1
		fi
		market_compat_res="$(node -e '
const raw = process.argv[1], target = process.argv[2], semverPath = process.argv[3];
let d = {};
try { d = JSON.parse(raw); } catch {}
if (Array.isArray(d)) d = d[d.length - 1] || {};
const v = typeof d === "string" ? d : (d.version || "");
let status = "OK", detail = "";
if (semverPath && target && d && typeof d === "object") {
  const semver = require(semverPath);
  const check = r => typeof r === "string" && r.trim() !== "" && semver.satisfies(target, r, { includePrerelease: true });
  const engines = d.engines || {};
  const peers = d.peerDependencies || {};
  const unmet = [];
  if (Object.prototype.hasOwnProperty.call(engines, "dsh")) {
    if (!check(engines.dsh)) unmet.push(`engines.dsh=${engines.dsh}`);
  } else {
    for (const [k, r] of Object.entries(peers)) {
      if (k !== "@deepseek-ai/dsh" && !k.startsWith("@deepseek-ai/dsh-")) continue;
      if (!check(r)) unmet.push(`${k}@${r}`);
    }
  }
  if (unmet.length) { status = "INCOMPAT"; detail = unmet.join(", "); }
}
console.log(`${v}\t${status}\t${detail}`);
' "$market_json" "$TARGET_VERSION" "$semver_path")"
		IFS=$'\t' read -r market_ver m_status m_detail <<<"$market_compat_res"
		if [ "$market_ver" != "$MARKET_TARGET" ]; then
			add_blocker "registry 查到的 dshmarket 版本 (${market_ver:-空}) 与期望 (${MARKET_TARGET}) 不符"
		else
			say "dshmarket@${MARKET_TARGET}  已确认存在（对 ${TARGET_VERSION} 兼容性：${m_status}）"
			if [ "$m_status" = "INCOMPAT" ]; then
				if [ "$ALLOW_INCOMPATIBLE_PLUGINS" = "1" ]; then
					add_warning "目标 dshmarket@${MARKET_TARGET} 的声明不满足 ${TARGET_VERSION}（${m_detail}），已由 --allow-incompatible-plugins 放行"
				else
					add_blocker "目标 dshmarket@${MARKET_TARGET} 的声明不满足 ${TARGET_VERSION}（${m_detail}）" \
						"请换用支持 ${TARGET_VERSION} 的 dshmarket 版本，或去掉 --market。"
				fi
			fi
		fi
	else
		say "dshmarket 不动（未给 --market）"
	fi
}

# 检查 --backup-sessions 所需磁盘空间（避免 tar 途中把磁盘写满）
check_sessions_disk_space() {
	[ "$BACKUP_SESSIONS" = "1" ] || return 0
	local sessions_dir="$DSH_HOME_DIR/sessions"
	if [ ! -d "$sessions_dir" ]; then
		add_warning "已指定 --backup-sessions，但 $sessions_dir 不存在，停机后将跳过归档"
		return 0
	fi
	local sess_kb avail_kb check_dir
	sess_kb="$(du -sk "$sessions_dir" 2>/dev/null | awk '{print $1}' || echo 0)"
	check_dir="$BACKUP_ROOT"
	[ -d "$check_dir" ] || check_dir="$(dirname "$BACKUP_ROOT")"
	avail_kb="$(df -Pk "$check_dir" 2>/dev/null | awk 'NR==2 {print $4}' || echo 0)"
	say "sessions 目录体积约 $((sess_kb / 1024)) MB，目标磁盘剩余约 $((avail_kb / 1024)) MB"
	# 预留 sessions 原体积 + 512MB 安全余量（gzip 压缩后通常更小，这里按最保守 1:1 预留）
	local need_kb=$((sess_kb + 524288))
	if [ "$avail_kb" -gt 0 ] && [ "$avail_kb" -lt "$need_kb" ]; then
		add_blocker "磁盘可用空间不足以安全归档 sessions（剩余 $((avail_kb / 1024)) MB < 预留需求 $((need_kb / 1024)) MB）" \
			"请清理旧备份或释放磁盘空间后再带 --backup-sessions 运行。"
	elif [ "$sess_kb" -gt 1048576 ]; then
		add_warning "sessions 目录超过 1 GB，停机后归档校验可能需要数十秒，请耐心等待"
	fi
}

# 原子写 meta.txt
write_meta() {
	local dir="$1" has_compat="$2" has_sessions="$3"
	local tmp="$dir/meta.txt.tmp"
	cat >"$tmp" <<EOF
script_line=0.2.2
profile=$PROFILE_NAME
dsh_home=$DSH_HOME_DIR
prev_version=$PREV_VERSION
target_version=$TARGET_VERSION
market_target=$MARKET_TARGET
node_version=$(node -v)
stamp=$STAMP
created=$(date -u +%Y-%m-%dT%H:%M:%SZ)
host=$(uname -s)
dsh_bin=$DSH_BIN
has_compatibility_json=$has_compat
has_sessions_backup=$has_sessions
plugins=$(printf '%s' "$PLUGINS_BEFORE" | tr '\n' ' ')
bundles=$(printf '%s' "$BUNDLES_BEFORE" | tr '\n' ' ')
EOF
	mv "$tmp" "$dir/meta.txt"
}

read_meta() {
	local f="$1/meta.txt"
	[ -f "$f" ] || return 1
	PREV_VERSION="$(sed -n 's/^prev_version=//p' "$f" | head -1 || true)"
	META_PROFILE="$(sed -n 's/^profile=//p' "$f" | head -1 || true)"
	META_HAS_COMPAT="$(sed -n 's/^has_compatibility_json=//p' "$f" | head -1 || true)"
	META_HAS_SESSIONS="$(sed -n 's/^has_sessions_backup=//p' "$f" | head -1 || true)"
	[ -n "$PREV_VERSION" ]
}

# 统一 --dump-config 校验（升级后、插件变更后、回滚后都可复用）
verify_dump_config() {
	local tag="$1" check_providers="${2:-1}"
	local yml="$RUN_DIR/config-${tag}.yml"
	local err="$RUN_DIR/config-${tag}.err"
	local status
	set +e
	dsh --profile "$PROFILE_NAME" --dump-config >"$yml" 2>"$err"
	status="$?"
	set -e
	local lines
	lines="$(wc -l <"$yml" | tr -d ' ')"
	say "dsh --profile $PROFILE_NAME --dump-config  exit=$status  yaml_lines=$lines"
	if [ "$status" -ne 0 ]; then
		[ -s "$err" ] && {
			err_msg "stderr 内容："
			tail -n 25 "$err" >&2
		}
		fail "--dump-config 退出码 ${status}（${tag}）" "详见 ${err}；建议检查配置或先回滚。"
	fi
	if [ ! -s "$yml" ]; then
		[ -s "$err" ] && tail -n 25 "$err" >&2
		fail "--dump-config 输出为空（${tag}）" "详见 ${err}；建议先回滚。"
	fi
	if [ -s "$err" ] && grep -qiE "failed to load|cannot|error:|err_|team_invalid_config|is no longer supported|unmatched patch target" "$err"; then
		err_msg "--dump-config stderr 命中异常关键字："
		cat "$err" >&2
		fail "--dump-config 报解析/废弃配置/未命中 patch 错误（${tag}）" "详见 ${err}；请修复 cordis.patch.yml 或先回滚。"
	fi
	if [ "$check_providers" = "1" ] && [ "$SKIP_PROVIDERS" != "1" ] && [ -n "${PROVIDERS// /}" ]; then
		local missing="" provider count=0
		for provider in $PROVIDERS; do
			count=$((count + 1))
			grep -Fq -- "$provider" "$yml" || missing="$missing $provider"
		done
		if [ -n "$missing" ]; then
			fail "组合后的配置里找不到 provider:${missing}（${tag}）" \
				"详见 ${yml}；若本机确实不配置这些 provider，可传 --providers \"...\" 或 --skip-providers。"
		fi
		ok "配置组合通过，${count} 个 provider 条目均存在"
	else
		ok "配置组合通过（已跳过 provider 清单断言）"
	fi
}

# 统一 Web 真实启动冒烟（验证监听、稳定性、可选 HTTP 探活、日志关键字并干净停机）
run_web_smoke() {
	local tag="$1"
	local log="$RUN_DIR/smoke-${tag}.log"
	if ! profile_has_web_app; then
		say "当前 profile ($PROFILE_NAME) 未挂载 @deepseek-ai/dsh-web-app，跳过 Web 服务启动冒烟"
		return 0
	fi
	say "后台启动冒烟：dsh --profile $PROFILE_NAME --no-open"
	dsh --profile "$PROFILE_NAME" --no-open >"$log" 2>&1 &
	SMOKE_PID=$!

	local raw_url="" safe_url="" i
	for ((i = 1; i <= 45; i++)); do
		raw_url="$(grep -oE 'dsh web: https?://[^[:space:]]+' "$log" 2>/dev/null | head -1 || true)"
		[ -n "$raw_url" ] && break
		if ! kill -0 "$SMOKE_PID" 2>/dev/null; then
			break
		fi
		sleep 2
	done

	if [ -z "$raw_url" ]; then
		local diag_file=""
		diag_file="$(grep -oE 'Full diagnostics: .*' "$log" 2>/dev/null | head -1 || true)"
		err_msg "冒烟失败（90 秒内未打印访问地址），末尾 40 行日志："
		tail -n 40 "$log" >&2 || true
		[ -n "$diag_file" ] && err_msg "$diag_file"
		stop_smoke_pid
		fail "启动冒烟失败（${tag}）：未见监听地址" "完整日志见 ${log}；建议立即回滚。"
	fi

	safe_url="$(redact_url_token "$raw_url")"
	say "监听就绪：$safe_url"
	note "smoke(${tag}) url=$safe_url"

	# 稳定驻留 4 秒并确认进程没有在打印 URL 后立即崩溃
	for ((i = 1; i <= 4; i++)); do
		if ! kill -0 "$SMOKE_PID" 2>/dev/null; then
			err_msg "dsh web 在打印 URL 后意外退出！末尾日志："
			tail -n 30 "$log" >&2 || true
			SMOKE_PID=""
			fail "启动冒烟失败（${tag}）：进程启动后崩溃" "完整日志见 ${log}；建议立即回滚。"
		fi
		sleep 1
	done

	# 轻量 HTTP 探活（仅对本机 http://127.0.0.1 或 http://localhost 探测根路径，不把 token 传入命令行）
	local base_url
	base_url="$(printf '%s' "$raw_url" | sed -E 's/^dsh web:[[:space:]]*//; s/\?.*$//')"
	if command -v curl >/dev/null 2>&1 && printf '%s' "$base_url" | grep -qE '^http://(127\.0\.0\.1|localhost)(:[0-9]+)?(/.*)?$'; then
		local http_code
		http_code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 "$base_url" 2>/dev/null || echo "000")"
		say "HTTP 探活 $base_url -> status=$http_code"
		note "smoke(${tag}) http=$http_code"
		if [ "$http_code" = "000" ] || [ "$http_code" -ge 500 ] 2>/dev/null; then
			stop_smoke_pid
			fail "HTTP 探活异常（status=${http_code}，${tag}）" "完整日志见 ${log}；建议先回滚。"
		fi
	fi

	# 致命启动日志关键字（永远不允许）
	if grep -qE "$FORBIDDEN_LOG_FATAL" "$log"; then
		err_msg "冒烟日志命中致命错误关键字："
		grep -nE "$FORBIDDEN_LOG_FATAL" "$log" >&2 || true
		stop_smoke_pid
		fail "启动日志出现致命错误（${tag}）" "详见 ${log}；请核对配置/插件或立即回滚。"
	fi

	# 插件版本不兼容/被禁用关键字（仅在显式 --allow-incompatible-plugins 时降级为强警告）
	if grep -qE "$FORBIDDEN_LOG_COMPAT" "$log"; then
		if [ "$ALLOW_INCOMPATIBLE_PLUGINS" = "1" ]; then
			add_warning "冒烟日志检测到被禁用的不兼容插件（已按 --allow-incompatible-plugins 放行，请升级后处理）："
			grep -nE "$FORBIDDEN_LOG_COMPAT" "$log" | sed 's/^/     /' >&2 || true
		else
			err_msg "冒烟日志检测到插件被禁用/版本不兼容："
			grep -nE "$FORBIDDEN_LOG_COMPAT" "$log" >&2 || true
			stop_smoke_pid
			fail "启动日志出现插件禁用/不兼容（${tag}）" \
				"详见 ${log}；请升级对应插件、豁免后重试，或立即回滚。"
		fi
	fi

	stop_smoke_pid
	stop_all_dsh_profile >/dev/null
	if [ -n "$(dsh_profile_pids)" ]; then
		fail "冒烟进程未完全退出（${tag}）" "请手工确认并停止残留 dsh $PROFILE_NAME 进程。"
	fi
	ok "启动冒烟通过（${tag}）"
}

# ============================================================ 回滚模式

rollback() {
	local dir="$1" f
	require_cmds node npm pnpm shasum awk sed grep ps
	ensure_run
	acquire_lock

	step "回滚阶段 0：校验备份与环境"
	[ -n "$dir" ] || dir="$(latest_backup)"
	[ -n "$dir" ] || fail "在 $BACKUP_ROOT 下找不到可用于回滚的 pre-upgrade-* 备份"
	[ -d "$dir" ] || fail "指定的备份目录不存在：$dir"
	for f in cordis.patch.yml package.json pnpm-lock.yaml pnpm-workspace.yaml; do
		[ -f "$dir/$f" ] || fail "备份目录缺少必需文件 ${f}：$dir"
	done
	BACKUP_DIR="$dir"

	META_PROFILE=""
	META_HAS_COMPAT="0"
	META_HAS_SESSIONS="0"
	read_meta "$dir" || fail "备份目录缺少有效的 meta.txt（无法确定 prev_version）：$dir"

	# 自动对齐 profile，防止把 A profile 的备份覆写到 B profile
	if [ -n "$META_PROFILE" ]; then
		if [ "$PROFILE_EXPLICIT" = "1" ] && [ "$PROFILE_NAME" != "$META_PROFILE" ]; then
			fail "profile 不匹配：命令行指定 --profile ${PROFILE_NAME}，但备份来自 profile=${META_PROFILE}" \
				"请去掉 --profile（自动跟随备份）或改为 --profile ${META_PROFILE}。"
		fi
		PROFILE_NAME="$META_PROFILE"
		init_profile_paths
	fi

	[ -d "$PROFILE_DIR" ] || fail "目标 profile 目录不存在：$PROFILE_DIR"

	resolve_dsh_bin || true
	# 回滚到 0.2.1 时不强制要求 Node 24（支持在 Node 22 或 Node 24 下回滚），但强制要求前缀一致
	local need_n24=1
	printf '%s' "$PREV_VERSION" | grep -qE '^0\.(1\.|2\.1($|-))' && need_n24=0
	check_node_and_prefix "$need_n24"
	check_write_permissions
	probe_npm_cache

	# 回滚前先确认目标旧版本在 registry 上存在，避免停机后装不上
	local prev_on_reg
	prev_on_reg="$(npm_view "@deepseek-ai/dsh@$PREV_VERSION" version 2>/dev/null | tr -d '[:space:]"' || true)"
	if [ "$prev_on_reg" != "$PREV_VERSION" ]; then
		add_blocker "npm registry 上查不到待回滚版本 @deepseek-ai/dsh@${PREV_VERSION}" \
			"请先检查网络/registry 后再执行回滚，避免停机后无法安装旧版。"
	fi
	check_not_inside_dsh_web || true

	if [ "${#BLOCKERS[@]}" -gt 0 ]; then
		fail "回滚预检发现 ${#BLOCKERS[@]} 项阻断问题，未修改任何文件" "请先解决上方 [阻断] 项后重试。"
	fi

	step "回滚阶段 1：确认回滚计划"
	say "备份目录：$dir"
	say "Profile ：${PROFILE_NAME}（${PROFILE_DIR}）"
	say "当前版本：$(dsh_version)"
	say "回滚目标：$PREV_VERSION"
	if printf '%s' "$PREV_VERSION" | grep -qE '^0\.2\.1($|-)'; then
		warn "从 0.2.2 回退到 0.2.1 警示：0.2.2 写入的 team/mode、subagent/catalog v3、ownerName 任务记录会被 0.2.1 拒绝！"
		if [ -f "$dir/sessions.tgz" ]; then
			say "检测到备份含 sessions.tgz；停机后如需还原旧会话可执行："
			say "  mv \"$DSH_HOME_DIR/sessions\" \"$DSH_HOME_DIR/sessions.from-022-$STAMP\" && tar xzf \"$dir/sessions.tgz\" -C \"$DSH_HOME_DIR\""
		fi
	fi
	if [ ! -f "$PATCH" ]; then
		warn "当前 $PATCH 不存在，回滚将从备份重新恢复它"
	elif [ "$(sha_of "$PATCH")" != "$(sha_of "$dir/cordis.patch.yml")" ]; then
		warn "当前 cordis.patch.yml 与备份哈希不同——回滚覆盖后，升级之后做的配置修改会丢失"
	fi
	confirm "确认回滚 profile=${PROFILE_NAME} 到 ${PREV_VERSION}？"

	MUTATION_STATE="rolling_back"

	step "回滚阶段 2：停止全局 dsh $PROFILE_NAME"
	stop_all_dsh_profile

	step "回滚阶段 3：重装全局本体 → $PREV_VERSION"
	npm_install_host "$PREV_VERSION" || fail "npm i -g @deepseek-ai/dsh@$PREV_VERSION 失败" "详见 $RUN_DIR/npm-install.log"
	hash -r
	resolve_dsh_bin || fail "重装后 PATH 中找不到 dsh"
	local now_ver
	now_ver="$(dsh_version)"
	[ "$now_ver" = "$PREV_VERSION" ] || fail "重装后 dsh --version 为 ${now_ver:-空}，不是期望的 $PREV_VERSION" \
		"请检查 which dsh ($DSH_BIN) 与 npm prefix -g 是否一致。"
	ok "全局本体已回滚至 $PREV_VERSION"

	step "回滚阶段 4：恢复 profile 元数据与校验哈希"
	cp "$dir/cordis.patch.yml" "$PATCH"
	cp "$dir/package.json" "$PKG"
	cp "$dir/pnpm-lock.yaml" "$LOCK"
	cp "$dir/pnpm-workspace.yaml" "$WORKSPACE"
	for f in cordis.patch.yml package.json pnpm-lock.yaml pnpm-workspace.yaml; do
		[ "$(sha_of "$PROFILE_DIR/$f")" = "$(sha_of "$dir/$f")" ] || fail "恢复后 $f 哈希与备份不一致"
	done
	if [ -f "$dir/compatibility.json" ]; then
		cp "$dir/compatibility.json" "$COMPAT_FILE"
		[ "$(sha_of "$COMPAT_FILE")" = "$(sha_of "$dir/compatibility.json")" ] || fail "恢复后 compatibility.json 哈希不一致"
		ok "已恢复四个 profile 文件 + compatibility.json（哈希全部一致）"
	else
		ok "已恢复四个 profile 文件（哈希全部一致）"
	fi

	step "回滚阶段 5：按锁文件恢复插件依赖"
	(cd "$PROFILE_DIR" && pnpm install --frozen-lockfile) 2>&1 | tee "$RUN_DIR/rollback-pnpm.log" || fail "pnpm install --frozen-lockfile 失败" \
		"详见 $RUN_DIR/rollback-pnpm.log；可手工在 $PROFILE_DIR 执行 pnpm install 或逐个 dsh plugin add。"
	ok "插件依赖已按锁文件恢复"

	step "回滚阶段 6：回滚后配置组合核验"
	verify_dump_config "post-rollback" 0

	MUTATION_STATE="done"
	step "回滚完成"
	say "当前版本：$(dsh_version)"
	say "启动命令：dsh --profile $PROFILE_NAME --no-open"
	say "运行记录：$RUN_DIR"
	note "ROLLED_BACK version=$PREV_VERSION profile=$PROFILE_NAME from=$dir"
}

if [ "$MODE" = "rollback" ]; then
	rollback "$GIVEN_DIR"
	exit 0
fi

# ============================================================ 阶段 0：全量预检

require_cmds node npm pnpm shasum awk sed grep ps
[ "$BACKUP_SESSIONS" = "1" ] && require_cmds tar du df

if [ "$MODE" != "dry-run" ]; then
	ensure_run
	acquire_lock
fi

step "阶段 0.1 环境、Node 24 与全局前缀守卫"
resolve_dsh_bin || true
check_node_and_prefix 1
check_write_permissions

CURRENT_VERSION=""
if [ -n "$DSH_BIN" ]; then
	CURRENT_VERSION="$(dsh_version)"
fi

say "mode      $MODE"
say "dsh_home  $DSH_HOME_DIR"
say "profile   ${PROFILE_NAME}（${PROFILE_DIR}）"
say "node      $(node -v)"
say "npm       $(npm -v)（prefix=$(npm prefix -g 2>/dev/null || echo 未知)）"
say "pnpm      $(pnpm -v)"
say "dsh       ${DSH_BIN:-<未找到>}"
say "version   ${CURRENT_VERSION:-<空>}"
note "mode=$MODE profile=$PROFILE_NAME node=$(node -v) pnpm=$(pnpm -v) dsh=${DSH_BIN:-missing} version=${CURRENT_VERSION:-empty}"

if [ ! -f "$PKG" ]; then
	add_blocker "找不到 profile 清单：$PKG" "请确认 --profile $PROFILE_NAME 或 DSH_HOME ($DSH_HOME_DIR) 是否正确。"
	PLUGINS_BEFORE=""
	BUNDLES_BEFORE=""
else
	PLUGINS_BEFORE="$(profile_plugins)"
	BUNDLES_BEFORE="$(profile_bundles)"
fi

probe_npm_cache

case "$MODE" in
upgrade)
	[ -n "$CURRENT_VERSION" ] || add_blocker "读不到当前 dsh --version" "请检查 $DSH_BIN 是否可正常执行。"
	resolve_target || true
	PREV_VERSION="$CURRENT_VERSION"
	if [ -n "$CURRENT_VERSION" ] && [ -n "$TARGET_VERSION" ]; then
		if [ "$CURRENT_VERSION" = "$TARGET_VERSION" ]; then
			HOST_ALREADY=1
			if [ -z "$MARKET_TARGET" ]; then
				step "已是目标版本，无需升级"
				say "当前 ${CURRENT_VERSION} = 目标 ${TARGET_VERSION}，且未指定 --market"
				exit 0
			fi
			say "宿主已是 ${CURRENT_VERSION}，将跳过本体安装阶段，只处理插件"
		else
			HOST_ALREADY=0
			say "升级路径  ${CURRENT_VERSION} → ${TARGET_VERSION}"
			if printf '%s' "$CURRENT_VERSION" | grep -qE '^0\.2\.1($|-)'; then
				if [ "$BACKUP_SESSIONS" = "1" ]; then
					ok "跨线升级（0.2.1 → 0.2.2）：已启用 --backup-sessions，将在停机后归档校验 sessions"
				else
					add_warning "跨线升级（0.2.1 → 0.2.2）：新写入的 team/mode、subagent/catalog v3、ownerName 会话记录对 0.2.1 前向不兼容，强烈建议加 --backup-sessions"
				fi
			fi
		fi
	fi
	note "target=${TARGET_VERSION:-unset} host_already=$HOST_ALREADY"
	;;
resume)
	resolve_target || true
	if [ -n "$TARGET_VERSION" ] && [ "$CURRENT_VERSION" != "$TARGET_VERSION" ]; then
		add_blocker "--resume 要求当前本体已是 ${TARGET_VERSION}，实际为 ${CURRENT_VERSION:-空}" \
			"若尚未升级本体，请去掉 --resume 运行标准升级。"
	fi
	PREV_VERSION="$CURRENT_VERSION"
	;;
dry-run)
	resolve_target || true
	PREV_VERSION="$CURRENT_VERSION"
	if [ -n "$CURRENT_VERSION" ] && [ -n "$TARGET_VERSION" ]; then
		say "预检升级路径  ${CURRENT_VERSION} → ${TARGET_VERSION}"
		if printf '%s' "$CURRENT_VERSION" | grep -qE '^0\.2\.1($|-)' && [ "$BACKUP_SESSIONS" != "1" ]; then
			add_warning "跨线升级（0.2.1 → 0.2.2）建议正式执行时加 --backup-sessions 归档 ~/.dsh/sessions"
		fi
	fi
	;;
esac
[ -n "$CURRENT_VERSION" ] && ok "已识别当前本体 ${CURRENT_VERSION}"

step "阶段 0.2 已装插件完整性与 0.2.2 精确 SemVer 兼容性预检"
if [ -f "$PKG" ]; then
	progress=0
	PLUGIN_COUNT=0
	while IFS= read -r p; do
		[ -n "$p" ] || continue
		PLUGIN_COUNT=$((PLUGIN_COUNT + 1))
		v="$(plugin_version "$p")"
		note "plugin $p=$v"
		[ "$v" = "missing" ] || progress=$((progress + 1))
	done <<<"$PLUGINS_BEFORE"

	if [ "$PLUGIN_COUNT" -eq 0 ]; then
		say "当前 profile 未安装第三方插件（dependencies 为空）"
	else
		if [ "$progress" -ne "$PLUGIN_COUNT" ]; then
			add_blocker "profile 声明了 $PLUGIN_COUNT 个插件，但只有 $progress 个存在于 node_modules" \
				"先运行 dsh plugin --profile $PROFILE_NAME install 或补齐缺失包后再升级。"
		fi
		scan_plugins_022_compat
		[ "$progress" -eq "$PLUGIN_COUNT" ] && ok "全部 $PLUGIN_COUNT 个已装插件目录完整"
	fi
fi

step "阶段 0.3 profile 元数据、配置废弃项与基线预检"
for f in "$PATCH" "$PKG" "$LOCK" "$WORKSPACE"; do
	if [ ! -f "$f" ]; then
		add_blocker "缺少必需的 profile 文件：$f" "请确认 profile 已初始化完整。"
	else
		printf '   %-22s %8s B  %s\n' "$(basename "$f")" "$(bytes_of "$f")" "$(sha_of "$f")"
		note "hash $(basename "$f")=$(sha_of "$f")"
	fi
done
if [ -f "$COMPAT_FILE" ]; then
	printf '   %-22s %8s B  %s\n' "compatibility.json" "$(bytes_of "$COMPAT_FILE")" "$(sha_of "$COMPAT_FILE")"
	note "hash compatibility.json=$(sha_of "$COMPAT_FILE")"
fi
if [ -f "$HOME_PATCH" ]; then
	printf '   %-22s %8s B  %s\n' "home/cordis.patch.yml" "$(bytes_of "$HOME_PATCH")" "$(sha_of "$HOME_PATCH")"
	note "hash home/cordis.patch.yml=$(sha_of "$HOME_PATCH")"
fi

scan_patch_022_compat "$PATCH" "profile cordis.patch.yml"
[ -f "$HOME_PATCH" ] && scan_patch_022_compat "$HOME_PATCH" "home cordis.patch.yml"
scan_env_022_compat

# 检查 package.json 中是否直接依赖了 0.2.2 已删除的包（自动退役 bundle 除外）
if [ -f "$PKG" ]; then
	while IFS= read -r b; do
		[ -n "$b" ] || continue
		if is_retired_bundle "$b"; then
			add_warning "检测到将在 0.2.2 自动退役的 bundle：${b}（app-boot 启动时会自动移除它，阶段 3.3 已自动放行）"
		fi
	done <<<"$BUNDLES_BEFORE"
	deleted_pkg_hits="$(printf '%s\n%s\n' "$PLUGINS_BEFORE" "$BUNDLES_BEFORE" | grep -E 'dsh-experimental-(agent-team|tool-agent-team|client-ui-agent-team)$|dsh-office-to-pdf|dsh-deepseek-account-platform|dsh-api-account-controller|dsh-web-search-(exa|perplexity)|ui-deepseek-model-label-1017' || true)"
	if [ -n "$deleted_pkg_hits" ]; then
		add_blocker "package.json 中包含 0.2.2 已删除或转正改名的包：$(printf '%s' "$deleted_pkg_hits" | tr '\n' ' ')" \
			"请按 _misc/plugin-migration-0.2.1-to-0.2.2/00-index.md 替换为正式包或移除后再升级。"
	fi
fi

# 升级前 provider 基线核对：避免把本来就没配的 provider 误判成升级丢失
if [ "$SKIP_PROVIDERS" != "1" ] && [ -n "${PROVIDERS// /}" ] && [ -f "$PATCH" ]; then
	missing_before=""
	for provider in $PROVIDERS; do
		if grep -Fq -- "$provider" "$PATCH" || { [ -f "$HOME_PATCH" ] && grep -Fq -- "$provider" "$HOME_PATCH"; }; then
			PRE_PATCH_PROVIDERS="$PRE_PATCH_PROVIDERS $provider"
		else
			missing_before="$missing_before $provider"
		fi
	done
	if [ -n "$missing_before" ]; then
		add_warning "配置中的 PROVIDERS 列表有条目在当前 patch 中未找到：${missing_before}（若本机已删除这些 provider，请用 --providers 或 --skip-providers 更新清单）"
	else
		ok "全部预期 provider 均已在升级前 patch 中确认存在"
	fi
fi

if [ "$MODE" != "resume" ] && [ -n "$TARGET_VERSION" ]; then
	step "阶段 0.4 npm registry 目标包与 Node/插件约束核验"
	verify_registry_targets || true
fi

step "阶段 0.5 运行进程隔离与磁盘空间检查"
check_not_inside_dsh_web || true
WEB_PIDS="$(dsh_profile_pids)"
if [ -z "$WEB_PIDS" ]; then
	say "当前没有全局安装的 dsh $PROFILE_NAME 在运行"
	note "running: none"
else
	say "检测到正在运行的全局 dsh ${PROFILE_NAME}："
	describe_pids "$WEB_PIDS"
fi
check_sessions_disk_space

# ---------------------------------------------------------------- 阶段 0 汇总门禁
step "阶段 0 预检汇总报告"
say "阻断项（BLOCK）：${#BLOCKERS[@]} 项"
say "警告项（WARN） ：${#WARNINGS[@]} 项"

if [ "${#WARNINGS[@]}" -gt 0 ]; then
	printf '\n   \033[33m警告清单：\033[0m\n'
	idx=1
	for w in "${WARNINGS[@]}"; do
		printf '     %d. %s\n' "$idx" "$w"
		idx=$((idx + 1))
	done
fi

if [ "${#BLOCKERS[@]}" -gt 0 ]; then
	printf '\n   \033[31m阻断清单（必须先处理才能升级）：\033[0m\n' >&2
	idx=1
	for b in "${BLOCKERS[@]}"; do
		printf '     %d. %s\n' "$idx" "$b" >&2
		idx=$((idx + 1))
	done
fi

if [ "$MODE" = "dry-run" ]; then
	if [ "${#BLOCKERS[@]}" -gt 0 ]; then
		printf '\n\033[31m== dry-run 结束：发现 %d 项阻断问题（未修改任何文件）\033[0m\n' "${#BLOCKERS[@]}" >&2
		exit 1
	fi
	step "dry-run 结束：0 项阻断，可安全进入正式升级（未写入任何文件）"
	say "建议正式执行：./dsh-upgrade-0.2.2.sh --to ${TARGET_VERSION} --profile ${PROFILE_NAME} --backup-sessions"
	exit 0
fi

if [ "${#BLOCKERS[@]}" -gt 0 ]; then
	fail "预检存在 ${#BLOCKERS[@]} 项阻断问题，已中止升级（未修改任何文件）" \
		"请逐项处理上方阻断清单后，先跑 --dry-run 确认 0 阻断再正式执行。"
fi

# ---------------------------------------------------------------- 阶段 0.6 / 0.7：计划确认与备份
if [ "$MODE" = "resume" ]; then
	step "阶段 0.6 选择既有备份（resume 模式）"
	BACKUP_DIR="$GIVEN_DIR"
	[ -n "$BACKUP_DIR" ] || BACKUP_DIR="$(latest_backup)"
	[ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ] || fail "找不到可用的 pre-upgrade-* 备份目录"
	say "使用备份：$BACKUP_DIR"
	if [ -n "$(dsh_profile_pids)" ]; then
		warn "全局 dsh $PROFILE_NAME 仍在运行；对活宿主装插件可能触发 already-installed 拒绝"
		confirm "不停机，直接继续 --resume？"
	fi
else
	step "阶段 0.6 最终变更计划确认"
	say "升级路径       ：${PREV_VERSION} → ${TARGET_VERSION}（跳过本体=${HOST_ALREADY}）"
	say "Profile        ：${PROFILE_NAME}（${PROFILE_DIR}）"
	say "dshmarket      ：${MARKET_TARGET:-保持不变}"
	say "Sessions 归档  ：$([ "$BACKUP_SESSIONS" = "1" ] && echo "是（停机后静默归档并校验）" || echo "否")"
	say "运行日志目录   ：${RUN_DIR}"
	confirm "预检 0 阻断。确认开始执行备份与升级？"

	step "阶段 0.7 备份 profile 元数据"
	BACKUP_DIR="$BACKUP_ROOT/pre-upgrade-$STAMP"
	mkdir -p "$BACKUP_DIR"
	cp "$PATCH" "$BACKUP_DIR/cordis.patch.yml"
	cp "$PKG" "$BACKUP_DIR/package.json"
	cp "$LOCK" "$BACKUP_DIR/pnpm-lock.yaml"
	cp "$WORKSPACE" "$BACKUP_DIR/pnpm-workspace.yaml"
	for f in cordis.patch.yml package.json pnpm-lock.yaml pnpm-workspace.yaml; do
		[ "$(sha_of "$BACKUP_DIR/$f")" = "$(sha_of "$PROFILE_DIR/$f")" ] || fail "备份完整性校验失败：$f 哈希不一致"
	done
	has_compat=0
	if [ -f "$COMPAT_FILE" ]; then
		cp "$COMPAT_FILE" "$BACKUP_DIR/compatibility.json"
		[ "$(sha_of "$BACKUP_DIR/compatibility.json")" = "$(sha_of "$COMPAT_FILE")" ] || fail "备份完整性校验失败：compatibility.json 哈希不一致"
		has_compat=1
	fi
	if [ -f "$HOME_PATCH" ]; then
		cp "$HOME_PATCH" "$BACKUP_DIR/home.cordis.patch.yml"
		[ "$(sha_of "$BACKUP_DIR/home.cordis.patch.yml")" = "$(sha_of "$HOME_PATCH")" ] || fail "备份完整性校验失败：home.cordis.patch.yml 哈希不一致"
	fi
	write_meta "$BACKUP_DIR" "$has_compat" "0"
	MUTATION_STATE="backup_created"
	ok "profile 元数据备份并校验完成：$BACKUP_DIR"
	note "backup=$BACKUP_DIR has_compat=$has_compat"
fi

# ============================================================ 阶段 1–2：停机、静默归档与宿主升级

if [ "$MODE" = "upgrade" ] && [ "$HOST_ALREADY" = "1" ] && [ -n "$MARKET_TARGET" ] && [ -n "$(dsh_profile_pids)" ]; then
	warn "宿主已处于 ${TARGET_VERSION}，但全局 dsh ${PROFILE_NAME} 仍在运行；装插件可能触发 already-installed 拒绝"
	confirm "不停机，直接继续插件阶段？"
fi

if [ "$MODE" = "upgrade" ] && [ "$HOST_ALREADY" != "1" ]; then
	step "阶段 1 停止全局 dsh $PROFILE_NAME"
	if [ -n "$(dsh_profile_pids)" ]; then
		confirm "即将停止全局 dsh ${PROFILE_NAME}（PID $(dsh_profile_pids | tr '\n' ' ')），当前浏览器会话将断开，确认继续？"
		stop_all_dsh_profile
		MUTATION_STATE="host_stopped"
	else
		ok "没有需要停止的全局 dsh $PROFILE_NAME"
	fi

	# 必须在停机后、无进程写入 SQLite/JSONL 时归档 sessions，防止备份文件撕裂损坏
	if [ "$BACKUP_SESSIONS" = "1" ] && [ -d "$DSH_HOME_DIR/sessions" ]; then
		step "阶段 1.1 停机静默归档 sessions 并校验完整性"
		local_tmp_tgz="$BACKUP_DIR/sessions.tgz.tmp"
		say "正在归档 $DSH_HOME_DIR/sessions → $BACKUP_DIR/sessions.tgz ..."
		tar czf "$local_tmp_tgz" -C "$DSH_HOME_DIR" sessions
		say "正在校验 sessions.tgz 归档可读性..."
		tar tzf "$local_tmp_tgz" >/dev/null || fail "sessions.tgz 校验失败（归档损坏）" "已停止在升级本体之前，安全无损。"
		mv "$local_tmp_tgz" "$BACKUP_DIR/sessions.tgz"
		write_meta "$BACKUP_DIR" "${has_compat:-0}" "1"
		ok "sessions 已静默归档并校验通过（$(bytes_of "$BACKUP_DIR/sessions.tgz") B）"
		note "sessions_backup=$BACKUP_DIR/sessions.tgz sha=$(sha_of "$BACKUP_DIR/sessions.tgz")"
	fi

	step "阶段 2 升级全局本体 → $TARGET_VERSION"
	MUTATION_STATE="host_upgraded"
	npm_install_host "$TARGET_VERSION" || fail "npm i -g @deepseek-ai/dsh@$TARGET_VERSION 失败" "详见 $RUN_DIR/npm-install.log；请先排查网络/权限或回滚。"

	step "阶段 2.1 核验全局本体版本与可执行路径"
	hash -r
	resolve_dsh_bin || fail "升级后 PATH 中找不到 dsh" "检查 npm prefix -g 与 PATH。"
	NEW_VERSION="$(dsh_version)"
	say "dsh      = $DSH_BIN"
	say "version  = ${NEW_VERSION:-<空>}"
	[ "$NEW_VERSION" = "$TARGET_VERSION" ] || fail "升级后版本是 ${NEW_VERSION:-空}，不是期望的 $TARGET_VERSION" \
		"请检查 which dsh ($DSH_BIN) 是否被其他路径遮蔽。"
	ok "全局本体已确认就绪：$NEW_VERSION"

	step "阶段 2.2 配置组合检查（--dump-config，不挂载运行）"
	verify_dump_config "post-host" 1

	step "阶段 2.3 启动冒烟与健康校验"
	run_web_smoke "post-host"
fi

# ============================================================ 阶段 3：插件升级与最终完整性校验

MARKET_MUTATED=0
if [ -n "$MARKET_TARGET" ]; then
	step "阶段 3.1 升级 dshmarket → $MARKET_TARGET"
	MUTATION_STATE="plugin_mutating"

	add_market() {
		local log="$1" status
		set +e
		dsh plugin --profile "$PROFILE_NAME" add "dshmarket@$MARKET_TARGET" --save-exact 2>&1 | tee "$log"
		status="${PIPESTATUS[0]}"
		set -e
		return "$status"
	}

	patch_workspace_release_age() {
		node -e '
const fs = require("fs");
const [p, v] = process.argv.slice(1);
const raw = fs.readFileSync(p, "utf8");
const lines = raw.split("\n");
let hit = false;
for (let i = 0; i < lines.length; i++) {
  const m = lines[i].match(/^(\s*-\s+)(["\x27]?)(dshmarket@[^"\x27]+)(\2)(\s*)$/);
  if (m) {
    const [, prefix, quote, body, , suffix] = m;
    const parts = body.replace(/^dshmarket@/, "").split("||").map(s => s.trim());
    if (!parts.includes(v)) {
      lines[i] = `${prefix}${quote}${body} || ${v}${quote}${suffix}`;
    }
    hit = true;
    break;
  }
}
if (!hit) {
  const idx = lines.findIndex(l => /^minimumReleaseAgeExclude\s*:/.test(l));
  if (idx !== -1) {
    lines.splice(idx + 1, 0, `  - dshmarket@${v}`);
  } else {
    if (lines.length > 0 && lines[lines.length - 1] !== "") lines.push("");
    lines.push("minimumReleaseAgeExclude:", `  - dshmarket@${v}`, "");
  }
}
const tmp = p + ".tmp";
fs.writeFileSync(tmp, lines.join("\n"));
fs.renameSync(tmp, p);
' "$WORKSPACE" "$MARKET_TARGET"
	}

	# 支持两段组合恢复：先处理 already-installed (remove→add)，若再遇 minimumReleaseAge 再补白名单重试
	market_done=0
	removed_market=0
	exclude_patched=0
	attempt=0
	while [ "$attempt" -lt 3 ]; do
		attempt=$((attempt + 1))
		log_file="$RUN_DIR/add-dshmarket-try${attempt}.log"
		if add_market "$log_file"; then
			market_done=1
			break
		fi
		if [ "$removed_market" = "0" ] && grep -qE "already-installed" "$log_file"; then
			warn "检测到 already-installed 拒绝，改走 remove → add"
			if ! dsh plugin --profile "$PROFILE_NAME" remove dshmarket 2>&1 | tee "$RUN_DIR/remove-dshmarket.log"; then
				fail "dsh plugin remove dshmarket 失败" "详见 $RUN_DIR/remove-dshmarket.log"
			fi
			removed_market=1
			continue
		fi
		if [ "$exclude_patched" = "0" ] && grep -qE "minimumReleaseAge" "$log_file"; then
			warn "pnpm 发版冷却拦截了 dshmarket@${MARKET_TARGET}，正在原子更新 pnpm-workspace.yaml 的 minimumReleaseAgeExclude"
			patch_workspace_release_age || fail "改写 $WORKSPACE 失败"
			exclude_patched=1
			continue
		fi
		break
	done

	if [ "$market_done" != "1" ]; then
		if [ "$removed_market" = "1" ]; then
			fail "dshmarket 已执行 remove 但重装 ${MARKET_TARGET} 失败（当前处于缺失状态！）" \
				"详见 $RUN_DIR/add-dshmarket-try*.log；请立即执行回滚：$0 --rollback $BACKUP_DIR"
		fi
		fail "dshmarket 升级至 ${MARKET_TARGET} 失败" "详见 $RUN_DIR/add-dshmarket-try*.log"
	fi

	MARKET_NOW="$(plugin_version dshmarket)"
	say "dshmarket = $MARKET_NOW"
	[ "$MARKET_NOW" = "$MARKET_TARGET" ] || fail "安装后 dshmarket 实际版本为 ${MARKET_NOW}，不是期望的 $MARKET_TARGET"
	MARKET_MUTATED=1
	ok "dshmarket 已升级至 $MARKET_NOW"

	step "阶段 3.2 插件升级后配置组合与启动复验"
	verify_dump_config "post-plugin" 1
	run_web_smoke "post-plugin"
else
	MARKET_NOW="$(plugin_version dshmarket)"
	if [ "$MARKET_NOW" = "missing" ]; then
		say "dshmarket 未安装且未指定 --market"
	else
		say "dshmarket 保持 ${MARKET_NOW}（未给 --market）"
	fi
fi

step "阶段 3.3 插件依赖与 bundle 清单完整性校验"
PLUGINS_AFTER="$(profile_plugins)"
note "plugins_after=$(printf '%s' "$PLUGINS_AFTER" | tr '\n' ' ')"
while IFS= read -r p; do
	[ -n "$p" ] || continue
	printf '%s\n' "$PLUGINS_AFTER" | grep -qx -- "$p" || fail "升级后 package.json 的 dependencies 意外丢失了 $p" \
		"建议检查 $PKG 或立即回滚：$0 --rollback $BACKUP_DIR"
done <<<"$PLUGINS_BEFORE"

BUNDLES_AFTER="$(profile_bundles)"
BUNDLES_MISSING=""
while IFS= read -r bundle; do
	[ -n "$bundle" ] || continue
	if ! printf '%s\n' "$BUNDLES_AFTER" | grep -qx -- "$bundle"; then
		if is_retired_bundle "$bundle"; then
			ok "已按 0.2.2 退役清单正常剥离：$bundle"
		else
			BUNDLES_MISSING="$BUNDLES_MISSING $bundle"
		fi
	fi
done <<<"$BUNDLES_BEFORE"
[ -z "$BUNDLES_MISSING" ] || fail "升级后 dsh.profile.bundles 意外丢失了:$BUNDLES_MISSING" \
	"建议检查 $PKG 或立即回滚：$0 --rollback $BACKUP_DIR"
ok "依赖与 bundle 清单完整性校验通过"

step "阶段 3.4 用户配置未被意外改写校验"
PATCH_NOW="$(sha_of "$PATCH")"
[ "$PATCH_NOW" = "$(sha_of "$BACKUP_DIR/cordis.patch.yml")" ] || fail "cordis.patch.yml 在升级过程中被意外修改！" \
	"请用 diff \"$BACKUP_DIR/cordis.patch.yml\" \"$PATCH\" 检查差异，或直接回滚。"
ok "cordis.patch.yml 哈希与升级前完全一致"

MUTATION_STATE="done"
step "升级完成（0.2.2 系列）"
cat <<EOF

   本体      $PREV_VERSION → $(dsh_version)
   Profile   $PROFILE_NAME
   插件      dshmarket=${MARKET_NOW}
   备份目录  $BACKUP_DIR
   运行记录  $RUN_DIR

   下一步：
     1. 启动服务：dsh --profile $PROFILE_NAME --no-open
     2. 实机验收：按 _misc/dsh-global-upgrade/04-runbook-0.2.2.md 逐项检查
     3. 如需回滚：$0 --rollback $BACKUP_DIR

EOF
note "DONE version=$(dsh_version) profile=$PROFILE_NAME market=$MARKET_NOW market_mutated=$MARKET_MUTATED"
