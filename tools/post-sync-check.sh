#!/usr/bin/env bash
# ============================================================
# Gate B：repo sync + breakfast 之后、brunch 之前运行
#
#   在源码树根目录：
#     /path/to/lineageos_odin2thor_manifest/tools/post-sync-check.sh
#   或复制到源码树后：
#     ./tools/post-sync-check.sh
#
# 任何一项失败即退出码 1，不进入耗时数小时的编译。
# ============================================================
set -uo pipefail

ROOT=${1:-$(pwd)}
cd "$ROOT" || { echo "无法进入 $ROOT"; exit 1; }

FAIL=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }

echo
echo "=============================================="
echo " Gate B : 源码树完整性检查"
echo " 根目录: $ROOT"
echo "=============================================="

# ------------------------------------------------------------
echo
echo "[1] 是否在 repo 源码树根"
if [ -d .repo ]; then
    pass ".repo 存在"
else
    fail "当前目录不是 repo 源码树（缺少 .repo）"
    echo " Gate B 无法继续"; exit 1
fi
if [ -f build/envsetup.sh ]; then
    pass "build/envsetup.sh 存在"
else
    fail "build/envsetup.sh 缺失（repo sync 不完整）"
fi

# ------------------------------------------------------------
echo
echo "[2] 设备树（breakfast 是否成功）"
for d in device/ayn/odin2thor device/ayn/qcs8550-common hardware/ayn \
         kernel/ayn/qcs8550 kernel/ayn/qcs8550-devicetrees \
         kernel/ayn/qcs8550-modules kernel/ayn/common-modules; do
    if [ -d "$d" ] && [ -n "$(ls -A "$d" 2>/dev/null)" ]; then
        pass "$d"
    else
        fail "$d 缺失或为空 —— 是否忘了 breakfast odin2thor ?"
    fi
done

# ------------------------------------------------------------
echo
echo "[3] 产品配置"
PROD=device/ayn/odin2thor/lineage_odin2thor.mk
if [ -f "$PROD" ]; then
    pass "lineage_odin2thor.mk"
else
    fail "$PROD 缺失 —— lunch 会失败"
fi
if [ -f device/ayn/odin2thor/AndroidProducts.mk ]; then
    pass "AndroidProducts.mk"
else
    fail "AndroidProducts.mk 缺失"
fi

# ------------------------------------------------------------
echo
echo "[4] 厂商 blobs"
for VD in vendor/ayn/qcs8550-common vendor/ayn/odin2thor; do
    if [ -d "$VD" ]; then
        pass "$VD 存在"
        for f in BoardConfigVendor.mk; do
            [ -f "$VD/$f" ] && pass "$VD/$f" || fail "$VD/$f 缺失"
        done
        NPROP=$(find "$VD/proprietary" -type f 2>/dev/null | wc -l)
        if [ "$NPROP" -gt 50 ]; then
            pass "proprietary/ 下 $NPROP 个文件"
        else
            fail "$VD/proprietary 下仅 $NPROP 个文件，blobs 似乎不完整"
        fi
    else
        fail "$VD 缺失 —— 检查清单 snippets/thor.xml 是否生效"
    fi
done

# 设备 makefile 引用的 vendor makefile 必须全部存在
MISSING_VENDOR=0
for mf in $(grep -rhoE "vendor/ayn/[a-zA-Z0-9_/-]+\.mk" device/ayn/ 2>/dev/null | sort -u); do
    if [ -f "$mf" ]; then
        pass "$mf"
    else
        fail "$mf 被引用但不存在（breakfast 会失败）"
        MISSING_VENDOR=$((MISSING_VENDOR+1))
    fi
done

# ------------------------------------------------------------
echo
echo "[5] 内核源码"
for d in kernel/ayn/qcs8550 kernel/ayn/qcs8550-modules; do
    if [ -f "$d/Makefile" ] || [ -d "$d/.git" ]; then
        pass "$d"
    else
        fail "$d 不是有效内核源码树"
    fi
done

# ------------------------------------------------------------
echo
echo "[6] 输出目录"
OUTDIR=out
if [ -d "$OUTDIR" ]; then
    pass "out/ 已存在"
else
    warn "out/ 尚未创建（首次构建会创建）"
fi
FREE_GB=$(df -Pk . | awk 'NR==2 {printf "%d", $4/1024/1024}')
if [ "${FREE_GB:-0}" -ge 100 ]; then
    pass "剩余磁盘 ${FREE_GB} GB（编译需约 100 GB）"
else
    fail "剩余磁盘仅 ${FREE_GB} GB，编译可能失败"
fi

# ------------------------------------------------------------
echo
echo "[7] Git LFS 仓库完整性"
LFS_BAD=$(git -C . rev-parse --show-toplevel >/dev/null 2>&1; \
          find . -maxdepth 3 -name ".gitattributes" -path "*/device/*" 2>/dev/null | head -1)
if command -v git-lfs >/dev/null 2>&1; then
    pass "git-lfs 已安装"
else
    warn "git-lfs 未安装，若某仓库使用 LFS 可能不完整"
fi

# ------------------------------------------------------------
echo
echo "=============================================="
if [ "$FAIL" -gt 0 ]; then
    printf ' \033[31mGate B 失败：%d 项\033[0m\n' "$FAIL"
    echo " 已阻断，未开始编译。"
    echo "=============================================="
    exit 1
fi
printf ' \033[32mGate B 通过，可以执行 brunch\033[0m\n'
echo "=============================================="
exit 0
