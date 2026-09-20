import hashlib
import json
import os
import urllib.request


def verify() -> None:
    # 1. Backend health
    health_url = "http://127.0.0.1:8055/api/v1/health"
    try:
        req = urllib.request.Request(health_url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=3) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            print(f"BACKEND_HEALTH_STATUS: {resp.status} | {data}")
    except Exception as exc:
        print(f"BACKEND_HEALTH_ERROR: {exc}")

    # 2. Served main.dart.js vs disk main.dart.js
    js_url = "http://127.0.0.1:5055/main.dart.js"
    disk_path = "build/web/main.dart.js"
    try:
        req = urllib.request.Request(js_url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=5) as resp:
            served_bytes = resp.read()
            served_sha = hashlib.sha256(served_bytes).hexdigest()
            print(f"SERVED_MAIN_JS_STATUS: {resp.status}")
            print(f"SERVED_MAIN_JS_SIZE: {len(served_bytes)}")
            print(f"SERVED_MAIN_JS_SHA256: {served_sha}")

        if os.path.exists(disk_path):
            with open(disk_path, "rb") as f:
                disk_bytes = f.read()
            disk_sha = hashlib.sha256(disk_bytes).hexdigest()
            print(f"DISK_MAIN_JS_SIZE: {len(disk_bytes)}")
            print(f"DISK_MAIN_JS_SHA256: {disk_sha}")
            print(f"SHA256_MATCH: {disk_sha == served_sha}")
        else:
            print(f"DISK_MAIN_JS_ERROR: {disk_path} not found")

    except Exception as exc:
        print(f"SERVED_MAIN_JS_ERROR: {exc}")


if __name__ == "__main__":
    verify()

