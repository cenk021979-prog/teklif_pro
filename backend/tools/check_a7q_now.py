with open("build/web/main.dart.js", "r", encoding="utf-8", errors="ignore") as f:
    text = f.read()

idx = text.find("a7Q.prototype")
print("Snippet for a7Q.prototype (1000 chars):")
print(text[idx : idx + 1000])
