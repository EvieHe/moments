"""Run against packed V4 HTML. Requires playwright and Chromium.
python3 test-browser.py [Moments-Two-Steps.html]
"""
from pathlib import Path
import sys
from playwright.sync_api import sync_playwright, expect

path = Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).with_name("Moments-Two-Steps.html")
with sync_playwright() as pw:
    browser=pw.chromium.launch(headless=True,args=["--no-sandbox"])
    p=browser.new_page(viewport={"width":1280,"height":900}, reduced_motion="reduce")
    errors=[]
    p.on("pageerror", lambda error: errors.append(str(error)))
    p.goto(path.resolve().as_uri())
    p.wait_for_function("window.v4Ready === true")
    def click(action):
        p.locator('[data-do="'+action+'"]').first.click()
    def state():
        return p.evaluate("window.v4Test.state")
    def route(r):
        assert state()["route"]==r, (r,state()["route"])
    def reset(new=False):
        click("new" if new else "regular")
    def add_photos(*ids):
        click("plus"); click("photo")
        for k in ids: click("select:"+k)
        click("pick-done"); route("style")
    reset(); click("month-create"); route("calstyle"); click("apply:quiet"); route("result")
    assert len(state()["pages"])==1 and state()["pages"][0]["marks"]["16"]=="cake"
    assert "3" not in state()["pages"][0]["marks"]
    print("PASS A01 calendar context and missing dates")
    reset(True); click("month-create"); click("template:quiet"); route("detail"); click("use-template")
    route("editor"); assert not state()["pages"] and not state()["draft"]["media"] and not state()["draft"]["marks"]
    click("draft-done"); route("result"); assert len(state()["pages"])==1
    print("PASS A02 empty month")
    reset(); assert p.locator("#root [data-do=daily-create]").count()==0
    assert p.locator("#root .flowrow button").count()==1
    assert p.locator("#root [data-do=month-create]").inner_text().strip()==""
    click("daily-open"); click("daily-create"); route("style"); click("apply:busy"); assert len(state()["pages"][0]["media"])==3
    print("PASS A03 daily multiple stickers")
    reset(); click("plus"); click("template:pink"); click("use-template")
    route("editor"); assert not state()["pages"] and state()["draft"]["media"]==[]
    click("draft-done"); route("result"); assert len(state()["pages"])==1
    print("PASS A04 empty template")
    reset(); click("plus"); click("template:busy"); click("fill-photo"); click("select:cat"); click("source:sticker"); click("select:cake")
    click("back"); route("detail"); click("fill-photo"); assert state()["session"]["media"]==["cat","cake"]
    click("pick-done"); route("result"); assert state()["pages"][0]["media"]==["cat","cake"]
    print("PASS A05 mixed selection, back, one confirmation")
    reset(); add_photos("cat","coffee","flower"); assert not state()["pages"]; click("apply:layout1")
    assert state()["pages"][0]["kind"]=="layout1" and len(state()["pages"][0]["media"])==3
    print("PASS A06 explicit layout")
    reset(); add_photos("cat","coffee"); click("apply:free"); assert state()["pages"][0]["kind"]=="free"
    print("PASS A07 free import")
    reset(); click("plus"); click("center-tab:sticker"); click("select:cake"); click("select:latte"); click("to-style"); click("style-tab:template"); click("apply:pink")
    assert state()["pages"][0]["media"]==["cake"] and state()["pages"][0]["overflow"]==["latte"]
    print("PASS A08 overflow")
    reset(); add_photos("cat","coffee"); click("back"); route("picker"); assert state()["session"]["media"]==["cat","coffee"]
    click("cancel"); route("home"); assert not state()["pages"]
    print("PASS A09 cancel and back")
    reset(); click("plus"); click("photo"); click("select:cat"); p.evaluate("window.v4Test.failImport('coffee')"); click("retry:coffee"); assert state()["session"]["media"]==["cat","coffee"]
    print("PASS A10 simulated import retry")
    click("pick-done"); p.evaluate("window.v4Test.failCommit(true)"); click("apply:free"); route("style"); assert not state()["pages"]
    p.evaluate("window.v4Test.failCommit(false)"); click("apply:free"); p.evaluate("window.v4Test.handle('apply:free')"); assert len(state()["pages"])==1
    print("PASS A11 failed commit and duplicate guard")
    reset(); click("book:生活手帐"); click("plus"); click("blank"); route("editor"); assert not state()["pages"] and state()["draft"]["book"]=="生活手帐"
    click("draft-done"); route("result"); click("result-close"); click("plus"); click("target"); click("choose-page:1"); click("blank"); assert len(state()["pages"])==1 and not state()["pages"][0]["additions"]
    click("result-close"); click("plus"); click("target"); click("choose-page:1"); click("photo"); click("select:cat"); click("pick-done"); click("apply:free"); assert len(state()["pages"])==1 and len(state()["pages"][0]["additions"])==1
    print("PASS A12 context and append")
    reset(True); click("plus"); click("make"); click("select:cat"); click("pick-done"); click("review-confirm"); assert len(state()["library"])==1 and not state()["pages"]
    click("daily-add"); click("select:coffee"); click("pick-done"); click("review-confirm"); assert len(state()["library"])>=1
    assert set(p.evaluate("Object.keys(window.v4Test.records[12])"))=={"16"}
    print("PASS A13 simulated collection and daily isolation")
    reset(); click("plus"); click("blank"); route("editor"); click("result-close"); assert not state()["pages"] and not state()["draft"]
    print("PASS A16 demo discard draft")
    reset(True); click("month-create"); click("template:blue"); click("fill-photo"); click("select:cat"); click("pick-done"); assert state()["pages"][0]["marks"]=={} and state()["pages"][0]["manualSlots"]=={"1":"cat"}
    print("PASS A18 demo manual slots are not date records")
    reset(); click("plus"); click("center-tab:sticker"); click("select:cake"); click("center-tab:template"); click("template:pink"); assert state()["session"]["media"]==["cake"]; click("cancel"); assert not state()["pages"]
    click("plus"); click("photo"); click("select:cat"); p.evaluate("window.v4Test.failImport('coffee',1)"); click("select:flower"); click("retry:coffee"); assert state()["session"]["media"]==["cat","coffee","flower"]; click("cancel")
    print("PASS A21 demo cross-tab and retry position")
    assert not errors, errors
    p.set_viewport_size({"width":375,"height":667})
    click("plus"); expect(p.get_by_role("dialog",name="创作")).to_be_visible()
    assert p.locator("#veil [data-do=back]").count()==0
    assert p.locator("#toast").is_hidden()
    assert p.evaluate("document.documentElement.scrollWidth <= innerWidth")
    p.screenshot(path=str(path.with_name("v4-narrow.png")))
    print("PASS A15 narrow dialog smoke (not native performance)")
    browser.close()
