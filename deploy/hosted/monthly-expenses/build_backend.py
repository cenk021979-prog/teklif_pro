"""Recreate the production app entrypoint without changing its original line endings."""
from pathlib import Path
import sys


def mount(source):
    lf = b"\r\n" if b"\r\n" in source else b"\n"
    anchor = b"    app = create_app()" + lf
    if source.count(anchor) != 1 or b"from expense_routes import attach_routes" in source:
        raise ValueError("Expected one original production app creation")
    return source.replace(anchor, anchor + lf.join([
        b"    from expense_routes import attach_routes as expense_routes",
        b"    expense_routes(app, ROOT)", b""
    ]))


if __name__ == "__main__":
    original, output = map(Path, sys.argv[1:])
    data = mount(original.read_bytes())
    with output.open("xb") as target:
        target.write(data)
