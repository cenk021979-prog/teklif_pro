"""TP-022: servis fotoğrafları — dosya arşivde, DB'de ilişki + metadata."""
import base64
from pathlib import Path

import pytest
from fastapi import HTTPException

from app.services import file_archive
from tests.test_operations_api import client, customer  # noqa: F401  (fixture)

JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 200
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 100


@pytest.fixture
def archive(tmp_path, monkeypatch):
    root = tmp_path / "service_photos"
    monkeypatch.setenv("TEKLIFPRO_PHOTO_DIR", str(root))
    return root


_seq = iter(range(1, 1000))


def visit(client):
    cid = customer(client, name=f'Foto Firma {next(_seq)}')
    res = client.post('/api/v1/visits/', json={'customer_id': cid, 'pricing_version': 2,
                                               'labor_amount_try': 2500})
    assert res.status_code == 201, res.text
    return res.json()


def upload(client, visit_id, raw=JPEG, uid='uid-00000001', caption='Kamera öncesi'):
    return client.post(f'/api/v1/visits/{visit_id}/photos', json={
        'client_uid': uid, 'file_name': 'IMG_1.jpg', 'caption': caption,
        'data_base64': base64.b64encode(raw).decode()})


def test_upload_names_file_by_service_code_and_serves_content(client, archive):
    v = visit(client)
    res = upload(client, v['id'])
    assert res.status_code == 201, res.text
    photo = res.json()
    month = v['actual_date'][:7]
    assert photo['stored_path'] == f"{month}/{v['service_code']}_01_kamera-oncesi.jpg"
    assert (archive / photo['stored_path']).read_bytes() == JPEG
    assert photo['content_type'] == 'image/jpeg' and photo['size_bytes'] == len(JPEG)
    content = client.get(f"/api/v1/visits/{v['id']}/photos/{photo['id']}/content")
    assert content.status_code == 200 and content.content == JPEG
    second = upload(client, v['id'], raw=PNG, uid='uid-00000002', caption=None).json()
    assert second['stored_path'].endswith(f"{v['service_code']}_02.png")


def test_retry_with_same_client_uid_does_not_duplicate(client, archive):
    v = visit(client)
    first = upload(client, v['id']).json()
    again = upload(client, v['id'])
    assert again.status_code == 201 and again.json()['id'] == first['id']
    assert len(client.get(f"/api/v1/visits/{v['id']}/photos").json()) == 1
    assert len(list(archive.rglob('*.jpg'))) == 1
    other = visit(client)
    assert upload(client, other['id']).status_code == 409


def test_rejects_non_image_oversize_and_bad_base64(client, archive):
    v = visit(client)
    assert upload(client, v['id'], raw=b'hello world text', uid='uid-text0001').status_code == 415
    assert upload(client, v['id'], raw=b'%PDF-1.7 ...', uid='uid-pdf00001').status_code == 415
    big = JPEG + b'\x00' * (10 * 1024 * 1024)
    assert upload(client, v['id'], raw=big, uid='uid-big00001').status_code == 413
    bad = client.post(f"/api/v1/visits/{v['id']}/photos", json={
        'client_uid': 'uid-bad00001', 'data_base64': '***not base64***'})
    assert bad.status_code == 422
    assert client.post('/api/v1/visits/9999/photos', json={
        'client_uid': 'uid-none0001', 'data_base64': base64.b64encode(JPEG).decode()}).status_code == 404
    assert list(archive.rglob('*.*')) == []


def test_caption_update_and_soft_remove_keeps_archive_file(client, archive):
    v = visit(client)
    photo = upload(client, v['id']).json()
    path = f"/api/v1/visits/{v['id']}/photos/{photo['id']}"
    assert client.patch(path, json={'caption': 'Switch sonrası'}).json()['caption'] == 'Switch sonrası'
    assert client.delete(path).json() == {'id': photo['id'], 'is_active': False}
    assert client.get(f"/api/v1/visits/{v['id']}/photos").json() == []
    assert client.get(path + '/content').status_code == 404
    assert (archive / photo['stored_path']).exists()  # dosya silinmez


def test_resolve_inside_rejects_path_traversal(tmp_path):
    (tmp_path / 'root').mkdir()
    (tmp_path / 'secret.txt').write_text('x')
    with pytest.raises(HTTPException):
        file_archive.resolve_inside(tmp_path / 'root', '../secret.txt')


def test_default_root_is_next_to_sqlite_database(monkeypatch):
    monkeypatch.delenv('TEKLIFPRO_PHOTO_DIR', raising=False)
    monkeypatch.setenv('DATABASE_URL', 'sqlite+aiosqlite:////var/lib/teklifpro/teklif_pro.db')
    from app.config import get_settings
    get_settings.cache_clear()
    try:
        root = file_archive.archive_root('TEKLIFPRO_PHOTO_DIR', 'service_photos')
        assert root.as_posix().endswith('/var/lib/teklifpro/service_photos')
    finally:
        get_settings.cache_clear()
