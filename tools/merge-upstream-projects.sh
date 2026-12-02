#!/usr/bin/env bash
# 对源码树里我们改过的子项目，把上游更新合并进来
#
# 用法：在 repo 源码树根目录运行
#   ./tools/merge-upstream-projects.sh           # 只列出带本地提交的项目
#   ./tools/merge-upstream-projects.sh --apply   # 实际执行合并
#
# 说明：
#   - 未改过的项目无需处理，repo sync 会自动跟随清单里的 revision
#   - 本项目脚本只处理"有本地提交"的项目
set -uo pipefail

APPLY=0
[ "${1:-}" = "--apply" ] && APPLY=1
BRANCH=${BRANCH:-lineage-24.0}

have_commits='br=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || exit 0;
up=$(git rev-parse --abbrev-ref --symbolic-full-name "@{u}" 2>/dev/null || true);
if [ -n "$up" ]; then
    n=$(git rev-list --count "$up"..HEAD 2>/dev/null || echo 0);
else
    n=$(git rev-list --count "origin/HEAD..HEAD" 2>/dev/null || echo 0);
fi;
[ "${n:-0}" -gt 0 ] && echo "$REPO_PATH"'

PROJECTS=$(repo forall -c "$have_commits" | sort -u)

if [ -z "$PROJECTS" ]; then
    echo "没有带本地提交的项目。直接 repo sync 即可拉取全部上游更新。"
    exit 0
fi

echo "==> 带本地提交的项目（共 $(echo "$PROJECTS" | wc -l | tr -d ' ') 个）："
echo "$PROJECTS" | sed 's/^/    /'
echo

for p in $PROJECTS; do
    echo "---- $p"
    (
      cd "$p" || exit 0
      url=$(git config --get remote.origin.url 2>/dev/null || true)
      echo "     origin: ${url:-未知}"

      if [ "$APPLY" != "1" ]; then
          git log --oneline -3 | sed 's/^/       /'
          exit 0
      fi

      case "$url" in
        *github.com/cy745/*)  up="https://github.com/LineageOS/${url##*/}" ;;
        *github.com/LineageOS/*) up="$url" ;;
        *) echo "     跳过：无法推断上游仓库"; exit 0 ;;
      esac
      echo "     upstream: $up"

      git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$up"
      cat > /tmp/thor_merge_msg.$$ <<MSG
Merge upstream $BRANCH into thor branch

Upstream: $up
MSG
      if git fetch upstream "$BRANCH" && \
         git merge --no-edit -F /tmp/thor_merge_msg.$$ "upstream/$BRANCH"; then
          echo "     合并成功"
      else
          echo "     !! 冲突：手动解决后 git add -A && git commit"
      fi
      rm -f /tmp/thor_merge_msg.$$
    )
done

if [ "$APPLY" = "0" ]; then
    echo
    echo "以上为预览。加 --apply 实际执行合并。"
fi
