"""Build the .15.1 hosted changes against the verified .08.9 files."""
import hashlib
import subprocess
import sys
import tempfile
from pathlib import Path

from patch_quote_floor import BASE_SHA256, patch_quote_floor

HERE = Path(__file__).resolve().parent
BACKEND = ("backend/web_pricing.py", "backend/app/schemas/quote.py")

def hashes(path):
    return {file: digest for digest, file in (line.split("  ", 1) for line in path.read_text().splitlines() if line)}

def digest(data):
    return hashlib.sha256(data).hexdigest()

def build(base, output):
    original_api = hashes(HERE / "baseline-api.sha256")
    raw_web = (base / "web/main.dart.js").read_bytes()
    if digest(raw_web) != BASE_SHA256 or set(original_api) != set(BACKEND):
        raise ValueError("Unexpected Teklif Pro baseline")
    with tempfile.TemporaryDirectory() as scratch:
        root = Path(scratch)
        for file in BACKEND:
            data = (base / "api" / file).read_bytes()
            if digest(data) != original_api[file]:
                raise ValueError("Baseline checksum mismatch for " + file)
            target = root / file
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        subprocess.run(["git", "-c", "core.autocrlf=false", "apply", "--binary",
                        "--whitespace=nowarn", str(HERE / "backend.patch")], cwd=root, check=True)
        files = {"api/" + file: (root / file).read_bytes() for file in BACKEND}
    files["web/main.dart.js"] = patch_quote_floor(raw_web.decode("utf-8")).encode("utf-8")
    actual = {file: digest(data) for file, data in files.items()}
    if actual != hashes(HERE / "candidate.sha256"):
        raise ValueError("Candidate checksums mismatch")
    for file, data in files.items():
        path = output / file
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        print(actual[file], file)

if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python -B build_release.py BASE_WITH_api_AND_web OUTPUT")
    build(Path(sys.argv[1]), Path(sys.argv[2]))
