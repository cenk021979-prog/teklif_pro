"""Produce a tested delta on the immutable v10 hosted web release."""
import hashlib
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
base, out = map(Path, sys.argv[1:])
previous = here.parent / "quote-intro-2026.12.16.1"
for line in (previous / "candidate.sha256").read_text().splitlines():
    digest, name = line.split()
    if hashlib.sha256((base / Path(name).name).read_bytes()).hexdigest() != digest:
        raise ValueError(f"Unexpected v10 input: {name}")


def once(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Missing or ambiguous anchor: {old}")
    return text.replace(old, new)


# Keep every catalogue photo available in the picker, exactly like Flutter.
# The initial selection comes from the quote. Only a deliberate selection
# during this preview may override it. Do not key by product code.
main = (base / "main.dart.js").read_text(encoding="utf8")
main = once(main, "screen.productSelection=new Set(rows)",
            "screen.productSelection=new Set(rows.filter(i=>data.quote.items[i]?.show_image!==false))")
from form import bind
main = bind(main, once)
script = (base / "quote-print-data-v10.js").read_text(encoding="utf8")
# Embedded-only cover images have no price-page picker. A saved 'hidden'
# setting must beat the built-in image and any local editor preference.
script = once(script, "preview=data.productImages?.[row.i]||pictures[row.asset];",
              "preview=(data.productImages?.[row.i] ? allowed?.has(String(row.i)) : "
              "data.quote.items[row.i]?.show_image!==false) ? (data.productImages?.[row.i]||pictures[row.asset]) : null;")
script = once(script, "const hide=data.productImages?.[r.i]&&!images[r.i];",
              "const hide=data.productImages?.[r.i] ? !images[r.i] : data.quote.items[r.i]?.show_image===false;")
index = once((base / "index.html").read_text(encoding="utf8"),
             "quote-print-data-v10.js", "quote-print-data-v11.js")
out.mkdir(exist_ok=True, parents=True)
for name, content in (("index.html", index), ("main.dart.js", main),
                      ("quote-print-data-v11.js", script)):
    data = content.encode()
    (out / name).write_bytes(data)
    print(hashlib.sha256(data).hexdigest(), " web/" + name)
