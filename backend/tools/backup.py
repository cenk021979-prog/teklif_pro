"""Teklif Pro yedek aracı — komut satırı (TP-019K, TP-020).

Mantık app/services/backup_service.py içindedir (API de aynısını kullanır).

    python backend/tools/backup.py run                    # yerel yedek (+ açıksa harici)
    python backend/tools/backup.py now                    # "Şimdi Yedekle"
    python backend/tools/backup.py status                 # durum (JSON)
    python backend/tools/backup.py list                   # yerel yedekler
    python backend/tools/backup.py verify <yedek>         # .db.gz ya da harici snapshot klasörü
    python backend/tools/backup.py restore <yedek>        # backend kapalıyken geri yükle
    python backend/tools/backup.py external-test <klasör> # yazma izni testi
    python backend/tools/backup.py external-set --enable --path <klasör> | --disable
    python backend/tools/backup.py code-bundle [--dest KLASÖR]
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.services.backup_service import *  # noqa: E402,F401,F403
from app.services import backup_service as _svc  # noqa: E402


def _print(data) -> None:
    print(json.dumps(data, ensure_ascii=False, indent=2, default=str))


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="Teklif Pro yedek aracı")
    parser.add_argument("--root", type=Path, default=None)
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_run = sub.add_parser("run")
    p_run.add_argument("--photos", type=Path, default=os.environ.get("TEKLIFPRO_PHOTO_DIR"))
    p_run.add_argument("--no-external", action="store_true")
    sub.add_parser("now")
    sub.add_parser("status")
    sub.add_parser("list")
    p_verify = sub.add_parser("verify")
    p_verify.add_argument("backup", type=Path)
    p_restore = sub.add_parser("restore")
    p_restore.add_argument("backup", type=Path)
    p_test = sub.add_parser("external-test")
    p_test.add_argument("path")
    p_set = sub.add_parser("external-set")
    group = p_set.add_mutually_exclusive_group(required=True)
    group.add_argument("--enable", action="store_true")
    group.add_argument("--disable", action="store_true")
    p_set.add_argument("--path", default=None)
    p_code = sub.add_parser("code-bundle")
    p_code.add_argument("--dest", type=Path, default=None)
    args = parser.parse_args(argv)

    root = args.root or _svc.local_root()
    if args.cmd == "run":
        photos = Path(args.photos) if args.photos else None
        result = _svc.run(root, _svc.resolve_db_path(), photos=photos, external=not args.no_external)
        _print(result)
        if (result.get("external") or {}).get("state") == "failed":
            # Yerel yedek tamam; harici hata açıkça söylenir ama açılışı engellemez.
            print(result["external"]["error"], file=sys.stderr)
    elif args.cmd == "now":
        _print(_svc.backup_now(root, _svc.resolve_db_path()))
    elif args.cmd == "status":
        _print(_svc.system_status())
    elif args.cmd == "list":
        _svc.ensure_root(root)
        for kind in ("daily", "weekly", "monthly", "manual", "pre_restore"):
            for p in sorted((root / kind).glob("*.db.gz")):
                print(f"{kind:12} {p.name:40} {p.stat().st_size:>10,} B")
    elif args.cmd == "verify":
        target = args.backup
        _print(_svc.verify_external_snapshot(target) if target.is_dir() else _svc.verify_backup(target))
    elif args.cmd == "restore":
        _print(_svc.restore(root, args.backup, _svc.resolve_db_path()))
    elif args.cmd == "external-test":
        result = _svc.check_external_target(args.path)
        _print(result)
        return 0 if result["ok"] else 1
    elif args.cmd == "external-set":
        if args.enable and not args.path:
            parser.error("--enable için --path gerekli")
        _print(_svc.save_external_config(args.enable, args.path))
    elif args.cmd == "code-bundle":
        print(_svc.code_bundle(args.dest or (root / "code")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
