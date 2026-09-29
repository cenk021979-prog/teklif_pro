"""TP-019K: yerel yedek aracı — oluşturma, saklama politikası, güvenli budama, geri yükleme."""
import contextlib
import datetime as dt
import gzip
import json
import sqlite3

import pytest

from tools import backup


def make_db(path, customers=("A",)):
    with contextlib.closing(sqlite3.connect(path)) as db, db:
        db.execute("CREATE TABLE customers(id INTEGER PRIMARY KEY, company_name TEXT)")
        db.execute("CREATE TABLE alembic_version(version_num TEXT)")
        db.execute("INSERT INTO alembic_version VALUES ('0014_service_final_total')")
        db.executemany("INSERT INTO customers(company_name) VALUES (?)", [(c,) for c in customers])
    return path


def names(folder):
    return sorted(p.name for p in folder.iterdir())


def test_run_creates_verified_daily_weekly_monthly_once_per_day(tmp_path):
    db = make_db(tmp_path / "live.db")
    root = tmp_path / "auto"
    first = backup.run(root, db, today=dt.date(2026, 9, 30))
    assert first["created"] == [
        "daily/teklif_pro_2026-09-30.db.gz",
        "weekly/teklif_pro_2026-W40.db.gz",
        "monthly/teklif_pro_2026-09.db.gz",
    ]
    # Aynı gün ikinci çalıştırma kopya çoğaltmaz.
    assert backup.run(root, db, today=dt.date(2026, 9, 30))["created"] == []
    info = backup.verify_backup(root / "daily" / "teklif_pro_2026-09-30.db.gz")
    assert info["integrity"] == "ok"
    assert info["counts"] == {"customers": 1}
    assert info["alembic"] == "0014_service_final_total"
    log = [json.loads(line) for line in (root / backup.LOG_NAME).read_text(encoding="utf-8").splitlines()]
    assert log[0]["action"] == "snapshot" and len(log[0]["sha256"]) == 64


def test_retention_keeps_7_daily_5_weekly_12_monthly_and_ignores_foreign_files(tmp_path):
    db = make_db(tmp_path / "live.db")
    root = backup.ensure_root(tmp_path / "auto")
    foreign = [root / "daily" / "notlarim.txt", root / "daily" / "teklif_pro_2020-01-01.db",
               root / "weekly" / "elle_kopya.db.gz"]
    for f in foreign:
        f.write_text("kullanıcı dosyası", encoding="utf-8")
    start = dt.date(2025, 9, 1)
    for i in range(400):
        backup.run(root, db, today=start + dt.timedelta(days=i))
    daily = [n for n in names(root / "daily") if backup.NAME_RE["daily"].match(n)]
    weekly = [n for n in names(root / "weekly") if backup.NAME_RE["weekly"].match(n)]
    monthly = [n for n in names(root / "monthly") if backup.NAME_RE["monthly"].match(n)]
    assert len(daily) == 7 and daily[-1] == "teklif_pro_2026-10-05.db.gz"
    assert len(weekly) == 5
    assert len(monthly) == 12 and monthly[-1] == "teklif_pro_2026-10.db.gz"
    for f in foreign:  # aracın ad desenine uymayan hiçbir şey silinmez
        assert f.exists()


def test_prune_refuses_folder_without_marker(tmp_path):
    (tmp_path / "daily").mkdir()
    (tmp_path / "daily" / "teklif_pro_2026-01-01.db.gz").write_bytes(b"x")
    with pytest.raises(RuntimeError):
        backup.prune(tmp_path, "daily", 0)
    assert (tmp_path / "daily" / "teklif_pro_2026-01-01.db.gz").exists()


def test_restore_round_trip_keeps_safety_copy(tmp_path):
    db = make_db(tmp_path / "live.db", customers=("A", "B"))
    root = tmp_path / "auto"
    backup.run(root, db, today=dt.date(2026, 9, 30))
    snap = root / "daily" / "teklif_pro_2026-09-30.db.gz"
    with contextlib.closing(sqlite3.connect(db)) as conn, conn:
        conn.execute("DELETE FROM customers")
    result = backup.restore(root, snap, db, check_running=False)
    assert result["integrity"] == "ok"
    with contextlib.closing(sqlite3.connect(db)) as conn, conn:
        assert [r[0] for r in conn.execute("SELECT company_name FROM customers ORDER BY id")] == ["A", "B"]
    safety = list((root / "pre_restore").glob("pre_restore_*.db.gz"))
    assert len(safety) == 1
    assert backup.verify_backup(safety[0])["counts"] == {"customers": 0}


def test_restore_rejects_corrupt_backup(tmp_path):
    db = make_db(tmp_path / "live.db")
    bad = tmp_path / "bad.db.gz"
    with gzip.open(bad, "wb") as fh:
        fh.write(b"SQLite format 3\x00" + b"\x00" * 200)
    with pytest.raises((SystemExit, sqlite3.DatabaseError)):
        backup.restore(tmp_path / "auto", bad, db, check_running=False)
    assert backup.inspect_db(db)["counts"] == {"customers": 1}


def test_photo_mirror_copies_only_new_files_and_never_deletes(tmp_path):
    db = make_db(tmp_path / "live.db")
    photos = tmp_path / "Servis_Fotograflari" / "2026-09"
    photos.mkdir(parents=True)
    (photos / "SRV260930-000005_01.jpg").write_bytes(b"jpg1")
    root = tmp_path / "auto"
    first = backup.run(root, db, today=dt.date(2026, 9, 30), photos=photos.parent)
    assert first["photos"] == {"copied": 1}
    again = backup.mirror_photos(root, photos.parent)
    assert again == {"copied": 0}
    (photos / "SRV260930-000005_01.jpg").unlink()
    backup.mirror_photos(root, photos.parent)
    assert (root / "photos" / "2026-09" / "SRV260930-000005_01.jpg").exists()
