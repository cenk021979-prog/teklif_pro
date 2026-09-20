import asyncio
import json
import os
import subprocess
import time
import urllib.request
import websockets
import base64

async def test_login():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9666
    user_data = os.path.join(os.environ.get("TEMP", "."), "chrome_cdp_profile3")
    
    cmd = [
        chrome_exe,
        "--headless=new",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data}",
        "--disable-gpu",
        "about:blank"
    ]
    
    proc = subprocess.Popen(cmd)
    try:
        for _ in range(20):
            time.sleep(0.5)
            try:
                urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1)
                break
            except Exception:
                pass

        resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json", timeout=1)
        targets = json.loads(resp.read().decode())
        page_target = [t for t in targets if t.get("type") == "page"][0]
        ws_url = page_target["webSocketDebuggerUrl"]


        async with websockets.connect(ws_url) as ws:
            msg_id = 1
            async def send(method, params=None):
                nonlocal msg_id
                mid = msg_id
                msg_id += 1
                payload = {"id": mid, "method": method}
                if params:
                    payload["params"] = params
                await ws.send(json.dumps(payload))
                return mid

            await send("Console.enable")
            await send("Runtime.enable")
            await send("Page.enable")

            print("Navigating to http://127.0.0.1:5055/login ...")
            await send("Page.navigate", {"url": "http://127.0.0.1:5055/login"})

            time.sleep(5)

            shot_id = await send("Page.captureScreenshot", {"format": "png"})
            while True:
                msg_text = await asyncio.wait_for(ws.recv(), timeout=5.0)
                msg = json.loads(msg_text)
                if msg.get("id") == shot_id:
                    data = msg.get("result", {}).get("data", "")
                    shot_bytes = base64.b64decode(data)
                    shot_path = os.path.join(os.path.dirname(__file__), "login_screen_shot.png")
                    with open(shot_path, "wb") as f:
                        f.write(shot_bytes)
                    print(f"Captured login screenshot: {shot_path} ({len(shot_bytes)} bytes)")
                    break

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    asyncio.run(test_login())
