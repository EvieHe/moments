#!/usr/bin/env python3
"""Inspect actual iPhoneOS ARM64 function prologues; not a runtime stack trace.
Fail closed on missing critical symbols or unbounded stack adjustments in them.
"""
import re
import subprocess
import sys

LIMIT = 64 * 1024
ROOT = ("PersonalRoot",)
CRITICAL = ("directGroupDock", "paperDockContent", "paperToolbar", "paperFooter", "paperViewport", "paperInspectorContent", "directLayoutLibrary", "directGroupParameters")
IMM = r"#?(0x[0-9a-fA-F]+|[0-9]+)"
LABEL = re.compile(r"^\s*(\S+):\s*$")
INS = re.compile(r"^\s*[0-9a-fA-F]{8,16}\s+(?:[0-9a-fA-F]{8}\s+)?([a-z][a-z0-9.]*)\s*(.*?)\s*$")

def frame(rows):
    # Count preindexed saves and explicit decrements in the entry block.
    # Track mov/movz/movk constants for Apple's stack probe / register forms.
    regs = {}
    total = 0
    probe = 0
    unknown = []
    for op, arg in rows[:64]:
        raw_arg = arg
        arg = arg.split(";")[0].strip()
        m = re.fullmatch(r"(?:[xw])(\d+),\s*" + IMM + r"(?:,\s*lsl\s*#(\d+))?", arg)
        if op in ("mov", "movz", "movk") and m:
            n, value, shift = m.groups()
            v = int(value, 0)
            sh = int(shift or 0)
            if op == "movk":
                regs[n] = (regs.get(n, 0) & ~(0xffff << sh)) | (v << sh)
            else:
                regs[n] = v << sh
        if op in ("stp", "str", "stur"):
            m = re.search(r"\[sp,\s*#-(0x[0-9a-fA-F]+|[0-9]+)\]!", arg)
            if m:
                total += int(m.group(1), 0)
        if op == "sub" and re.match(r"sp,\s*sp,", arg):
            m = re.fullmatch(r"sp,\s*sp,\s*" + IMM + r"(?:,\s*lsl\s*#(\d+))?", arg)
            if m:
                total += int(m.group(1), 0) << int(m.group(2) or 0)
            else:
                m = re.fullmatch(r"sp,\s*sp,\s*x(\d+)", arg)
                if m and m.group(1) in regs:
                    total += regs[m.group(1)]
                else:
                    unknown.append(arg)
        if op == "bl" and "chkstk" in raw_arg:
            if "9" in regs:
                probe = max(probe, regs["9"])
            else:
                unknown.append("stack probe size not decoded")
        if op in ("ret", "retab", "b", "br") or op.startswith("b.") or op in ("cbz", "cbnz", "tbz", "tbnz"):
            break
    return max(total, probe), unknown

def parse(output):
    current = None
    rows = []
    for line in output.splitlines():
        label = LABEL.match(line)
        if label:
            if current is not None:
                yield current, rows
            current, rows = label.group(1), []
        else:
            m = INS.match(line)
            if current is not None and m:
                rows.append(m.groups())
    if current is not None:
        yield current, rows

def main(binary):
    out = subprocess.check_output(["xcrun", "otool", "-tvV", binary], text=True)
    found = set()
    reports = []
    problems = []
    entries = list(parse(out))
    # Swift's mangling substitutes words from the module name (e.g.
    # PersonalRoot can become 0B4Root). Match demangled symbols, not text
    # guesses against the mangled identifiers.
    names = subprocess.check_output(
        ["xcrun", "swift-demangle", "--compact"],
        input="\n".join(name for name, _ in entries) + "\n", text=True
    ).splitlines()
    if len(names) != len(entries):
        raise RuntimeError("Cannot reliably demangle device symbols")
    for name, (_, rows) in zip(names, entries):
        if not any(key in name for key in ROOT):
            continue
        matching = [key for key in CRITICAL if key in name]
        size, unknown = frame(rows)
        if matching and rows:
            found.update(matching)
        if size >= 16384 or matching:
            reports.append((size, name, unknown))
        if size > LIMIT:
            problems.append(f"{size} bytes exceeds {LIMIT}: {name}")
        if matching and unknown:
            problems.append(f"Unresolved critical prologue {name}: {unknown}")
    # At minimum the deliberately non-inlined failing function must be in
    # the unstripped device executable; other functions may be inlined.
    if "directGroupDock" not in found:
        problems.append("Missing directGroupDock symbol: no valid device audit")
    for size, name, unknown in sorted(reports, reverse=True):
        print(f"{size:8d} {name} {'UNRESOLVED ' + str(unknown) if unknown else ''}")
    print("Critical names observed:", ", ".join(sorted(found)))
    for issue in problems:
        print("ERROR:", issue, file=sys.stderr)
    print("Static entry-frame audit only; dynamic allocations and aggregate runtime depth require Release UI/device testing.")
    return bool(problems)

def self_check():
    assert frame([("stp", "x29, x30, [sp, #-16]!"), ("sub", "sp, sp, #0x20, lsl #12")])[0] == 131088
    assert frame([("mov", "w9, #0x1234"), ("movk", "w9, #0x1, lsl #16"), ("sub", "sp, sp, x9")]) == (70196, [])
    assert frame([("sub", "sp, sp, x8")])[1]
    assert frame([("mov", "x9, #0x2000"), ("bl", "0x1234 ; symbol stub for: ___chkstk_darwin"), ("sub", "sp, sp, x9")]) == (8192, [])
    assert list(parse("_symbol:\n0000000100000000\tsub\tsp, sp, #0x20\n")) == [("_symbol", [("sub", "sp, sp, #0x20")])]
    print("ARM64 prologue parser self-check passed")

if __name__ == "__main__":
    self_check()
    if sys.argv[1] != "--self-check":
        sys.exit(main(sys.argv[1]))
