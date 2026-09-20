import os, shutil

paths_to_remove = [
    ".dart_tool/flutter_build",
    "build/web/main.dart.js",
    "build/web/main.dart.js.deps",
]

for p in paths_to_remove:
    if os.path.isdir(p):
        shutil.rmtree(p)
        print(f"Removed dir: {p}")
    elif os.path.isfile(p):
        os.remove(p)
        print(f"Removed file: {p}")
    else:
        print(f"Not found: {p}")
print("Cache clean completed successfully.")
