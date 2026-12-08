"""Create the verified v7 payload from an unchanged mounted v6 tree."""
from pathlib import Path
import hashlib, shutil, subprocess, sys

here = Path(__file__).resolve().parent
base, output = map(Path, sys.argv[1:3])
checks = {
    'api/backend/production_app.py': '476c66a5d2907d2081708a772e61ba604febfde01c9c13d91b44703cfff1d6c3',
    'api/backend/app/services/quote_service.py': '335252b2ce18786fff1e95ea36207cb797c6627b90bab9e4fb66b184c49408fa',
    'web/index.html': 'c15d97cb0ff1a8725cd9c89e9f5c6e22ad1523f08d054bb3799af0594c2f4e14',
    'web/main.dart.js': 'f17769dd25782253d8109f794d70dbbcbeb2c649defdfb97a95f8e50428615ca',
}
def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()
for name, value in checks.items():
    if digest(base / name) != value:
        raise SystemExit(f'Unexpected v6 input: {name}')
if output.exists(): raise SystemExit('Output must not exist')
shutil.copytree(here / 'payload', output)
subprocess.run([sys.executable, str(here / 'apply_quote_viewer.py'), str(base / 'web/main.dart.js'), str(output / 'web/main.dart.js')], check=True)
dart = sys.argv[3] if len(sys.argv) > 3 else (shutil.which('dart.exe') or shutil.which('dart'))
if not dart: raise SystemExit('Provide the Dart SDK executable as the third argument')
subprocess.run([dart, 'compile', 'js', '-O2', '--no-source-maps', '-o', str((output / 'web/quote-print-render-v7.js').resolve()), 'render.dart'], cwd=here / 'renderer', check=True)
expected = {
    'web/main.dart.js': '248262ebe5d9d76da45392bb102b368e39de5f2a45730bbacda0471d823ad327',
    'web/quote-print-render-v7.js': 'bb966355696fc355477e7976a5e09e3fa4f887da2a42dcB86e81a20b6a3df9fb'.lower(),
}
for name, value in expected.items():
    if digest(output / name) != value: raise SystemExit(f'Unexpected output: {name}')
print('Payload verified:', output)
