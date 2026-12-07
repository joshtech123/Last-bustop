import sys, json, base64, subprocess, time
from playwright.sync_api import sync_playwright
cfg = json.load(open(sys.argv[1]))
srv = subprocess.Popen([sys.executable, "-I", "-m", "http.server", "8766", "--bind", "127.0.0.1", "--directory", "pub"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1)
try:
    with sync_playwright() as p:
        b = p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader"])
        pg = b.new_page(); pg.on("pageerror", lambda e: print("ERR", e))
        pg.goto("http://127.0.0.1:8766/index.html"); pg.wait_for_function("window.build")
        r = pg.evaluate("c => window.build(c)", cfg)
        open(sys.argv[2], "wb").write(base64.b64decode(r["b64"])); print("ok", r["skins"])
        b.close()
finally:
    srv.kill()
