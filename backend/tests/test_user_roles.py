"""Yetkiler (Satış/Servis/Muhasebe/Yönetici) ve açılış ekranı.

Yetkisi olmayan bölüm sunucuda da kapalıdır (403); açılış yalnız yetkili alandan.
"""
import asyncio
import sqlite3

import pytest
from alembic import command
from alembic.config import Config
from fastapi import Depends
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.config import get_settings
from app.core import roles as role_rules
from app.core.security import hash_password
from app.database import Base, get_session
from app.main import create_app
from app.models.user import User
from app.routers.auth import get_current_user


@pytest.fixture
def make_client():
    """make_client(roles) → (client, kullanıcı id); kullanıcı DB'de gerçek kayıttır."""
    engine = create_async_engine('sqlite+aiosqlite:///:memory:', poolclass=StaticPool)
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    clients = []

    async def setup():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
    asyncio.run(setup())

    def add_user(username, roles, active=True):
        async def create():
            async with sessions() as db:
                user = User(username=username, email=f'{username}@local.test', password_hash=hash_password('x' * 12),
                            full_name=username.title(), is_active=active, roles=roles)
                db.add(user)
                await db.commit()
                return user.id
        return asyncio.run(create())

    def build(roles, username='kisi'):
        uid = add_user(username, roles)
        app = create_app()

        async def session():
            async with sessions() as db:
                yield db

        async def current(db=Depends(get_session)):
            return await db.get(User, uid)
        app.dependency_overrides[get_session] = session
        app.dependency_overrides[get_current_user] = current
        client = TestClient(app)
        client.__enter__()
        clients.append(client)
        return client, uid

    build.add_user = add_user
    yield build
    for client in clients:
        client.__exit__(None, None, None)
    asyncio.run(engine.dispose())


def status(client, method, path):
    body = {} if method in ('POST', 'PUT', 'PATCH') else None
    return client.request(method, '/api/v1' + path, json=body).status_code


@pytest.mark.parametrize('roles,allowed,denied', [
    (['service'],
     [('GET', '/visits/'), ('GET', '/service-requests/'), ('GET', '/customers/'), ('GET', '/products/'),
      ('GET', '/settings/service'), ('GET', '/users/technicians')],
     [('GET', '/quotes/'), ('POST', '/quotes/'), ('GET', '/invoices/'), ('GET', '/accounting/services'),
      ('GET', '/documents/drafts'), ('POST', '/products/'), ('PUT', '/settings/service'), ('GET', '/users'),
      ('GET', '/system/status'), ('GET', '/projects/')]),
    (['sales'],
     [('GET', '/quotes/'), ('GET', '/projects/'), ('GET', '/customers/'), ('GET', '/products/'), ('POST', '/products/')],
     [('GET', '/visits/'), ('GET', '/service-requests/'), ('GET', '/invoices/'), ('GET', '/accounting/services'),
      ('GET', '/documents/drafts'), ('GET', '/users/technicians')]),
    (['accounting'],
     [('GET', '/accounting/services'), ('GET', '/documents/drafts'), ('GET', '/invoices/'), ('GET', '/visits/'),
      ('GET', '/customers/')],
     [('POST', '/visits/'), ('GET', '/quotes/'), ('GET', '/service-requests/'), ('GET', '/users')]),
    (['admin'],
     [('GET', '/quotes/'), ('GET', '/visits/'), ('GET', '/accounting/services'), ('GET', '/users'),
      ('PUT', '/settings/service')],
     []),
])
def test_server_refuses_sections_outside_the_users_roles(make_client, roles, allowed, denied):
    client, _ = make_client(roles)
    for method, path in allowed:
        assert status(client, method, path) != 403, (roles, method, path)
    for method, path in denied:
        assert status(client, method, path) == 403, (roles, method, path)


