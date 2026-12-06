#!/usr/bin/env bash
# DSH 全局升级版本路由入口
#
# 不同大/次版本线使用各自的独立脚本以保留历史记录：
#   - 0.2.1 系列：./dsh-upgrade-0.2.1.sh
#   - 0.2.2 系列：./dsh-upgrade-0.2.2.sh
#
# 本入口保留用于兼容既有命令与文档引用：根据 --to / --rollback 的目标版本线自动分发到对应版本脚本；
# 未显式指定时默认走最新的 ./dsh-upgrade-0.2.2.sh。

set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
DSH_HOME_DIR="${DSH_HOME:-$HOME/.dsh}"
BACKUP_ROOT="$DSH_HOME_DIR/backups"

TARGET_ARG=""
MODE_ROLLBACK=0
GIVEN_DIR=""

args=("$@")
i=0
while [ "$i" -lt "${#args[@]}" ]; do
	arg="${args[$i]}"
	case "$arg" in
	--to)
		if [ $((i + 1)) -lt "${#args[@]}" ]; then
			TARGET_ARG="${args[$((i + 1))]}"
			i=$((i + 1))
		fi
		;;
	--to=*)
		TARGET_ARG="${arg#--to=}"
		;;
	--dist-tag | --profile | --market | --providers)
		# 跳过这些带值选项的值，避免把取值误解析为 --rollback/--to
		if [ $((i + 1)) -lt "${#args[@]}" ]; then
			i=$((i + 1))
		fi
		;;
	--rollback)
		MODE_ROLLBACK=1
		if [ $((i + 1)) -lt "${#args[@]}" ] && [ "${args[$((i + 1))]#-}" = "${args[$((i + 1))]}" ]; then
			GIVEN_DIR="${args[$((i + 1))]}"
			i=$((i + 1))
		fi
		;;
	--rollback=*)
		MODE_ROLLBACK=1
		GIVEN_DIR="${arg#--rollback=}"
		;;
	--resume)
		if [ $((i + 1)) -lt "${#args[@]}" ] && [ "${args[$((i + 1))]#-}" = "${args[$((i + 1))]}" ]; then
			i=$((i + 1))
		fi
		;;
	esac
	i=$((i + 1))
done

pick_script="dsh-upgrade-0.2.2.sh"

# 严格锚定 0.1.x 与 0.2.1(-*)，避免把 0.2.10+ 误路由到 0.2.1
if [ -n "$TARGET_ARG" ] && printf '%s' "$TARGET_ARG" | grep -qE '^0\.(1\.|2\.1($|-))'; then
	pick_script="dsh-upgrade-0.2.1.sh"
elif [ "$MODE_ROLLBACK" = "1" ]; then
	backup_dir="$GIVEN_DIR"
	if [ -z "$backup_dir" ] && [ -d "$BACKUP_ROOT" ]; then
		while IFS= read -r cand; do
			if [ -f "$cand/meta.txt" ]; then
				backup_dir="$cand"
				break
			fi
		done < <(find "$BACKUP_ROOT" -maxdepth 1 -name 'pre-upgrade-*' -type d 2>/dev/null | sort -r)
	fi
	if [ -n "$backup_dir" ] && [ -f "$backup_dir/meta.txt" ]; then
		line="$(sed -n 's/^script_line=//p' "$backup_dir/meta.txt" | head -1 || true)"
		if [ -z "$line" ] || [ "$line" = "0.2.1" ]; then
			pick_script="dsh-upgrade-0.2.1.sh"
		elif [ "$line" = "0.2.2" ]; then
			pick_script="dsh-upgrade-0.2.2.sh"
		else
			printf '错误：备份目录 %s 的 meta.txt 记录了未知的 script_line=%s\n' "$backup_dir" "$line" >&2
			exit 2
		fi
	fi
fi

target_path="$DIR/$pick_script"
if [ ! -f "$target_path" ] || [ ! -x "$target_path" ]; then
	printf '错误：目标版本脚本不存在或不可执行：%s\n' "$target_path" >&2
	exit 2
fi

printf -- '-> 路由至版本脚本: %s\n' "$pick_script" >&2
exec "$target_path" "$@"
