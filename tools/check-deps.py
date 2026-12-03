#!/usr/bin/env python3
"""
Gate A 的一部分：验证 odin2thor 的完整依赖闭包在上游可用。

检查内容：
  1. 根设备树仓库存在，且指定分支存在
  2. 递归解析 lineage.dependencies，所有依赖仓库与分支都存在
  3. 厂商 blobs 仓库（TheMuppets）存在，且分支存在
  4. 设备树中的 lunch 目标可达（AndroidProducts.mk）

任何一项失败 -> 退出码 1。

用法：./tools/check-deps.py [--branch lineage-24.0]
"""
import argparse
import json
import os
import sys
import urllib.request

DEVICE_ORG = "LineageOS"
DEVICE_REPO = "android_device_ayn_odin2thor"
DEVICE_PATH = "device/ayn/odin2thor"
VENDOR_ORG = "TheMuppets"
VENDOR_REPO = "proprietary_vendor_ayn_qcs8550-common"
VENDOR_PATH = "vendor/ayn/qcs8550-common"

OK, FAIL = "  \033[32m✓\033[0m", "  \033[31m✗\033[0m"
failures = []


def fail(msg):
    failures.append(msg)
    print(f"{FAIL} {msg}")


def ok(msg):
    print(f"{OK} {msg}")


def http(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": "thor-preflight"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")


def repo_branch_exists(org, repo, branch):
    """用 GitHub API 判断 org/repo 的 branch 是否存在"""
    url = f"https://api.github.com/repos/{org}/{repo}/branches/{branch}"
    try:
        http(url)
        return True
    except Exception:
        return False


def raw(org, repo, branch, path):
    return http(f"https://raw.githubusercontent.com/{org}/{repo}/{branch}/{path}")


def resolve_deps(branch):
    """递归解析设备树依赖，返回 [(repo, path)]"""
    seen, queue = {}, [(DEVICE_REPO, DEVICE_PATH)]
    while queue:
        repo, path = queue.pop(0)
        if path in seen:
            continue
        seen[path] = repo
        try:
            deps = json.loads(raw(DEVICE_ORG, repo, branch, "lineage.dependencies"))
        except Exception:
            deps = []
        for d in deps:
            r, p = d.get("repository"), d.get("target_path")
            if r and p and p not in seen:
                queue.append((r, p))
        # kernel 类型依赖带 version 字段，repo 名在 repository
    return seen


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--branch", default=os.environ.get("BRANCH", "lineage-24.0"))
    args = ap.parse_args()
    branch = args.branch

    print(f"\n[a] 根设备树  ({DEVICE_ORG}/{DEVICE_REPO} @ {branch})")
    if repo_branch_exists(DEVICE_ORG, DEVICE_REPO, branch):
        ok(f"{DEVICE_PATH}  <-  {DEVICE_REPO}")
    else:
        fail(f"{DEVICE_REPO} 缺少分支 {branch}")

    print(f"\n[b] 依赖闭包")
    deps = resolve_deps(branch)
    if len(deps) < 2:
        fail("依赖解析结果异常（少于 2 个项目）")
    for path, repo in sorted(deps.items()):
        if path == DEVICE_PATH:
            continue
        if repo_branch_exists(DEVICE_ORG, repo, branch):
            ok(f"{path:<32} <- {repo}")
        else:
            fail(f"{repo} 缺少分支 {branch}（{path}）")

    print(f"\n[c] 厂商 blobs  ({VENDOR_ORG}/{VENDOR_REPO} @ {branch})")
    if repo_branch_exists(VENDOR_ORG, VENDOR_REPO, branch):
        ok(f"{VENDOR_PATH}  <-  {VENDOR_REPO}")
        try:
            raw(VENDOR_ORG, VENDOR_REPO, branch, "BoardConfigVendor.mk")
            ok("BoardConfigVendor.mk 存在")
        except Exception:
            fail("BoardConfigVendor.mk 缺失（设备树会 include 失败）")
    else:
        fail(f"{VENDOR_REPO} 缺少分支 {branch}")

    print(f"\n[d] lunch 目标")
    try:
        products = raw(DEVICE_ORG, DEVICE_REPO, branch, "AndroidProducts.mk")
        import re
        targets = re.findall(r"lineage_odin2thor[\w-]*\.mk", products)
        if targets:
            ok(f"AndroidProducts.mk 引用: {', '.join(sorted(set(targets)))}")
        else:
            fail("AndroidProducts.mk 中未找到 lineage_odin2thor 产品定义")
    except Exception:
        fail("无法读取 AndroidProducts.mk")

    print()
    if failures:
        print(f"\033[31mGate A 失败：{len(failures)} 项\033[0m")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("\033[32mGate A 通过\033[0m")
    return 0


if __name__ == "__main__":
    sys.exit(main())
