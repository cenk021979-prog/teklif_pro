"""Verify migration against a backup; --apply upgrades only the local dev DB.

Run from backend: .venv/Scripts/python tools/upgrade_local_database.py [--apply]
Original customer/catalog/quote columns are compared without logging their data.
"""
import argparse
from contextlib import closing
from datetime import datetime
import hashlib
import os
from pathlib import Path
import sqlite3
import sys
import tempfile

from alembic import command
from alembic.config import Config
from sqlalchemy.engine import make_url

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from app.config import get_settings


def quoted(name):
    return '"' + name.replace('"', '""') + '"'


def snapshot(path, shape=None):
    with closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True)) as db:
        if shape is None:
            tables = [r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name != 'alembic_version'")]
            shape = {t: [r[1] for r in db.execute(f'PRAGMA table_info({quoted(t)})')] for t in tables}
        values = {}
        for table, columns in shape.items():
            rows = db.execute(f'SELECT {",".join(map(quoted, columns))} FROM {quoted(table)}').fetchall()
            payload = repr(sorted(rows, key=repr)).encode('utf-8')
            values[table] = (len(rows), hashlib.sha256(payload).hexdigest())
        assert db.execute('PRAGMA integrity_check').fetchone()[0] == 'ok', 'Database integrity check failed'
        return shape, values


def upgrade(path):
    previous = os.environ.get('DATABASE_URL')
    os.environ['DATABASE_URL'] = f'sqlite+aiosqlite:///{path.as_posix()}'
    get_settings.cache_clear()
    try:
        config = Config(str(ROOT / 'alembic.ini'))
        config.set_main_option('script_location', str(ROOT / 'alembic'))
        command.upgrade(config, 'head')
    finally:
        if previous is None:
            os.environ.pop('DATABASE_URL', None)
        else:
            os.environ['DATABASE_URL'] = previous
        get_settings.cache_clear()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    os.chdir(ROOT)
    source = ROOT / 'dev_teklif_pro.db'
    if not source.is_file():
        raise SystemExit('Local dev_teklif_pro.db not found')
    configured = make_url(get_settings().database_url or '')
    if configured.get_backend_name() != 'sqlite' or Path(configured.database).resolve() != source.resolve():
        raise SystemExit('Refusing: configured database is not this workspace local development database')
    with tempfile.TemporaryDirectory(prefix='teklif_migration_') as temp:
        trial = Path(temp) / 'trial.db'
        with closing(sqlite3.connect(source.as_uri() + '?mode=ro', uri=True)) as db, closing(sqlite3.connect(trial)) as copy:
            db.backup(copy)
        shape, before = snapshot(trial)
        upgrade(trial)
        assert snapshot(trial, shape)[1] == before, 'Migration changed existing data'
    print('Migration trial passed; existing rows and fields preserved.')
    if not args.apply:
        return
    backup_dir = ROOT / 'backups'
    backup_dir.mkdir(exist_ok=True)
    backup = backup_dir / f'pre_features_{datetime.now():%Y%m%d_%H%M%S_%f}.db'
    with closing(sqlite3.connect(source.as_uri() + '?mode=ro', uri=True)) as db, closing(sqlite3.connect(backup)) as copy:
        db.backup(copy)
    shape, before = snapshot(backup)
    print(f'Backup: {backup}')
    upgrade(source)
    assert snapshot(source, shape)[1] == before, 'Existing data differs from backup; investigate before further use'
    print('Local migration completed; original rows and fields preserved.')


if __name__ == '__main__':
    main()
