"""Read the generated HTML with no network, in a disposable headless Edge."""
from pathlib import Path
import hashlib, json, os, sys
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[2]
pagefile=(root/sys.argv[1]).resolve()
assert pagefile.is_relative_to(root) and pagefile.suffix=='.html'
dest=root/'tests/output'/sys.argv[2]
assert dest.resolve().parent==root/'tests/output'
dest.mkdir(exist_ok=True)
runtime=root/'tests/runtime/stage'/dest.name
env=os.environ.copy()
for k in ('APPDATA','LOCALAPPDATA','TEMP','TMP'):
    folder=runtime/k
    folder.mkdir(exist_ok=True,parents=True)
    env[k]=str(folder)
env.pop("OPENAI_API_KEY",None)
os.environ.update(TEMP=str(runtime/'TEMP'),TMP=str(runtime/'TMP'))
env["PLAYWRIGHT_BROWSERS_PATH"]=str(runtime)
e={"file":pagefile.name,"sha256":hashlib.sha256(pagefile.read_bytes()).hexdigest(),"errors":[]}
with sync_playwright() as p:
    browser=p.chromium.launch(channel="msedge",headless=True,chromium_sandbox=True,env=env,args=["--disable-background-networking","--disable-sync","--no-first-run"])
    e["browser"]=browser.version
    ctx=browser.new_context(offline=True,viewport={"width":1440,"height":960})
    tab=ctx.new_page()
    tab.on("pageerror",lambda err:e["errors"].append(str(err)))
    tab.on("request",lambda req:e["errors"].append(req.url[:140]) if req.url.startswith(("http:","https:")) else None)
    tab.goto(pagefile.as_uri(),wait_until="domcontentloaded")
    tab.wait_for_function("document.querySelectorAll('#moves button').length>1",timeout=8000)
    def snapshot(key,selector=""):
        if selector:tab.locator(selector).evaluate("el=>el.scrollIntoView({block:'start'})")
        tab.wait_for_timeout(330)
        tab.screenshot(path=dest/(key+'.png'))
    def choose(id,i):
        tab.locator('#'+id+' button').nth(i).click()
    def video(id):
        duration=tab.locator('#'+id).evaluate("""async v=>{
            if (v.readyState<1) await new Promise((res,rej)=>{v.onloadedmetadata=res;v.onerror=rej})
            v.muted=true;await v.play()
            await new Promise(res=>{v.requestVideoFrameCallback(res)})
            v.pause();return v.duration}""")
        assert duration>2
        return round(duration,3)
    snapshot("front")
    e["videos"]=[]
    for i in range(3):
        choose("stages",i)
        e["videos"].append(video("action"))
        choose("people",i)
        tab.locator("#split").press("ArrowRight")
    snapshot("compare","#bodies")
    choose("cast",3)
    assert tab.locator("dialog").is_visible()
    tab.locator("#close").click()
    e["scores"]=0
    for i in range(6):
        choose("seats",i)
        for j in range(tab.locator("#lines option").count()):
            tab.locator("#lines").select_option(index=j)
            tab.locator("#next").click()
            assert tab.locator("#board .cell").count()==64 and tab.locator("#step").input_value()=="1"
            tab.locator("#moves button").last.click()
            assert tab.locator("#next").is_disabled()
            e["scores"]+=1
    choose("seats",3)
    tab.locator("#next").click()
    tab.locator("#next").click()
    snapshot("score","#games")
    for i in range(5):
        choose("threads",i)
        for j in range(tab.locator("#pins button").count()):choose("pins",j)
    tab.locator("#spoilers summary").click()
    for i in range(6):
        choose("endings",i)
        for j in range(2):
            choose("speed",j)
            e["videos"].append(video("endfilm"))
    snapshot("ending","#curtain")
    e["images"]=tab.evaluate("""async()=>{let n=0; for(const [k] of Object.entries(info.pics)){let p=new Image();p.src=image(k);await p.decode();if(p.naturalWidth===1280 && p.naturalHeight===720)n++}return n}""")
    e['layout']={}
    for width in (1600,1280,1024,820,390):
        tab.set_viewport_size({"width":width,"height":900})
        e['layout'][width]=tab.evaluate("document.documentElement.scrollWidth")
        assert tab.evaluate("Array.from(document.querySelectorAll('#board .cell')).every(c=>Math.abs(c.offsetWidth-c.offsetHeight)<=1)")
    snapshot("small","#stage")
    browser.close()
print(e)
(dest/'audit.json').write_text(json.dumps(e,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
assert e['images']==119 and e['scores']==48 and len(e['videos'])==15 and not e['errors'] and all(a==b for a,b in e['layout'].items())
