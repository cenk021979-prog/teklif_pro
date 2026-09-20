import urllib.request

def inspect():
    url = "http://127.0.0.1:5055/flutter_bootstrap.js"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=5) as response:
            print("Status code:", response.status)
            body = response.read().decode('utf-8', errors='replace')
            print(f"Body length: {len(body)}")
            print("=== First 1000 chars ===")
            print(body[:1000])
            print("=== Last 500 chars ===")
            print(body[-500:])
    except Exception as e:
        print("Error fetching:", e)

if __name__ == "__main__":
    inspect()
