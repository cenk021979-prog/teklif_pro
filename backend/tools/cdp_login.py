import asyncio
import json
import os
import subprocess
import time
import urllib.request
import websockets
import base64

async def diagnose():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9777
    user_data = os.path.join(os.environ.get("TEMP", "."), "chrome_cdp_profile_login")
    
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
        # Wait for CDP
        for _ in range(20):
            time.sleep(0.5)
            try:
                resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1)
                break
            except Exception:
                pass
        else:
            print("CDP failed to start")
            return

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

            start_time = time.time()
            console_logs = []
            exceptions = []

            while time.time() - start_time < 10:
                try:
                    msg_text = await asyncio.wait_for(ws.recv(), timeout=1.0)
                    msg = json.loads(msg_text)
                    method = msg.get("method", "")
                    params = msg.get("params", {})

                    if method == "Console.messageAdded":
                        console_logs.append(params.get("message", {}))
                        text = params.get("message", {}).get("text", "")
                        print(f"[CONSOLE {params.get('message', {}).get('level')}]: {text}")

                    elif method == "Runtime.exceptionThrown":
                        details = params.get("exceptionDetails", {})
                        exceptions.append(details)
                        text = details.get("text", "")
                        desc = details.get("exception", {}).get("description", "")
                        print(f"[EXCEPTION]: {text} - {desc}")

                except asyncio.TimeoutError:
                    pass

            shot_id = await send("Page.captureScreenshot", {"format": "png"})
            while True:
                msg_text = await asyncio.wait_for(ws.recv(), timeout=5.0)
                msg = json.loads(msg_text)
                if msg.get("id") == shot_id:
                    data = msg.get("result", {}).get("data", "")
                    shot_bytes = base64.b64decode(data)
                    shot_path = os.path.join(os.path.dirname(__file__), "cdp_shot_login.png")
                    with open(shot_path, "wb") as f:
                        f.write(shot_bytes)
                    print(f"Captured CDP login screenshot: {shot_path} ({len(shot_bytes)} bytes)")
                    break

            print("\n=== SUMMARY LOGIN ROUTE ===")
            print(f"Console messages: {len(console_logs)}")
            print(f"Exceptions: {len(exceptions)}")

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    asyncio.run(diagnose())
