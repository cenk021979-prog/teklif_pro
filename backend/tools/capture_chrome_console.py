import subprocess
import os
import time

def capture():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    target_url = "http://127.0.0.1:5055/"
    screenshot_path = os.path.join(os.path.dirname(__file__), "debug_5055.png")

    cmd = [
        chrome_exe,
        "--headless=new",
        "--disable-gpu",
        "--enable-logging=stderr",
        "--v=1",
        "--virtual-time-budget=10000",
        f"--screenshot={screenshot_path}",
        "--window-size=1440,900",
        target_url,
    ]

    print(f"Running Chrome against {target_url}...")
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
    print("Return code:", res.returncode)
    with open(os.path.join(os.path.dirname(__file__), "chrome_stderr.txt"), "w", encoding="utf-8") as f:
        f.write(res.stderr)
    print("=== Filtered CONSOLE / Exception logs ===")
    for line in res.stderr.splitlines():
        if "CONSOLE" in line or "Exception" in line or "Uncaught" in line or "Error" in line:
            print(line)
    if os.path.isfile(screenshot_path):
        print("Screenshot size:", os.path.getsize(screenshot_path))
    else:
        print("No screenshot generated.")

if __name__ == "__main__":
    capture()

