import sqlite3
import os

def inspect():
    db_path = os.path.abspath("backend/dev_teklif_pro.db")
    print(f"Inspecting DB: {db_path}")
    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    cur = conn.cursor()
    cur.execute("SELECT name FROM sqlite_master WHERE type='table'")
    tables = cur.fetchall()
    print("Tables in DB:")
    for t in tables:
        print(f"  - {t[0]}")
        cur.execute(f"PRAGMA table_info({t[0]})")
        cols = cur.fetchall()
        for col in cols:
            print(f"      {col[1]} ({col[2]})")
    conn.close()

if __name__ == "__main__":
    inspect()
