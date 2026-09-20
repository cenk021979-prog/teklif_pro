import subprocess
import os

def filter_logs():
    chrome_exe = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
    target_url = "http://127.0.0.1:5055/"

    cmd = [
        chrome_exe,
        "--headless=new",
        "--disable-gpu",
        "--enable-logging=stderr",
        "--v=1",
        "--virtual-time-budget=10000",
        target_url,
    ]

    res = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
    keywords = ["CONSOLE", "ERROR", "error", "Failed", "failed", "ddc", "flutter", "dart", "Exception", "404", "500", "GET"]
    for line in res.stderr.splitlines():
        if any(k in line for k in keywords):
            print(line)

if __name__ == "__main__":
    filter_logs()
