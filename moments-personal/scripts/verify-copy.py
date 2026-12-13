#!/usr/bin/env python3
"""Check reviewed candidates against both bundled localization tables."""
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parent.parent
catalog = json.loads((root / "docs/experience-polish/R01-COPY-CANDIDATES.json").read_text())
def table(path):
    result = {}
    for line in path.read_text().splitlines():
        if not line.strip() or re.fullmatch(r'\s*(?:/\*(?:[^*]|\*(?!/))*\*/|//[^\n]*)\s*', line):
            continue
        m = re.fullmatch(r'\s*("(?:[^"\\]|\\.)*")\s*=\s*("(?:[^"\\]|\\.)*");\s*', line)
        if not m:
            raise SystemExit(f"Malformed localization entry: {path}: {line}")
        k, v = map(json.loads, m.groups())
        if k in result:
            raise SystemExit(f"Duplicate localization key: {k}")
        result[k] = v
    return result

def require_exact(label, actual, expected):
    missing = sorted(expected.keys() - actual.keys())
    extra = sorted(actual.keys() - expected.keys())
    changed = sorted(k for k in expected.keys() & actual.keys() if expected[k] != actual[k])
    if missing or extra or changed:
        raise SystemExit(
            f"{label} diverges from review candidates: "
            f"missing={missing!r}, extra={extra!r}, changed={changed!r}"
        )

zh = table(root / "App/zh-Hans.lproj/Localizable.strings")
en = table(root / "App/en.lproj/Localizable.strings")
require_exact("Chinese resource", zh, catalog)
require_exact("English resource", en, {k: k for k in catalog})
for k, v in zh.items():
    assert sorted(re.findall(r'%(?:lld|@|%)', k)) == sorted(re.findall(r'%(?:lld|@|%)', v)), k
    assert v.strip(), k
info = table(root / "App/zh-Hans.lproj/InfoPlist.strings")
assert set(info) == {"NSPhotoLibraryAddUsageDescription", "NSCameraUsageDescription", "NSFaceIDUsageDescription"}
print(f"Copy resources: {len(catalog)} candidate keys in both languages; format and permission checks passed.")
