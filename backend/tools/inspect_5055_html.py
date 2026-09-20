import urllib.request

def inspect():
    url = "http://127.0.0.1:5055/"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=5) as response:
            print("Status code:", response.status)
            print("Headers:")
            for k, v in response.headers.items():
                print(f"  {k}: {v}")
            body = response.read().decode('utf-8', errors='replace')
            print(f"Body length: {len(body)}")
            print("=== Body Content ===")
            print(body)
    except Exception as e:
        print("Error fetching:", e)

if __name__ == "__main__":
    inspect()
