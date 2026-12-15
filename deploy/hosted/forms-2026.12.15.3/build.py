"""Build reproducible hosted overlays without replacing other server features."""
import hashlib
from pathlib import Path
import sys

from patch_activity import patch_activity
from patch_copy import patch_copy
from patch_photos import patch_photos
from patch_products import patch_products

here = Path(__file__).resolve().parent
base, renderer, out = map(Path, sys.argv[1:])
hashes = []


def read(name, pin):
    raw = (base / name).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == pin, name
    return raw.decode("utf-8")


def emit(filename, value):
    dest = out / filename
    dest.parent.mkdir(parents=True, exist_ok=True)
    data = value.encode("utf-8")
    dest.write_bytes(data)
    hashes.append(f"{hashlib.sha256(data).hexdigest()}  {filename}")


source = read("main.dart.js", "61ac18374553c2f0683d961c96eff08fea78849b172ac92e06f909b6e553f074")
for transform in (patch_activity, patch_copy, patch_photos, patch_products):
    source = transform(source)
emit("web/main.dart.js", source)
index = read("index.html", "a2411daf1e3874e4c8accaca4702c8f1fef958774261d5b335d23ce6e7e2e4bd")
assert index.count("quote-print-data-v8.js") == 1
emit("web/index.html", index.replace("quote-print-data-v8.js", "quote-print-data-v9.js"))
emit("web/quote-print-data-v9.js", (here / "quote-print-data-v9.js").read_text("utf-8"))
emit("web/quote-print-render-v9.js", renderer.read_text("utf-8"))
entry = read("production_app.py", "42557e3687fe587251d2e0987d093521125e2d6f8e74c45d55e6495ffb29deac")
marker = "    print_author_routes(app)"
assert entry.count(marker) == 1
emit("api/backend/production_app.py", entry.replace(marker, marker + """
    from app.routers.form_activity import router as form_activity
    app.include_router(form_activity, prefix=settings.api_prefix)"""))
for name in ("routers", "services"):
    path = f"backend/app/{name}/form_activity.py"
    emit("api/" + path, (here.parents[2] / path).read_text("utf-8"))
print("\n".join(hashes))
