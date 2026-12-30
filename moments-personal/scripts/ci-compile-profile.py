#!/usr/bin/env python3
"""Summarize compiler diagnostics; never treat cache remarks as acceptance."""
import argparse, os, re
from pathlib import Path

HOT = re.compile(r"((?:App|Tests|UITests)/[^\n:]+\.swift):(\d+):(\d+): warning: (.+?) took (\d+(?:\.\d+)?)ms to type-check")
TIMING = re.compile(r"(SwiftCompile|SwiftEmitModule|SwiftDriver) \((\d+) tasks?\) \| ([\d.]+) seconds")
CACHE = re.compile(r"(?:compilation cache|compile cache|cache hit|cache miss|cache key|replay)", re.I)
def summarize(text):
    by_location = {}
    for path, line, col, desc, ms in HOT.findall(text):
        key=(path,int(line),int(col),desc[:100])
        by_location[key]=max(float(ms),by_location.get(key,0))
    hot=sorted(by_location.items(),key=lambda pair:pair[1],reverse=True)[:20]
    timing=TIMING.findall(text)
    evidence=[]
    for line in text.splitlines():
        if CACHE.search(line) and ("remark:" in line.lower() or "cache hit" in line.lower() or "cache miss" in line.lower()):
            clean=line.strip()[:240]
            if clean not in evidence and len(evidence)<20: evidence.append(clean)
    return hot,timing,evidence

def self_check():
    log="/runner/App/Editor.swift:10:2: warning: expression took 840ms to type-check (limit: 250ms)\n"
    log+= "/runner/App/Editor.swift:10:2: warning: expression took 800ms to type-check (limit: 250ms)\n"
    log+= "/runner/App/View.swift:4:1: warning: function 'body' took 1300ms to type-check\n"
    log+= "SwiftCompile (9 tasks) | 1122.376 seconds\nremark: cache miss\n"
    hot,timing,evidence=summarize(log)
    assert len(hot)==2 and hot[0][1]==1300 and hot[1][1]==840
    assert timing==[("SwiftCompile","9","1122.376")]
    assert evidence==["remark: cache miss"]
    assert summarize("")==([],[],[])
    print("Compiler profile: 4 contract checks passed.")

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("log",nargs="?");ap.add_argument("--label",default="Swift")
    ap.add_argument("--self-check",action="store_true")
    args=ap.parse_args()
    if args.self_check: self_check();return
    f=Path(args.log)
    if not f.is_file(): print("No compiler log available; profile unverified.");return
    hot,timing,evidence=summarize(f.read_text(errors="replace"))
    lines=["### "+args.label+" compiler profile"]
    lines += [f"- {kind}: {secs}s cumulative task time ({count} tasks)" for kind,count,secs in timing]
    if hot:
        lines += ["","| Type-check hotspot | ms |","|---|---:|"]
        lines += [f"| {path}:{line}:{col} | {ms:.1f} |" for (path,line,col,_),ms in hot]
    else: lines += ["No long-type-check warning observed (not proof of fast compilation; cache may have replayed)."]
    lines += ["","Cache diagnostics (raw, not a performance guarantee):"] + ["- "+line.replace("|"," ") for line in evidence]
    if not evidence: lines.append("- No compiler cache evidence in this log.")
    out="\n".join(lines)
    print(out)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"],"a",encoding="utf-8") as stream: stream.write(out+"\n")

if __name__=="__main__": main()
