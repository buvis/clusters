"""B0 dry run: which HelmRelease values can go with an identical render?

Usage: b0.py <helmrelease.yaml> <chart repo url> <workdir>
Changes nothing in the repo. Leaves are scalars and lists (Helm replaces lists whole).
ponytail: tests leaves one by one, then all together; values that are only
removable as a group are missed. Good enough for a yield estimate.
"""
import copy
import glob
import subprocess
import sys

import yaml


def leaves(node, path=()):
    if isinstance(node, dict) and node:
        for key, child in node.items():
            yield from leaves(child, path + (key,))
    else:
        yield path


def without(values, path):
    out = copy.deepcopy(values)
    parents = [out]
    for key in path[:-1]:
        parents.append(parents[-1][key])
    del parents[-1][path[-1]]
    for depth in range(len(path) - 2, -1, -1):  # prune parents left empty
        if parents[depth + 1] == {}:
            del parents[depth][path[depth]]
    return out


def lookup(tree, path):
    for key in path:
        if not isinstance(tree, dict) or key not in tree:
            return KeyError
        tree = tree[key]
    return tree


def main(release_file, repo, workdir):
    doc = yaml.safe_load(open(release_file))
    name, namespace = doc["metadata"]["name"], doc["metadata"]["namespace"]
    chart, version = doc["spec"]["chart"]["spec"]["chart"], str(doc["spec"]["chart"]["spec"]["version"])
    values = doc["spec"]["values"]
    subprocess.run(["helm", "pull", chart, "--repo", repo, "--version", version, "-d", workdir], check=True)
    tgz = glob.glob(f"{workdir}/{chart}-*.tgz")[0]
    defaults = yaml.safe_load(subprocess.run(["helm", "show", "values", tgz], check=True, capture_output=True, text=True).stdout) or {}

    def render(vals):
        path = f"{workdir}/values.yaml"
        yaml.safe_dump(vals, open(path, "w"))
        run = subprocess.run(["helm", "template", name, tgz, "-n", namespace, "-f", path], capture_output=True, text=True)
        return run.stdout if run.returncode == 0 else None

    baseline = render(values)
    assert baseline, "baseline render failed"

    removable = [p for p in leaves(values) if render(without(values, p)) == baseline]
    kept, current = [], values
    for path in removable:  # apply together; keep only removals that stay identical
        trial = without(current, path)
        if render(trial) == baseline:
            kept.append(path)
            current = trial

    total = len(list(leaves(values)))
    before = len(yaml.safe_dump(values).splitlines())
    after = len(yaml.safe_dump(current).splitlines()) if current else 0
    print(f"## {name} ({chart} {version})")
    print(f"leaves: {total}, removable: {len(kept)}; values lines: {before} -> {after}")
    for path in kept:
        default = lookup(defaults, path)
        kind = "equals chart default" if default == lookup(values, path) else (
            "not in values.yaml (template default or unread)" if default is KeyError else "differs from values.yaml default, no render effect")
        print(f"- {'.'.join(map(str, path))}: {lookup(values, path)!r} [{kind}]")
    changed = [p for p in leaves(values) if p not in removable]
    assert changed, "self-check failed: no value changes the render, the comparison is not working"


if __name__ == "__main__":
    main(*sys.argv[1:4])
