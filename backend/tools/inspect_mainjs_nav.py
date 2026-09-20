with open("build/web/main.dart.js", "r", encoding="utf-8", errors="ignore") as f:
    text = f.read()

idx = text.find("a7Q.prototype")
if idx != -1:
    print("=== a7Q.prototype ===")
    print(text[idx : idx + 2000])
else:
    print("a7Q.prototype not found, searching a7Q:")
    idx = 0
    for _ in range(5):
        idx = text.find("a7Q", idx)
        if idx == -1: break
        print("At", idx, ":", text[idx-50:idx+150])
        idx += 3
