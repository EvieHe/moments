#!/usr/bin/env python3
"""Factual triage. No automatic waiver or failure-to-success promotion."""
import json
import re
import sys
from pathlib import Path

def classify(log):
    outcomes=re.findall(r"Test Case '-\[(MomentsPersonal(?:UI)?Tests)\.(\w+) (test\w+)\]' (passed|failed|skipped)",log)
    failed=[{"target":t,"suite":s,"method":m,"outcome":o} for t,s,m,o in outcomes if o!="passed"]
    status="test-failure" if failed else ("passed-log" if outcomes and "** TEST SUCCEEDED **" in log else "incomplete-or-infrastructure")
    return {"classification":status,"failed":failed,"passed":sum(o=="passed" for _,_,_,o in outcomes)}

def main():
    if sys.argv[1]=="--self-check":
        good="Test Case '-[MomentsPersonalUITests.S testA]' passed (1 seconds).\n** TEST SUCCEEDED **"
        bad="Test Case '-[MomentsPersonalTests.S testB]' failed (1 seconds)."
        assert classify(good)["classification"]=="passed-log"
        assert classify(bad)["failed"][0]["method"]=="testB"
        assert classify("boot timeout")["classification"]=="incomplete-or-infrastructure"
        assert classify(good+"\n"+bad)["classification"]=="test-failure"
        print("Failure report: 4 checks passed.")
        return
    path=Path(sys.argv[1])
    result=classify(path.read_text(errors="replace")) if path.exists() else {"classification":"no-test-log","failed":[],"passed":0}
    Path(sys.argv[2]).write_text(json.dumps(result,indent=2)+"\n")
    print(json.dumps(result))
if __name__=="__main__":
    main()
