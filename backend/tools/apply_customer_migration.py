import os
import subprocess
import sys

def apply_migration():
    backend_dir = os.path.abspath("backend")
    alembic_ini = os.path.join(backend_dir, "alembic.ini")
    python_exe = sys.executable

    env = os.environ.copy()
    env["DATABASE_URL"] = "sqlite+aiosqlite:///dev_teklif_pro.db"

    cmd = [python_exe, "-m", "alembic", "-c", alembic_ini, "upgrade", "head"]
    print("Running alembic migration with DATABASE_URL:", " ".join(cmd))
    res = subprocess.run(cmd, cwd=backend_dir, env=env, capture_output=True, text=True)
    print("Return code:", res.returncode)
    print("STDOUT:", res.stdout)
    if res.stderr:
        print("STDERR:", res.stderr)
    if res.returncode == 0:
        print("Alembic upgrade head successfully applied.")
    else:
        sys.exit(1)

if __name__ == "__main__":
    apply_migration()
