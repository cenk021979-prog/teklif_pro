with open("build/web/main.dart.js", "r", encoding="utf-8", errors="ignore") as f:
    text = f.read()

idx = text.find("b4(a,b,c,d,e,f)")
if idx == -1: idx = text.find("b4(")
print("Snippet for b4:")
print(text[idx : idx + 300])
