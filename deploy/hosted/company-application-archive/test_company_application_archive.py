import sqlite3
import unittest

import company_application_archive as archives


FIRST = 'a' * 32
SECOND = 'b' * 32


def create_registry(db):
    db.executescript("""
        CREATE TABLE company_applications (
            id TEXT PRIMARY KEY, username TEXT UNIQUE, email TEXT UNIQUE,
            full_name TEXT, company_name TEXT, phone TEXT,
            status TEXT CHECK(status IN ('approved', 'pending', 'blocked')),
            password_hash TEXT, auth_version INTEGER, created_at TEXT,
            updated_at TEXT, reviewed_by TEXT
        );
        CREATE TABLE users (username TEXT, email TEXT);
        CREATE TABLE company_application_events (
            application_id TEXT, action TEXT, actor_id TEXT, created_at TEXT
        );
    """)
    for company in (FIRST, SECOND):
        db.execute("""
            INSERT INTO company_applications
            VALUES (?, ?, ?, 'Contact', 'Company', '', 'approved', NULL, 7, 'today', 'today', NULL)
        """, (company, company, company + '@example.invalid'))
    db.commit()


class RegistryTests(unittest.TestCase):
    def test_all_states_preserve_registry_and_first_audit(self):
        for initial_status in ('approved', 'pending', 'blocked'):
            with self.subTest(initial_status=initial_status), sqlite3.connect(':memory:') as db:
                db.row_factory = sqlite3.Row
                create_registry(db)
                db.execute('UPDATE company_applications SET status=? WHERE id=?', (initial_status, FIRST))
                db.commit()
                self.assertEqual(len(archives.visible_applications(db)), 2)
                for actor in ('owner', 'retry'):
                    self.assertTrue(archives.archive_application(db, FIRST, actor, actor))
                    db.commit()
                self.assertEqual([r['id'] for r in archives.visible_applications(db)], [SECOND])
                rows = db.execute('SELECT status, auth_version FROM company_applications ORDER BY id')
                self.assertEqual([tuple(r) for r in rows], [('blocked', 8), ('approved', 7)])
                audit = db.execute('SELECT archived_by, archived_at FROM company_application_archives').fetchall()
                self.assertEqual([tuple(r) for r in audit], [('owner', 'owner')])
                with self.assertRaises(sqlite3.IntegrityError):
                    db.execute("UPDATE company_applications SET status='approved' WHERE id=?", (FIRST,))
                db.rollback()
                self.assertFalse(archives.archive_application(db, 'missing', 'owner', 'today'))


if __name__ == '__main__':
    unittest.main()
