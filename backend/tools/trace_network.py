import asyncio, json, os, subprocess, time, urllib.request, websockets

async def trace():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9877
    user_data = os.path.join(os.environ.get("TEMP", "."), f"chrome_trace_{int(time.time())}")
    cmd = [
        chrome_exe,
        "--headless=new",
        f"--remote-debugging-port={port}",
        f"--user-data-dir={user_data}",
        "--window-size=1366,768",
        "--disable-gpu",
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

            await send("Network.enable")
            await send("Network.setCacheDisabled", {"cacheDisabled": True})
            await send("Page.enable")
            await send("Page.navigate", {"url": "http://127.0.0.1:5055/#/"})

            requests = []
            responses = []
            start = time.time()
            while time.time() - start < 8.0:
                try:
                    raw = await asyncio.wait_for(ws.recv(), timeout=1.0)
                    msg = json.loads(raw)
                    method = msg.get("method", "")
                    if method == "Network.requestWillBeSent":
                        requests.append(msg["params"]["request"]["url"])
                    elif method == "Network.responseReceived":
                        r = msg["params"]["response"]
                        responses.append((r["url"], r["status"], r.get("fromDiskCache", False), r.get("fromServiceWorker", False)))
                except asyncio.TimeoutError:
                    pass

            print(f"Total requests: {len(requests)}")
            for req in requests[:15]:
                print("REQ:", req)
            print(f"Total responses: {len(responses)}")
            for resp in responses[:15]:
                print("RESP:", resp)

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    asyncio.run(trace())
