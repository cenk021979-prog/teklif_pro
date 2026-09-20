with open("build/web/main.dart.js", "r", encoding="utf-8", errors="ignore") as f:
    text = f.read()

idx = text.find("eP(a,b,c,d")
if idx == -1:
    idx = text.find("eP(")
print("Snippet for eP:")
print(text[idx : idx + 400])
