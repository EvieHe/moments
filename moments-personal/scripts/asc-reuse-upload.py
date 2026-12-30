#!/usr/bin/env python3
"""Use an exact existing upload unless Apple proves it invalid or expired."""
import importlib.util, os, re, sys
from pathlib import Path
spec=importlib.util.spec_from_file_location("asc_preflight",Path(__file__).with_name("asc-app-preflight.py"))
asc=importlib.util.module_from_spec(spec);spec.loader.exec_module(asc)
def should_reuse(rows,build):
    matches=[x.get("attributes",{}) for x in rows if x.get("attributes",{}).get("version")==build]
    if len(matches)!=1: return True,"Apple exact build visibility unconfirmed"
    item=matches[0]
    if item.get("expired") is True or item.get("processingState") in ("FAILED","INVALID"):
        return False,"Apple confirmed existing exact build invalid or expired"
    return True,"Apple build "+str(item.get("processingState","unknown"))+"; installability separate"
def main():
    build=os.environ["EXISTING_BUILD"]
    if not re.fullmatch(r"\d+\.\d+",build): raise ValueError("invalid exact build")
    reuse=True;reason="Apple status unavailable; don't duplicate a verified upload"
    try:
        jwt=asc.token(*(os.environ[x].strip() for x in ("ASC_KEY_ID","ASC_ISSUER_ID","ASC_PRIVATE_KEY")))
        status,data=asc.fetch(jwt,"reuse app","/v1/apps",{"filter[bundleId]":asc.BUNDLE})
        apps=[x for x in (data or {}).get("data",[]) if x.get("attributes",{}).get("bundleId")==asc.BUNDLE]
        if status==200 and len(apps)==1:
            status,data=asc.fetch(jwt,"exact uploaded build","/v1/builds",{"filter[app]":apps[0]["id"],"filter[version]":build})
            if status==200: reuse,reason=should_reuse((data or {}).get("data",[]),build)
    except (KeyError,ValueError,OSError): pass
    print(reason)
    with open(os.environ["GITHUB_OUTPUT"],"a") as out: out.write("reuse="+str(reuse).lower()+"\n")
def self_check():
    b="7.1"
    def row(state,expired=False,version=b): return {"attributes":{"version":version,"processingState":state,"expired":expired}}
    assert should_reuse([row("VALID")],b)[0]
    assert should_reuse([row("PROCESSING")],b)[0]
    assert not should_reuse([row("INVALID")],b)[0]
    assert not should_reuse([row("VALID",True)],b)[0]
    assert should_reuse([],b)[0] and should_reuse([row("FAILED",version="8.1")],b)[0]
    print("ASC exact reuse: 6 contract checks passed")
if __name__=="__main__":
    if sys.argv[1:]==["--self-check"]: self_check()
    else: main()
