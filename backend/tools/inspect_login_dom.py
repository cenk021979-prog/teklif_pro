import asyncio
import json
import os
import subprocess
import time
import urllib.request
import websockets

async def inspect_dom():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9899
    user_data = os.path.join(os.environ.get("TEMP", "."), "chrome_cdp_profile_dom")
    cmd = [
        chrome_exe,
        "--headless=new",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data}",
        "--window-size=1280,800",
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

            async def recv_resp(target_id):
                while True:
                    msg = json.loads(await ws.recv())
                    if msg.get("id") == target_id:
                        return msg.get("result", {})

            await send("Runtime.enable")
            await send("Page.enable")
            await send("Page.navigate", {"url": "http://127.0.0.1:5055/#/login"})

            time.sleep(3)

            eval_id = await send("Runtime.evaluate", {
                "expression": """
                (function() {
                    const fv = document.querySelector('flutter-view');
                    const root = fv ? fv.shadowRoot || fv : document;
                    const allElements = Array.from(root.querySelectorAll('*')).map(el => ({
                        tagName: el.tagName,
                        className: el.className,
                        id: el.id,
                        role: el.getAttribute('role'),
                        ariaLabel: el.getAttribute('aria-label'),
                        rect: el.getBoundingClientRect()
                    }));
                    return {
                        hasFlutterView: !!fv,
                        elementCount: allElements.length,
                        sampleElements: allElements.slice(0, 20)
                    };
                })()
                """,
                "returnByValue": True
            })


            result = await recv_resp(eval_id)
            print("DOM Inspection Result:")
            print(json.dumps(result.get("result", {}).get("value", {}), indent=2))

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    asyncio.run(inspect_dom())
