#!/usr/bin/env python3
"""Structured xcresult pilot; exact identities, no test failure waiver."""
import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

def inspect(data, expected):
    expected = set(expected)
    short = {}
    for full in expected:
        short.setdefault(full.split("/",1)[1], []).append(full)
    rows = []
    def visit(node, target=None):
        kind = node.get("nodeType")
        name = node.get("name","")
        ident = node.get("nodeIdentifier","")
        if kind in ("Test Target","Test Bundle"):
            for value in (name,ident):
                if isinstance(value,str) and value.removesuffix(".xctest") in ("MomentsPersonalTests","MomentsPersonalUITests"):
                    target = value.removesuffix(".xctest")
        if kind == "Test Case":
            ident = re.sub(r"\(\)$","",ident)
            match = ident if ident in expected else (target+"/"+ident if target else None)
            if match not in expected and not target and len(short.get(ident,[])) == 1:
                match = short[ident][0]
            rows.append({"id":match or ident,"result":node.get("result","Unknown"),"duration":node.get("duration")})
            return
        for child in node.get("children",[]):
            visit(child,target)
    for root in data["testNodes"]:
        visit(root)
    count=Counter(r["id"] for r in rows)
    errors=[r for r in rows if r["result"]!="Passed"]
    missing=sorted(expected-set(count))
    extra=sorted(set(count)-expected)
    duplicates=sorted(k for k,v in count.items() if v!=1)
    return {"exact_pass":bool(expected) and not (errors or missing or extra or duplicates),
            "executed":len(rows),"expected":len(expected),"missing":missing,"unexpected":extra,"duplicates":duplicates,
            "non_pass":errors,"tests":rows}

def self_check():
    unit="MomentsPersonalTests/Fake/testA"
    ui="MomentsPersonalUITests/Fake/testB"
    a={"nodeType":"Test Case","nodeIdentifier":"Fake/testA()","result":"Passed"}
    b={"nodeType":"Test Case","nodeIdentifier":"Fake/testB()","result":"Passed"}
    def fixture(*nodes): return {"testNodes":[{"nodeType":"Test Plan","children":list(nodes)}]}
    assert inspect(fixture(a,b),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a,a,b),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a,{**b,"result":"Skipped"}),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a,{**b,"result":"Failed"}),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a,b,{**b,"nodeIdentifier":"Fake/testC()"}),[unit,ui])["exact_pass"]
    assert not inspect(fixture(a),[unit,"MomentsPersonalUITests/Fake/testA"])["exact_pass"]
    assert inspect(fixture({"nodeType":"Test Target","name":"MomentsPersonalTests","children":[a]},
                           {"nodeType":"Test Target","name":"MomentsPersonalUITests","children":[a]}),
                   [unit,"MomentsPersonalUITests/Fake/testA"])["exact_pass"]
    print("Structured result parser: 8 positive/negative checks passed.")

def main():
    if sys.argv[1:] == ["--self-check"]:
        self_check(); return
    result, plan, unit, output, index = sys.argv[1:]
    expected = json.loads(Path(plan).read_text())
    expected = [x for group in expected for x in group] if index=="all" else expected[int(index)]
    if unit != "-":
        expected += json.loads(Path(unit).read_text())
    raw=subprocess.check_output(["xcrun","xcresulttool","get","test-results","tests","--path",result],timeout=30)
    evidence=inspect(json.loads(raw),expected)
    Path(output).write_text(json.dumps(evidence,indent=2)+"\n")
    print(json.dumps({k:v for k,v in evidence.items() if k!="tests"}))
    if not evidence["exact_pass"]:
        raise SystemExit("Structured proof mismatch (pilot; existing strict verifier remains authoritative)")
if __name__=="__main__":
    main()
