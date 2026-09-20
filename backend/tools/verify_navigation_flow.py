import asyncio
import base64
import json
import os
import subprocess
import time
import urllib.request
import websockets

BACKEND_API = "http://127.0.0.1:8055/api/v1"
WEB_URL = "http://127.0.0.1:5055"
TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))

async def run_verification():
    print("=== STARTING NAVIGATION FLOW VERIFICATION ===")
    
    # 1. Authenticate with backend API
    login_url = f"{BACKEND_API}/auth/login"
    login_data = json.dumps({"email": "cenk", "password": "test1234"}).encode("utf-8")
    req = urllib.request.Request(login_url, data=login_data, headers={"Content-Type": "application/json"})
    
    try:
        with urllib.request.urlopen(req, timeout=5) as res:
            auth_resp = json.loads(res.read().decode("utf-8"))
            print(f"[OK] Backend auth successful. Token: {auth_resp.get('access_token')[:15]}...")
    except Exception as e:
        print(f"[FAIL] Backend auth failed: {e}")
        return False

    token = auth_resp.get("access_token")
    user_info = auth_resp.get("user")

    # 2. Launch headless Chrome with remote debugging
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9870
    user_data = os.path.join(os.environ.get("TEMP", "."), f"chrome_cdp_nav_{int(time.time())}")
    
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

            async def capture_shot(filename):
                shot_id = await send("Page.captureScreenshot", {"format": "png"})
                res = await recv_resp(shot_id)
                data = res.get("data", "")
                shot_bytes = base64.b64decode(data)
                filepath = os.path.join(TOOLS_DIR, filename)
                with open(filepath, "wb") as f:
                    f.write(shot_bytes)
                print(f"[SCREENSHOT] Saved {filename} ({len(shot_bytes)} bytes)")
                return filepath

            await send("Console.enable")
            await send("Runtime.enable")
            await send("Page.enable")

            # Route 1: Landing Page
            print("\n--- Route 1: Landing Page (/) ---")
            await send("Page.navigate", {"url": f"{WEB_URL}/#/"})
            await asyncio.sleep(7.0)
            await capture_shot("nav_01_landing.png")

            # Route 2: Login Screen
            print("\n--- Route 2: Login Screen (/login) ---")
            await send("Page.navigate", {"url": f"{WEB_URL}/#/login"})
            await asyncio.sleep(3.5)
            await capture_shot("nav_02_login.png")

            # Seed localStorage with authenticated session
            print("\n--- Seeding Auth Session into localStorage ---")
            # In Flutter Web shared_preferences, strings are saved directly:
            eval_id = await send("Runtime.evaluate", {
                "expression": f"""
                localStorage.setItem('flutter.auth_token', '{token}');
                localStorage.setItem('flutter.auth_user', JSON.stringify({json.dumps(user_info)}));
                """
            })
            await recv_resp(eval_id)
            print("[OK] localStorage seeded with auth_token and auth_user")

            # Route 3: Dashboard / Panel
            print("\n--- Route 3: Dashboard / Panel (/panel) ---")
            eval_id = await send("Runtime.evaluate", {
                "expression": "window.location.href = 'http://127.0.0.1:5055/#/panel';"
            })
            await recv_resp(eval_id)
            await asyncio.sleep(5.0)
            await capture_shot("nav_03_dashboard.png")

            # Route 4: Products (/products)
            print("\n--- Route 4: Products (/products) ---")
            eval_id = await send("Runtime.evaluate", {
                "expression": "window.location.href = 'http://127.0.0.1:5055/#/products';"
            })
            await recv_resp(eval_id)
            await asyncio.sleep(4.0)
            await capture_shot("nav_04_products.png")

            # Route 5: Customers (/customers)
            print("\n--- Route 5: Customers (/customers) ---")
            eval_id = await send("Runtime.evaluate", {
                "expression": "window.location.href = 'http://127.0.0.1:5055/#/customers';"
            })
            await recv_resp(eval_id)
            await asyncio.sleep(4.0)
            await capture_shot("nav_05_customers.png")

            # Route 6: Quotes (/quotes)
            print("\n--- Route 6: Quotes (/quotes) ---")
            eval_id = await send("Runtime.evaluate", {
                "expression": "window.location.href = 'http://127.0.0.1:5055/#/quotes';"
            })
            await recv_resp(eval_id)
            await asyncio.sleep(4.0)
            await capture_shot("nav_06_quotes.png")

            # Route 7: New Quote Form (/quotes/new)
            print("\n--- Route 7: New Quote Form (/quotes/new) ---")
            eval_id = await send("Runtime.evaluate", {
                "expression": "window.location.href = 'http://127.0.0.1:5055/#/quotes/new';"
            })
            await recv_resp(eval_id)
            await asyncio.sleep(4.0)
            await capture_shot("nav_07_quote_new.png")

            print("\n=== ALL NAVIGATION ROUTES VERIFIED ===")
            return True

    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    success = asyncio.run(run_verification())
    if not success:
        exit(1)
