#!/usr/bin/env python3
"""
核对 snippets/thor.xml 与设备树真实依赖链是否一致。

设备树的依赖由 lineage.dependencies 声明（roomservice 靠它拉取）。
我们在清单里显式写死，好处是可复现；代价是上游若是增删依赖，清单会过期。
本脚本递归解析依赖链并与清单比对，提前发现差异。

用法：
    ./tools/check-device-deps.py                    # 联网从 GitHub 读依赖
    ./tools/check-device-deps.py --tree ~/lineage-24  # 从本地源码树读（离线）

退出码：0 一致；1 有差异
"""
import argparse
import json
import os
import sys
import urllib.request
import xml.etree.ElementTree as ET

ORG = "LineageOS"
BRANCH = os.environ.get("BRANCH", "lineage-24.0")
ROOT_REPO = "android_device_ayn_odin2thor"
ROOT_PATH = "device/ayn/odin2thor"

SNIPPET = os.path.join(os.path.dirname(__file__), "..", "snippets", "thor.xml")


def read_snippet():
    """返回 {(name, path)} 以及 path->name 映射"""
    tree = ET.parse(SNIPPET)
    out = {}
    for p in tree.getroot().findall("project"):
        out[p.get("path")] = p.get("name")
    return out


def deps_from_github(repo):
    url = f"https://raw.githubusercontent.com/{ORG}/{repo}/{BRANCH}/lineage.dependencies"
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            return json.load(r)
    except Exception:
        return []


def deps_from_tree(tree_root, path):
    f = os.path.join(tree_root, path, "lineage.dependencies")
    if not os.path.exists(f):
        return []
    with open(f) as fh:
        return json.load(fh)


def resolve(get_deps):
    """递归解析依赖，返回 {path: repo}"""
    seen = {}
    queue = [(ROOT_REPO, ROOT_PATH)]
    while queue:
        repo, path = queue.pop(0)
        if path in seen:
            continue
        seen[path] = repo
        for dep in get_deps(repo):
            r, p = dep.get("repository"), dep.get("target_path")
            if r and p and p not in seen:
                queue.append((r, p))
    return seen


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tree", help="本地源码树路径（离线模式）")
    args = ap.parse_args()

    declared = read_snippet()
    if args.tree:
        actual = resolve(lambda r: deps_from_local(args.tree, r))
    else:
        actual = resolve(deps_from_github)

    print(f"清单 snippets/thor.xml : {len(declared)} 个")
    print(f"设备树依赖链         : {len(actual)} 个")
    print()

    missing = {k: v for k, v in actual.items() if k not in declared}
    extra = {k: v for k, v in declared.items() if k not in actual}
    wrong = {k: (v, declared[k]) for k, v in actual.items()
             if k in declared and declared[k] != v}

    if not (missing or extra or wrong):
        print("✅ 完全一致")
        for p in sorted(declared):
            print(f"    {p}  ->  {declared[p]}")
        return 0

    if missing:
        print("❌ 清单缺少以下项目（上游新增了依赖）：")
        for p, r in missing.items():
            print(f"    <project path=\"{p}\" name=\"{r}\" remote=\"github\" revision=\"{BRANCH}\" />")
    if extra:
        print("⚠️  清单多出以下项目（上游已移除）：")
        for p, r in extra.items():
            print(f"    {p}  ->  {r}")
    if wrong:
        print("⚠️  仓库名不一致：")
        for p, (a, d) in wrong.items():
            print(f"    {p}: 上游={a}  清单={d}")
    return 1


def deps_from_local(tree_root, repo):
    """离线模式下按已知路径映射找依赖"""
    mapping = {
        "android_device_ayn_qcs8550-common": "device/ayn/qcs8550-common",
        "android_hardware_ayn": "hardware/ayn",
        "android_kernel_ayn_qcs8550": "kernel/ayn/qcs8550",
        "android_kernel_ayn_qcs8550-devicetrees": "kernel/ayn/qcs8550-devicetrees",
        "android_kernel_ayn_qcs8550-modules": "kernel/ayn/qcs8550-modules",
        "android_kernel_ayn_common-modules": "kernel/ayn/common-modules",
    }
    p = mapping.get(repo)
    return deps_from_tree(tree_root, p) if p else []


if __name__ == "__main__":
    sys.exit(main())
