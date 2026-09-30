"""TP-020: isteğe bağlı harici yedek — manifest, doğrulama, kod yedeği, güvenli budama.

Tüm testler geçici klasörlerde ve geçici bir git deposunda çalışır; gerçek
yedek klasörüne ve canlı veritabanına dokunulmaz.
"""
import contextlib
import datetime as dt
import gzip
import json
import sqlite3
import subprocess

import pytest
from fastapi.testclient import TestClient

from app.main import create_app
from app.services import backup_service as svc

DAY = dt.date(2026, 9, 30)


def make_db(path, rows=("A", "B")):
    with contextlib.closing(sqlite3.connect(path)) as db, db:
        db.execute("CREATE TABLE customers(id INTEGER PRIMARY KEY, company_name TEXT)")
        db.execute("CREATE TABLE alembic_version(version_num TEXT)")
        db.execute("INSERT INTO alembic_version VALUES ('0014_service_final_total')")
        db.executemany("INSERT INTO customers(company_name) VALUES (?)", [(r,) for r in rows])
    return path


def git(repo, *args):
    subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True)


@pytest.fixture
def repo(tmp_path):
    """Kirli tracked değişiklik + küçük/ağır untracked dosyalar içeren depo."""
    r = tmp_path / "repo"
    r.mkdir()
    git(r, "init", "-q", "-b", "main")
    git(r, "config", "user.email", "t@example.com")
    git(r, "config", "user.name", "Test")
    (r / ".gitignore").write_text("build/\n", encoding="utf-8")
    (r / "app.py").write_text("print('v1')\n", encoding="utf-8")
    git(r, "add", ".")
    git(r, "commit", "-q", "-m", "ilk")
    (r / "app.py").write_text("print('v2')\n", encoding="utf-8")
    (r / "notes.md").write_text("küçük not\n", encoding="utf-8")
    (r / "build").mkdir()
    (r / "build" / "huge.bin").write_bytes(b"x" * 1024)
    return r


@pytest.fixture
def live(tmp_path):
    return make_db(tmp_path / "live.db")


def enable(target):
    assert svc.check_external_target(target)["ok"]
    svc.save_external_config(True, str(target))


# ------------------------------------------------------------ 1-3: kapalıyken
def test_disabled_by_default_local_backup_still_runs(tmp_path, live):
    assert svc.load_config()["external_backup"] == {"enabled": False, "path": None}
    result = svc.run(tmp_path / "local", live, today=DAY)
    assert result["created"][0] == "daily/teklif_pro_2026-09-30.db.gz"
    assert result["external"] == {"state": "disabled"}
    assert svc.load_status()["local_last_success"]


# ------------------------------------------------------------ 4-10: açık
def test_enabled_creates_verified_weekly_and_monthly_with_manifest_and_source(tmp_path, live, repo):
    target = tmp_path / "Drive"
    target.mkdir()
    enable(target)
    result = svc.run_external(live, today=DAY, repo=repo)
    assert result["state"] == "ok"
    assert sorted(result["created"]) == ["monthly_2026-09", "weekly_2026-W40"]

    snap = target / "TeklifPro_Backup" / "weekly_2026-W40"
    manifest = json.loads((snap / "backup_manifest.json").read_text(encoding="utf-8"))
    assert manifest["app"] == "TeklifPro" and manifest["kind"] == "weekly"
    assert manifest["db"]["integrity"] == "ok"
    assert len(manifest["db"]["sha256"]) == 64 and manifest["db"]["size"] > 0
    assert manifest["machine"] and manifest["verified"] is True
    assert manifest["git"]["dirty"] is True

    source = snap / "source"
    for name in ("TeklifPro_source.bundle", "HEAD.txt", "git_status.txt",
                 "working_tree.patch", "untracked_manifest.txt"):
        assert (source / name).exists(), name
    assert "print('v2')" in (source / "working_tree.patch").read_text(encoding="utf-8")
    untracked = (source / "untracked_manifest.txt").read_text(encoding="utf-8")
    assert "notes.md" in untracked and "KOPYALANMADI" in untracked
    assert "huge.bin" not in untracked  # .gitignore'daki build/ listeye bile girmez
    assert not any(p.name == "notes.md" for p in snap.rglob("*"))  # içerik kopyalanmaz

    check = svc.verify_external_snapshot(snap, repo=repo)
    assert check["ok"], check["problems"]
    status = svc.load_status()
    assert status["external_last_error"] is None and status["external_last_success"]

    # Aynı hafta ikinci çalıştırma kopya çoğaltmaz.
    assert svc.run_external(live, today=DAY, repo=repo)["created"] == []


