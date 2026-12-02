#!/usr/bin/env bash
# 合并上游 LineageOS 清单更新到我们的 thor 分支
#
# 用法：在清单仓库的独立克隆里运行（不是在 .repo/manifests 里）
#   ./tools/merge-upstream-manifest.sh
#   ./tools/merge-upstream-manifest.sh lineage-24.0
set -euo pipefail
cd "$(dirname "$0")/.."

UPSTREAM_URL=${UPSTREAM_URL:-https://github.com/LineageOS/android.git}
UPSTREAM_BRANCH=${1:-lineage-24.0}
OURS=${OURS:-thor-24.0}

echo "==> 上游: $UPSTREAM_URL  分支: $UPSTREAM_BRANCH"
echo "==> 本地: 分支 $OURS"

git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$UPSTREAM_URL"

echo "==> 拉取上游"
git fetch upstream "$UPSTREAM_BRANCH"

echo "==> 当前工作区状态"
git status --short || true

echo "==> 合并 upstream/$UPSTREAM_BRANCH 到 $OURS"
git checkout "$OURS"
if git merge --no-edit "upstream/$UPSTREAM_BRANCH"; then
    echo "==> 合并成功，推送"
    git push origin "$OURS"
else
    echo "!! 合并冲突，请手动解决后："
    echo "     git add -A && git commit && git push origin $OURS"
    exit 1
fi

echo "==> 完成。到源码树执行 repo sync 生效"
