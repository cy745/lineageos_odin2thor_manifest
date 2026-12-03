#!/usr/bin/env bash
# ============================================================
# Gate A：repo sync 之前运行（零下载，秒级）
#
#   ./tools/preflight.sh
#
# 任何一项失败即退出码 1，不进入 250 GB 的同步。
# ============================================================
set -uo pipefail
cd "$(dirname "$0")/.."

BRANCH=${BRANCH:-lineage-24.0}
MIN_DISK_GB=${MIN_DISK_GB:-400}     # AOSP 24.0 官方建议 400 GB
MIN_RAM_GB=${MIN_RAM_GB:-32}        # 低于此值几乎必然 OOM
REC_RAM_GB=${REC_RAM_GB:-56}        # 官方建议 64 GB

FAIL=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }

echo
echo "=============================================="
echo " Gate A : 环境与依赖预检  (branch=$BRANCH)"
echo "=============================================="

echo
echo "[1] 宿主机工具链"
for t in git python3 curl; do
    command -v "$t" >/dev/null 2>&1 && pass "$t" || fail "$t 未安装"
done
command -v repo >/dev/null 2>&1 && pass "repo" || fail "repo 未安装（或不在 PATH）"
command -v git-lfs >/dev/null 2>&1 && pass "git-lfs" || fail "git-lfs 未安装（本清单使用 LFS）"

echo
echo "[2] 磁盘空间"
FREE_GB=$(df -Pk . | awk 'NR==2 {printf "%d", $4/1024/1024}')
if [ "${FREE_GB:-0}" -ge "$MIN_DISK_GB" ]; then
    pass "可用 ${FREE_GB} GB（要求 ≥ ${MIN_DISK_GB} GB）"
else
    fail "可用仅 ${FREE_GB} GB，低于 ${MIN_DISK_GB} GB，同步会中途满盘"
fi

echo
echo "[3] 内存"
if [ -r /proc/meminfo ]; then
    RAM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
elif command -v sysctl >/dev/null 2>&1; then
    RAM_GB=$(sysctl -n hw.memsize 2>/dev/null | awk '{printf "%d", $1/1024/1024/1024}')
else
    RAM_GB=0
fi
if [ "${RAM_GB:-0}" -lt "$MIN_RAM_GB" ]; then
    fail "内存 ${RAM_GB} GB，低于硬性下限 ${MIN_RAM_GB} GB"
elif [ "${RAM_GB:-0}" -lt "$REC_RAM_GB" ]; then
    warn "内存 ${RAM_GB} GB，低于官方建议 ${REC_RAM_GB} GB（可构建，但更慢且可能 OOM）"
else
    pass "内存 ${RAM_GB} GB"
fi

echo
echo "[4] 上游依赖闭包（GitHub API，零下载）"
if python3 tools/check-deps.py --branch "$BRANCH"; then
    :
else
    FAIL=$((FAIL+1))
fi

echo
echo "=============================================="
if [ "$FAIL" -gt 0 ]; then
    printf ' \033[31mGate A 失败：%d 项\033[0m\n' "$FAIL"
    echo " 已阻断，未开始下载。请修复后重试。"
    echo "=============================================="
    exit 1
fi
printf ' \033[32mGate A 通过，可以执行 repo sync\033[0m\n'
echo "=============================================="
exit 0
