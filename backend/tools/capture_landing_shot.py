import asyncio
import base64
import hashlib
import json
import os
import subprocess
import time
import urllib.request
import websockets

PROJECT_ROOT = r"G:\Drive'ım\antigv\teklif pro\TeklifPro_Flutter_Kaynak_2026-09-17"
SCREENSHOT_PATH = os.path.join(PROJECT_ROOT, "fresh_landing.png")
WEB_URL = "http://127.0.0.1:5055/#/"

def check_hashes():
    disk_path = os.path.join(PROJECT_ROOT, "build", "web", "main.dart.js")
    with open(disk_path, "rb") as f:
        disk_bytes = f.read()
    disk_hash = hashlib.sha256(disk_bytes).hexdigest()
    try:
        url = "http://127.0.0.1:5055/main.dart.js"
        req = urllib.request.urlopen(url, timeout=3)
        served_bytes = req.read()
        served_hash = hashlib.sha256(served_bytes).hexdigest()
        print(f"Disk size:   {len(disk_bytes)} bytes | Hash: {disk_hash}")
        print(f"Served size: {len(served_bytes)} bytes | Hash: {served_hash}")
        print(f"Hashes match: {disk_hash == served_hash}")
    except Exception as e:
        print(f"Failed to fetch served main.dart.js: {e}")

async def capture():
    print("=== CAPTURING FRESH LANDING SCREENSHOT VIA CHROME CDP ===")
    check_hashes()
    
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9872
    user_data = os.path.join(os.environ.get("TEMP", "."), f"chrome_cdp_fresh_{int(time.time())}")
    
    cmd = [
        chrome_exe,
        "--headless=new",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data}",
        "--window-size=1366,768",
        "--disable-gpu",
        "--disable-cache",
        "about:blank"
    ]
    
    proc = subprocess.Popen(cmd)
    try:
        for _ in range(25):
            time.sleep(0.4)
            try:
                urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1)
                break
            except Exception:
                pass
        else:
            print("[FAIL] CDP failed to start")
            return False

        resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json", timeout=1)
        targets = json.loads(resp.read().decode())
        page_target = [t for t in targets if t.get("type") == "page"][0]
        ws_url = page_target["webSocketDebuggerUrl"]

        async with websockets.connect(ws_url, max_size=50_000_000) as ws:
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

            async def recv_resp(target_id):
                while True:
                    msg = json.loads(await ws.recv())
                    if msg.get("id") == target_id:
                        return msg.get("result", {})

            await send("Page.enable")
            await send("Page.navigate", {"url": WEB_URL})
            print(f"Navigating to {WEB_URL}...")
            await asyncio.sleep(6.0)

            shot_id = await send("Page.captureScreenshot", {"format": "png"})
            res = await recv_resp(shot_id)
            data = res.get("data", "")
            shot_bytes = base64.b64decode(data)
            with open(SCREENSHOT_PATH, "wb") as f:
                f.write(shot_bytes)
            print(f"[SCREENSHOT] Saved {SCREENSHOT_PATH} ({len(shot_bytes)} bytes)")
            return True
    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    success = asyncio.run(capture())
    if not success:
        exit(1)
