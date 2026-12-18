#!/usr/bin/env python3
"""Bundle the current frozen release plus a bounded list of verified prior builds."""
import argparse
import json
import re
from pathlib import Path

PREFIX = "MOMENTS_RELEASE_V1 "
BUILD = re.compile(r"\d+\.\d+")
VERSION = re.compile(r"\d+\.\d+\.\d+")


def clean(entry):
    if not isinstance(entry, dict):
        return None
    version, build = entry.get("version"), entry.get("build")
    changes = entry.get("changes")
    if not isinstance(version, str) or not VERSION.fullmatch(version):
        return None
    if not isinstance(build, str) or not BUILD.fullmatch(build):
        return None
    if not isinstance(changes, list) or not 1 <= len(changes) <= 8:
        return None
    result = []
    for change in changes:
        if not isinstance(change, dict):
            return None
        fields = {}
        for key, limit in (("name", 100), ("change", 400), ("check", 400)):
            value = change.get(key, "")
            if not isinstance(value, str):
                return None
            value = " ".join(value.split()).strip()
            if len(value) > limit or (key != "check" and not value):
                return None
            fields[key] = value
        result.append(fields)
    return {"version": version, "build": build, "changes": result}


def merge(current, archived, fallback):
    entries = {}
    for row in [current] + archived + fallback:
        item = clean(row)
        if item is not None:
            entries.setdefault((item["version"], item["build"]), item)
    def newest(entry):
        return tuple(map(int, entry["version"].split("."))), tuple(map(int, entry["build"].split(".")))
    return sorted(entries.values(), key=newest, reverse=True)[:40]


def load_history(path):
    if path is None or not path.is_file() or path.stat().st_size > 200_000:
        return []
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []
    return value if isinstance(value, list) else []


def self_check():
    ch = [{"name": "Layout", "change": "Stable", "check": "Undo"}]
    older = {"version": "1.0.0", "build": "38.1", "changes": ch}
    newest = dict(older, build="39.1")
    fallback = dict(older, build="36.1")
    result = merge(newest, [newest, older, {"build": "rejected"}], [fallback])
    assert [x["build"] for x in result] == ["39.1", "38.1", "36.1"]
    assert clean(dict(older, changes=[])) is None
    print("Release history merge and validation passed.")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-check", action="store_true")
    parser.add_argument("--build")
    parser.add_argument("--version", default="1.0.0")
    parser.add_argument("--request", type=Path, default=Path("TestFlightRequest.txt"))
    parser.add_argument("--output", type=Path, default=Path("App/ReleaseNotesHistory.json"))
    parser.add_argument("--history", type=Path)
    args = parser.parse_args()
    if args.self_check:
        self_check()
        return
    lines = [x[len(PREFIX):] for x in args.request.read_text(encoding="utf-8").splitlines() if x.startswith(PREFIX)]
    if not lines:
        raise SystemExit("Missing frozen release notes manifest")
    request = json.loads(lines[-1])
    current = clean({"version": args.version, "build": args.build, "changes": request.get("modules")})
    if current is None:
        raise SystemExit("Invalid current build summary")
    merged = merge(current, load_history(args.history), load_history(args.output))
    args.output.write_text(json.dumps(merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("Embedded release records:", len(merged))


if __name__ == "__main__":
    main()
