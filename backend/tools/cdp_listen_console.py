import asyncio, json, os, subprocess, time, urllib.request, websockets

async def listen():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9875
    user_data = os.path.join(os.environ.get("TEMP", "."), f"chrome_cdp_console_{int(time.time())}")
    cmd = [
        chrome_exe,
        "--headless=new",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data}",
        "--window-size=1440,900",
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
            except: pass
        else:
            print("CDP failed")
            return

        resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json", timeout=1)
        targets = json.loads(resp.read().decode())
        ws_url = targets[0]["webSocketDebuggerUrl"]

        async with websockets.connect(ws_url) as ws:
            mid = 1
            async def send(method, params=None):
                nonlocal mid
                m = {"id": mid, "method": method}
                if params: m["params"] = params
                mid += 1
                await ws.send(json.dumps(m))

            await send("Console.enable")
            await send("Runtime.enable")
            await send("Page.enable")
            await send("Page.navigate", {"url": "http://127.0.0.1:5055/#/"})

            logs = []
            start = time.time()
            while time.time() - start < 8.0:
                try:
                    raw = await asyncio.wait_for(ws.recv(), timeout=1.0)
                    msg = json.loads(raw)
                    method = msg.get("method", "")
                    if method in ["Console.messageAdded", "Runtime.consoleAPICalled", "Runtime.exceptionThrown"]:
                        logs.append(msg)
                except asyncio.TimeoutError:
                    pass

            print(f"Captured {len(logs)} log events:")
            for l in logs:
                print("EVENT:", json.dumps(l, indent=2))

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    asyncio.run(listen())
