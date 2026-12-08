"""Build a v8 web delta after verifying the v7 entry point and helper."""
from pathlib import Path
import hashlib, shutil, subprocess, sys
here = Path(__file__).resolve().parent
base, output = map(Path, sys.argv[1:3])
digest = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
for name, expected in {
    'web/index.html': 'ccc02e03eba44a6f5b0108ed5db98c717427a7d4ff684eb475d2805d3e824f85',
    'web/quote-print-data-v7.js': 'fe498b9ef5420a496cb8ecb800505d3da149dde0f950c90b4766eb5b6ae859c0',
}.items():
    if digest(base / name) != expected: raise SystemExit('Unexpected v7 input: ' + name)
if output.exists(): raise SystemExit('Output must not exist')
dart = sys.argv[3] if len(sys.argv) > 3 else (shutil.which('dart.exe') or shutil.which('dart'))
if not dart: raise SystemExit('Provide the Dart SDK executable as the third argument')
shutil.copytree(here / 'payload', output)
subprocess.run([dart, 'compile', 'js', '-O2', '--no-source-maps', '-o', str((output / 'web/quote-print-render-v8.js').resolve()), 'render.dart'], cwd=here / 'renderer', check=True)
for name, expected in {
    'web/index.html': 'a2411daf1e3874e4c8accaca4702c8f1fef958774261d5b335d23ce6e7e2e4bd',
    'web/quote-print-data-v8.js': '10b0f10d5f31401b73961ddfc4fdee0181ddd52659d34fbe7f6d110c236a933f',
    'web/quote-print-render-v8.js': '2e5878bf08a14463d4ff6593512b9be3c6b902b08bc6fb8e7805962c6289fe61',
}.items():
    if digest(output / name) != expected: raise SystemExit('Unexpected v8 output: ' + name)
print('v8 web delta verified:', output)