def test_bundle_restores_committed_code(tmp_path, live, repo):
    target = tmp_path / "USB"
    target.mkdir()
    enable(target)
    svc.run_external(live, today=DAY, repo=repo)
    bundle = target / "TeklifPro_Backup" / "weekly_2026-W40" / "source" / "TeklifPro_source.bundle"
    clone = tmp_path / "clone"
    subprocess.run(["git", "clone", "-q", str(bundle), str(clone)], check=True, capture_output=True)
    assert (clone / "app.py").read_text(encoding="utf-8") == "print('v1')\n"


# ------------------------------------------------------------ 11-15: hedef erişilemez
def test_unreachable_target_logs_error_and_never_reports_success(tmp_path, live):
    svc.save_external_config(True, str(tmp_path / "cikarilmis_usb"))
    result = svc.run(tmp_path / "local", live, today=DAY)
    assert result["created"]  # yerel yedek alındı
    assert result["external"]["state"] == "failed"
    assert "Harici yedek alınamadı. Yerel yedek başarıyla oluşturuldu." in result["external"]["error"]
    status = svc.load_status()
    assert status["local_last_success"]
    assert status.get("external_last_success") is None
    assert "Harici yedek alınamadı" in status["external_last_error"]["message"]


def test_check_target_reports_missing_folder(tmp_path):
    result = svc.check_external_target(tmp_path / "yok")
    assert result["ok"] is False and "ulaşılamıyor" in result["error"]


# ------------------------------------------------------------ retention
def fake_snapshot(root, name, kind, app="TeklifPro"):
    folder = root / name
    folder.mkdir()
    (folder / "backup_manifest.json").write_text(json.dumps({"app": app, "kind": kind}), encoding="utf-8")
    return folder


def test_retention_removes_only_app_owned_snapshots(tmp_path, live, repo):
    base = tmp_path / "OneDrive"
    base.mkdir()
    enable(base)
    root = base / "TeklifPro_Backup"
    for week in range(1, 9):
        fake_snapshot(root, f"weekly_2026-W{week:02d}", "weekly")
    for month in range(1, 13):
        fake_snapshot(root, f"monthly_2025-{month:02d}", "monthly")
    foreign = [
        base / "Belgelerim" / "fatura.pdf",               # hedef kökündeki kullanıcı dosyası
        base / "weekly_2020-W01" / "x.txt",                # TeklifPro_Backup dışında, adı benzer
        root / "Kullanici klasoru" / "not.txt",            # tanınmayan klasör
        root / "weekly_2019-W01" / "manifestsiz.txt",      # ad uyuyor ama manifest yok
        root / "benim_notum.txt",
    ]
    for f in foreign:
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text("kullanıcı", encoding="utf-8")
    other_app = fake_snapshot(root, "weekly_2018-W01", "weekly", app="BaskaUygulama")
    stale_tmp = root / ".tmp_weekly_2026-W01_dead"
    stale_tmp.mkdir()
    (stale_tmp / svc.TMP_MARK).write_text("x", encoding="utf-8")

    result = svc.run_external(live, today=DAY, repo=repo)
    assert result["state"] == "ok"
    weekly = sorted(p.name for p in root.iterdir() if svc._is_ours(p, "weekly"))
    monthly = sorted(p.name for p in root.iterdir() if svc._is_ours(p, "monthly"))
    assert len(weekly) == 5 and weekly[-1] == "weekly_2026-W40"
    assert len(monthly) == 12 and monthly[-1] == "monthly_2026-09"
    for f in foreign:
        assert f.exists(), f
    assert other_app.exists()
    assert not stale_tmp.exists()


def test_prune_refuses_without_marker(tmp_path):
    root = tmp_path / "TeklifPro_Backup"
    fake_snapshot(root.parent, "TeklifPro_Backup", "weekly")  # yalnız klasörü oluşturmak için
    fake_snapshot(root, "weekly_2026-W01", "weekly")
    with pytest.raises(RuntimeError):
        svc.prune_external(tmp_path, "weekly", 0)
    assert (root / "weekly_2026-W01").exists()


