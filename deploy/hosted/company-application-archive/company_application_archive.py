"""Retain a company's records while permanently closing its registry entry."""


def ensure_schema(db):
    db.execute("""
        CREATE TABLE IF NOT EXISTS company_application_archives (
            application_id TEXT PRIMARY KEY REFERENCES company_applications(id),
            archived_by TEXT NOT NULL,
            archived_at TEXT NOT NULL
        )
    """)
    # Older review handlers also write to this registry during a rolling update.
    db.execute("""
        CREATE TRIGGER IF NOT EXISTS archived_company_stays_blocked
        BEFORE UPDATE OF status ON company_applications
        WHEN NEW.status <> 'blocked' AND EXISTS (
            SELECT 1 FROM company_application_archives WHERE application_id = OLD.id
        )
        BEGIN
            SELECT RAISE(ABORT, 'company application archived');
        END
    """)


def visible_applications(db):
    ensure_schema(db)
    return db.execute("""
        SELECT a.* FROM company_applications AS a
        WHERE NOT EXISTS (
            SELECT 1 FROM company_application_archives AS archived
            WHERE archived.application_id = a.id
        )
        ORDER BY a.created_at DESC LIMIT 200
    """).fetchall()


def is_archived(db, company_id):
    return db.execute(
        'SELECT 1 FROM company_application_archives WHERE application_id = ?',
        (company_id,),
    ).fetchone() is not None


def archive_application(db, company_id, actor_id, timestamp):
    """Return False for a missing application. Retries preserve the first audit entry."""
    ensure_schema(db)
    db.execute('BEGIN IMMEDIATE')
    if is_archived(db, company_id):
        return True
    updated = db.execute("""
        UPDATE company_applications
        SET status = 'blocked', auth_version = auth_version + 1, updated_at = ?, reviewed_by = ?
        WHERE id = ?
    """, (timestamp, actor_id, company_id))
    if updated.rowcount == 0:
        return False
    db.execute("""
        INSERT INTO company_application_archives (application_id, archived_by, archived_at)
        VALUES (?, ?, ?)
    """, (company_id, actor_id, timestamp))
    return True
