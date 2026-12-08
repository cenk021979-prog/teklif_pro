import importlib.util
import sys
from hashlib import sha256
from pathlib import Path

RELEASE = Path(__file__).resolve().parent
BASE_MAIN = '248262ebe5d9d76da45392bb102b368e39de5f2a45730bbacda0471d823ad327'
EXPENSES = {
    'api/backend/expense_ledger.py':'expense_ledger.py',
    'api/backend/expense_routes.py':'expense_routes.py',
    'api/backend/quote_print_author.py':'quote_print_author.py',
    'web/giderler.html':'giderler.html',
    'web/giderler.css':'giderler.css',
    'web/giderler.js':'giderler.js',
}


def load_step(folder, name):
    spec = importlib.util.spec_from_file_location(name, RELEASE / folder / (name + '.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return getattr(module, name)


def build(main_path, output):
    raw = main_path.read_bytes()
    if sha256(raw).hexdigest() != BASE_MAIN:
        raise ValueError('Expected Teklif Pro 2026.12.08.8 web bundle')
    source = raw.decode('utf-8')
    normalized = source.replace('\r\n', '\n')
    catalog = load_step('catalog','patch_catalog')
    quote = load_step('quote','patch_quote')
    result = quote(catalog(normalized))
    if result != catalog(quote(normalized)):
        raise ValueError('The catalog and quote overlays affect the same input')
    files = {rel:(RELEASE/'expenses'/name).read_bytes() for rel,name in EXPENSES.items()}
    files['web/main.dart.js'] = result.encode('utf-8')
    manifest_file = RELEASE / 'candidate.sha256'
    if manifest_file.is_file():
        expected = dict((line.split('  ',1)[1],line.split('  ',1)[0]) for line in manifest_file.read_text().splitlines())
        actual = {rel:sha256(data).hexdigest() for rel,data in files.items()}
        if actual != expected:
            raise ValueError('Built files do not match the release manifest')
    for rel,data in files.items():
        target = output / rel
        target.parent.mkdir(exist_ok=True,parents=True)
        target.write_bytes(data)
        print(sha256(data).hexdigest()+'  '+rel)


if __name__ == '__main__':
    if len(sys.argv)!=3:
        raise SystemExit('Usage: python -B build_release.py /path/to/v8/main.dart.js /new/output')
    build(Path(sys.argv[1]), Path(sys.argv[2]))