# ------------------------------------------------------------ doğrulama ve restore
def test_corrupted_copy_is_not_reported_valid(tmp_path, live, repo):
    target = tmp_path / "NAS"
    target.mkdir()
    enable(target)
    svc.run_external(live, today=DAY, repo=repo)
    snap = target / "TeklifPro_Backup" / "weekly_2026-W40"
    with gzip.open(snap / "teklif_pro.db.gz", "wb") as fh:
        fh.write(b"bozuk")
    check = svc.verify_external_snapshot(snap)
    assert check["ok"] is False and check["problems"]
    with pytest.raises(SystemExit):
        svc.restore(tmp_path / "local", snap, live, check_running=False)
    assert svc.inspect_db(live)["counts"] == {"customers": 2}


def test_restore_from_external_snapshot_into_copy(tmp_path, live, repo):
    target = tmp_path / "Drive"
    target.mkdir()
    enable(target)
    svc.run_external(live, today=DAY, repo=repo)
    copy = make_db(tmp_path / "kopya.db", rows=("X",))
    result = svc.restore(tmp_path / "local", target / "TeklifPro_Backup" / "weekly_2026-W40", copy,
                         check_running=False)
    assert result["integrity"] == "ok"
    assert svc.inspect_db(copy)["counts"] == {"customers": 2}
    assert result["safety_copy"]


def test_never_overwrites_foreign_folder_with_same_name(tmp_path, live, repo):
    target = tmp_path / "Drive"
    (target / "TeklifPro_Backup" / "weekly_2026-W40").mkdir(parents=True)
    (target / "TeklifPro_Backup" / "weekly_2026-W40" / "benim.txt").write_text("x", encoding="utf-8")
    with pytest.raises(svc.ExternalBackupError):
        svc.create_external_snapshot(target, live, "weekly", "2026-W40", repo=repo)
    assert (target / "TeklifPro_Backup" / "weekly_2026-W40" / "benim.txt").exists()
    assert not list((target / "TeklifPro_Backup").glob(".tmp_*"))


# ------------------------------------------------------------ API
@pytest.fixture
def api(tmp_path, monkeypatch, live):
    monkeypatch.setenv("DATABASE_URL", f"sqlite+aiosqlite:///{live.as_posix()}")
    monkeypatch.setenv("TEKLIFPRO_BACKUP_DIR", str(tmp_path / "local"))
    with TestClient(create_app()) as client:
        yield client


def test_status_endpoint_reports_db_and_backups(api, live):
    data = api.get("/api/v1/system/status").json()
    assert data["database"]["integrity"] == "ok"
    assert data["database"]["path"] == str(live)
    assert data["external_backup"]["enabled"] is False
    assert data["backend"]["running"] is True


def test_external_settings_require_a_writable_folder(api, tmp_path):
    assert api.put("/api/v1/system/external-backup", json={"enabled": True}).status_code == 422
    assert api.put("/api/v1/system/external-backup",
                   json={"enabled": True, "path": str(tmp_path / "yok")}).status_code == 409
    (tmp_path / "hedef").mkdir()
    res = api.post("/api/v1/system/external-backup/test", json={"path": str(tmp_path / "hedef")})
    assert res.json()["ok"] is True
    res = api.put("/api/v1/system/external-backup", json={"enabled": True, "path": str(tmp_path / "hedef")})
    assert res.status_code == 200 and res.json()["external_backup"]["enabled"] is True
    res = api.put("/api/v1/system/external-backup", json={"enabled": False, "path": str(tmp_path / "hedef")})
    assert res.json()["external_backup"]["enabled"] is False


def test_backup_now_creates_manual_copy(api, tmp_path):
    res = api.post("/api/v1/system/backup-now")
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["local"]["integrity"] == "ok"
    assert body["external"] == {"state": "disabled"}
    assert list((tmp_path / "local" / "manual").glob("teklif_pro_manual_*.db.gz"))
    assert body["status"]["local_backup"]["last_success_at"]


def test_feedback_note_is_appended_locally(api):
    res = api.post("/api/v1/system/feedback",
                   json={"screen": "/quotes/new", "text": "Ürün aramada duraksadım", "app_version": "1.0.0"})
    assert res.status_code == 201
    lines = (svc.config_dir() / "pilot_feedback.jsonl").read_text(encoding="utf-8").splitlines()
    entry = json.loads(lines[-1])
    assert entry["screen"] == "/quotes/new" and entry["text"] == "Ürün aramada duraksadım"
    assert api.post("/api/v1/system/feedback", json={"text": ""}).status_code == 422