def test_two_roles_union_and_unknown_paths_closed():
    from types import SimpleNamespace
    both = SimpleNamespace(roles=['sales', 'service'])
    assert role_rules.can_access(both, '/quotes/', 'GET') and role_rules.can_access(both, '/visits/3/photos', 'POST')
    assert not role_rules.can_access(both, '/accounting/services', 'GET')
    assert role_rules.can_access(SimpleNamespace(roles=['service']), '/exchange-rates/usd-try', 'GET')
    assert not role_rules.can_access(both, '/yeni-bolum', 'GET')  # listede yok → yalnız Yönetici
    assert not role_rules.can_access(SimpleNamespace(), '/customers/', 'GET')  # yetkisiz nesne
    assert role_rules.normalize_roles(['Admin', 'service', 'x', 'service']) == ['service', 'admin']


def test_me_reports_roles_and_start_screen_only_from_permitted_homes(make_client):
    client, _ = make_client(['service', 'sales'])
    me = client.get('/api/v1/auth/me').json()
    assert (me['roles'], me['start_screen'], me['homes']) == (['sales', 'service'], 'service', ['service', 'sales'])
    assert client.put('/api/v1/auth/me/start-screen', json={'start_screen': 'accounting'}).status_code == 403
    changed = client.put('/api/v1/auth/me/start-screen', json={'start_screen': 'sales'})
    assert changed.status_code == 200 and changed.json()['start_screen'] == 'sales'
    assert client.get('/api/v1/auth/me').json()['start_screen'] == 'sales'


def test_admin_manages_roles_with_lockout_guards(make_client):
    admin, admin_id = make_client(['admin'], username='yonetici')
    tech_id = make_client.add_user('ahmet', ['admin'])
    users = {u['username']: u for u in admin.get('/api/v1/users').json()}
    assert users['ahmet']['roles'] == ['admin']

    res = admin.patch(f'/api/v1/users/{tech_id}', json={'roles': ['service', 'sales']})
    assert res.status_code == 200 and res.json()['roles'] == ['sales', 'service']
    assert res.json()['start_screen'] == 'service'
    assert admin.patch(f'/api/v1/users/{tech_id}', json={'roles': ['kral']}).status_code == 422
    assert admin.patch(f'/api/v1/users/{tech_id}', json={'roles': []}).status_code == 422
    # Son etkin Yönetici kendini düşüremez; kendini pasifleştiremez.
    assert admin.patch(f'/api/v1/users/{admin_id}', json={'roles': ['sales']}).status_code == 409
    assert admin.patch(f'/api/v1/users/{admin_id}', json={'is_active': False}).status_code == 409
    techs = admin.get('/api/v1/users/technicians').json()
    assert [t['full_name'] for t in techs] == ['Ahmet', 'Yonetici']


def test_removed_role_drops_start_screen_back_to_permitted(make_client):
    admin, _ = make_client(['admin'], username='yonetici')
    person, pid = make_client(['service', 'sales'], username='mehmet')
    assert person.put('/api/v1/auth/me/start-screen', json={'start_screen': 'sales'}).status_code == 200
    admin.patch(f'/api/v1/users/{pid}', json={'roles': ['service']})
    assert person.get('/api/v1/auth/me').json()['start_screen'] == 'service'


def test_migration_0022_existing_users_become_admin(tmp_path, monkeypatch):
    database = tmp_path / 'roles.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0021_invoice_discount_withholding')
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO users(id, username, email, password_hash, full_name, is_active, created_at, "
                       "updated_at) VALUES (1, 'cenk', 'c@x', 'h', 'Cenk', 1, '2026-09-01', '2026-09-01')")
            db.commit()
        command.upgrade(config, '0022_user_roles')
        with sqlite3.connect(database) as db:
            assert db.execute('SELECT roles, start_screen FROM users').fetchone() == ('["admin"]', None)
        command.downgrade(config, '0021_invoice_discount_withholding')
        with sqlite3.connect(database) as db:
            assert 'roles' not in [r[1] for r in db.execute('PRAGMA table_info(users)')]
            assert db.execute('SELECT username FROM users').fetchone() == ('cenk',)
    finally:
        get_settings.cache_clear()
