"""Stage, switch or roll back Kopiur apps in Git. Requires Python 3 and PyYAML."""
import argparse
import re
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
BASE = "../../../../components/kopiur/"
STAGE = BASE + "repository"
SWITCH = BASE + "cutover"


def inventory():
    # Fixed slots keep every existing schedule stable when adding another app.
    slots = {}
    for line in Path(__file__).with_suffix(".txt").read_text().splitlines():
        slot, app = line.split()
        i = int(slot)
        if app in slots or i in slots.values() or not 0 <= i < 80:
            raise ValueError(f"Invalid or duplicate slot: {line}")
        slots[app] = i
    return slots


def schedules(slot):
    # 80 slots. Full starts are even minutes, quick starts odd minutes.
    full = 18 * slot + 2
    quick = (18 * slot + 121 + 4 * (slot // 20)) % 360
    hours = ",".join(str(h) for h in range(quick // 60, 24, 6))
    return f"{full % 60} {full // 60} * * *", f"{quick % 60} {hours} * * *"


def apps():
    for path in sorted((ROOT / "kubernetes/apps").rglob("ks.yaml")):
        text = path.read_text()
        if BASE not in text:
            continue
        chunks = re.split(r"(?m)(^---[ \t]*\n)", text)
        for i, doc in enumerate(chunks):
            if BASE not in doc:
                continue
            spec = yaml.safe_load(doc)["spec"]
            components = spec.get("components", [])
            if not any(BASE + t in components for t in ("backup", "backup-nopvc", "snapshot-only")):
                continue
            ns = spec.get("targetNamespace", path.relative_to(ROOT / "kubernetes/apps").parts[0])
            app = spec["postBuild"]["substitute"]["APP"]
            yield f"{ns}/{app}", path, chunks, i, spec


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["directories", "check", "stage", "cutover", "rollback"])
    parser.add_argument("apps", nargs="*")
    args = parser.parse_args()
    slots = inventory()
    selected = set(args.apps)
    if args.action != "check" and not selected:
        parser.error("Choose explicit namespace/app pairs")
    if selected - slots.keys():
        parser.error(f"Unknown apps: {selected - slots.keys()}")
    seen, changes = set(), {}
    for key, path, chunks, i, spec in apps():
        if key in seen or key not in slots:
            raise ValueError(f"Missing slot or duplicate app: {key}")
        seen.add(key)
        full, quick = schedules(slots[key])
        variables = dict(KOPIUR_NAMESPACE=key.split("/")[0], KOPIUR_FULL=full, KOPIUR_QUICK=quick)
        components = spec["components"]
        staged, active = STAGE in components, SWITCH in components
        if active and not staged:
            raise ValueError(f"{key}: cutover requires repository")
        if staged and not variables.items() <= spec["postBuild"]["substitute"].items():
            raise ValueError(f"{key}: schedule or namespace differs from inventory")
        if args.action == "check":
            print(key, "active" if active else "staged" if staged else "shared", full, quick)
            continue
        if key not in selected:
            continue
        if args.action == "directories":
            ns, app = key.split("/")
            if not all(re.fullmatch(r"[a-z0-9][a-z0-9.-]*", x) for x in (ns, app)):
                raise ValueError(f"Invalid path: {key}")
            values = spec["postBuild"]["substitute"]
            uid, gid = (int(values.get("KOPIUR_REPO_" + k[-3:], values.get(k, 1000))) for k in ("KOPIUR_PUID", "KOPIUR_PGID"))
            # Run on TrueNAS. Never change ownership of existing backup data.
            root = "/mnt/tank/kopia"
            print(f"test -d {root} && test ! -L {root} || exit 1")
            print(f"test ! -L {root}/{ns} || exit 1")
            print(f"test -d {root}/{ns} || mkdir -m 0711 {root}/{ns} || exit 1")
            print(f"test ! -L {root}/{key} || exit 1")
            print(f"test -d {root}/{key} || install -d -m 0700 -o {uid} -g {gid} {root}/{key} || exit 1")
            print(f"""test "$(stat -c '%u:%g:%a' {root}/{key})" = '{uid}:{gid}:700' || exit 1""")
            continue
        doc = chunks[i]
        if args.action == "stage" and not staged:
            doc, count = re.subn(r"(?m)^    - (?:\.\./){4}components/kopiur/(?:backup|backup-nopvc|snapshot-only)[ \t]*$",
                                 lambda m: m[0] + "\n    - " + STAGE, doc)
            if count != 1 or doc.count("\n      APP:") != 1:
                raise ValueError(f"Unexpected component layout in {path}")
            additions = "".join(f'      {k}: "{v}"\n' for k, v in variables.items())
            doc = doc.replace("\n      APP:", "\n" + additions + "      APP:")
        elif args.action == "cutover" and not active:
            if not staged:
                raise ValueError(f"Stage and test {key} first")
            doc = doc.replace("    - " + STAGE, "    - " + STAGE + "\n    - " + SWITCH)
        elif args.action == "rollback" and active:
            doc = doc.replace("    - " + SWITCH + "\n", "")
        yaml.safe_load(doc)
        chunks[i] = doc
        changes[path] = chunks
    if seen != slots.keys():
        raise ValueError(f"Unused slots: {slots.keys() - seen}")
    for path, chunks in changes.items():
        path.write_text("".join(chunks))


if __name__ == "__main__":
    main()
