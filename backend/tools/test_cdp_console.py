import subprocess
import json
import time
import urllib.request
import os

def test():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    port = 9333
    user_data = os.path.join(os.environ.get("TEMP", "."), "chrome_test_profile")
    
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
        # Wait for debugging port
        for _ in range(20):
            time.sleep(0.5)
            try:
                resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json/version", timeout=1)
                data = json.loads(resp.read().decode())
                print("CDP ready:", data.get("Browser"))
                break
            except Exception:
                pass
        else:
            print("Failed to connect to Chrome CDP")
            return

        # Get list of targets
        resp = urllib.request.urlopen(f"http://127.0.0.1:{port}/json", timeout=1)
        targets = json.loads(resp.read().decode())
        print("Found targets:", len(targets))
        ws_url = targets[0]["webSocketDebuggerUrl"]
        print("WS URL:", ws_url)
        
    finally:
        proc.terminate()
        proc.wait(timeout=5)

if __name__ == "__main__":
    test()
