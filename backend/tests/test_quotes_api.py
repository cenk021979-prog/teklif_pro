from __future__ import annotations

import asyncio
from decimal import Decimal

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app
from app.models.quote import Quote, QuoteItem


@pytest.fixture
def test_setup():
    """
    Bellek-içi SQLite test ortamı (sqlite+aiosqlite:///:memory:).
    """
    engine = create_async_engine(
        "sqlite+aiosqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    session_factory = async_sessionmaker(engine, expire_on_commit=False)

    app = create_app()

    async def override_get_session():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session

    with TestClient(app) as client:
        async def init_db():
            async with engine.begin() as conn:
                await conn.run_sync(Base.metadata.create_all)

        asyncio.run(init_db())
        yield client, session_factory

    async def cleanup():
        await engine.dispose()

    asyncio.run(cleanup())


def test_create_quote_r0(test_setup):
    """Test A & B & T: Yeni Quote oluşturma -> R0 oluşur, kod üretilir, root_quote_id=None."""
    client, _ = test_setup
    payload = {
        "customer_id": 101,
        "title": "Klima Santrali Teklifi",
        "description": "Detaylı santral montajı",
        "customer_company_name": "Acme Corp",
        "customer_contact_name": "Ahmet Yılmaz",
        "customer_phone": "05551234567",
        "customer_address": "Organize Sanayi Bölgesi",
        "exchange_rate": 34.50,
        "items": [
            {
                "product_code": "PRD-001",
                "description": "Klima Santrali",
                "quantity": 2.0,
                "unit": "Adet",
                "unit_price_usd": 1500.0,
                "vat_rate": 20.0,
            }
        ],
    }
    res = client.post("/api/v1/quotes/", json=payload)
    assert res.status_code == 201, res.text
    data = res.json()

    assert data["revision_number"] == 0
    assert data["status"] == "draft"
    assert data["root_quote_id"] is None
    assert data["parent_quote_id"] is None
    assert data["quote_code"].endswith("-R0")
    assert data["quote_code_base"] in data["quote_code"]
    assert data["customer_company_name"] == "Acme Corp"
    assert len(data["items"]) == 1

    # Canonical totals: 2 * 1500 = 3000 USD subtotal, VAT 20% = 600 USD, Total = 3600 USD
    assert data["subtotal_usd"] == 3000.0
    assert data["vat_total_usd"] == 600.0
    assert data["total_amount_usd"] == 3600.0

    # TRY totals with rate 34.50: 3000 * 34.5 = 103500, VAT = 20700, Total = 124200
    assert data["subtotal"] == 103500.0
    assert data["vat_total"] == 20700.0
    assert data["total_amount"] == 124200.0


def test_create_quote_status_bypass_denied(test_setup):
    """Test AE: Doğrudan 'accepted' veya 'sent' durumunda teklif oluşturma girişimi 422 ile engellenir."""
    client, _ = test_setup
    payload = {
        "customer_id": 101,
        "title": "Bypass Test",
        "status": "accepted",
        "items": [],
    }
    res = client.post("/api/v1/quotes/", json=payload)
    assert res.status_code == 422


def test_draft_content_put(test_setup):
    """Test C & D (TP-015C): Kaydedilmiş R0 teklifi PUT ile gerçek değişiklikle güncellendiğinde R0 korunur ve R1 oluşur."""
    client, _ = test_setup
    create_res = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "Eski Başlık",
            "items": [
                {"description": "Item 1", "quantity": 1.0, "unit_price_usd": 100.0, "vat_rate": 10.0}
            ],
        },
    )
    assert create_res.status_code == 201
    quote_id = create_res.json()["id"]

    update_payload = {
        "title": "Yeni Başlık",
        "items": [
            {"description": "Item 1", "quantity": 3.0, "unit_price_usd": 200.0, "vat_rate": 20.0},
            {"description": "Item 2", "quantity": 1.0, "unit_price_usd": 50.0, "vat_rate": 20.0},
        ],
    }
    put_res = client.put(f"/api/v1/quotes/{quote_id}", json=update_payload)
    assert put_res.status_code == 200
    updated = put_res.json()
    assert updated["id"] != quote_id
    assert updated["revision_number"] == 1
    assert updated["root_quote_id"] == quote_id
    assert updated["parent_quote_id"] == quote_id
    assert updated["title"] == "Yeni Başlık"
    assert len(updated["items"]) == 2
    # 3*200 = 600, vat 120; 1*50 = 50, vat 10. Total sub: 650, vat: 130, grand: 780
    assert updated["subtotal_usd"] == 650.0
    assert updated["vat_total_usd"] == 130.0
    assert updated["total_amount_usd"] == 780.0

    # R0 yerinde değişmemeli
    r0_after = client.get(f"/api/v1/quotes/{quote_id}").json()
    assert r0_after["revision_number"] == 0
    assert r0_after["title"] == "Eski Başlık"
    assert len(r0_after["items"]) == 1
    assert r0_after["subtotal_usd"] == 100.0


def test_sent_put_content_creates_new_revision_without_mutating_sent_r0(test_setup):
    """Test E (TP-015C): 'sent' durumundaki R0 teklifine PUT ile değişiklik gönderildiğinde R0 değişmez, R1 oluşur."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Sent Test"})
    quote_id = create_res.json()["id"]

    # Status PATCH -> sent
    patch_res = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "sent"})
    assert patch_res.status_code == 200

    # PUT content -> creates R1, leaves R0 untouched
    put_res = client.put(f"/api/v1/quotes/{quote_id}", json={"title": "R1 Başlığı"})
    assert put_res.status_code == 200
    r1 = put_res.json()
    assert r1["id"] != quote_id
    assert r1["revision_number"] == 1
    assert r1["status"] == "draft"
    assert r1["title"] == "R1 Başlığı"

    r0_after = client.get(f"/api/v1/quotes/{quote_id}").json()
    assert r0_after["status"] == "sent"
    assert r0_after["title"] == "Sent Test"


def test_status_transitions(test_setup):
    """Test F, G, H, I: İzin verilen ve yasak durum geçişleri."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Transition Test"})
    quote_id = create_res.json()["id"]

    # draft -> accepted (yasak!)
    res1 = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "accepted"})
    assert res1.status_code == 409

    # draft -> sent (izinli)
    res2 = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "sent"})
    assert res2.status_code == 200
    assert res2.json()["status"] == "sent"
    assert res2.json()["locked_at"] is not None

    # sent -> accepted (izinli)
    res3 = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "accepted"})
    assert res3.status_code == 200
    assert res3.json()["status"] == "accepted"

    # accepted -> draft (yasak!)
    res4 = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "draft"})
    assert res4.status_code == 409


def test_accepted_immutability(test_setup):
    """Test J, K, L: 'accepted' teklifin içeriği PUT ile değiştirilemez ve revizyon açılamaz."""
    client, _ = test_setup
    create_res = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "Accepted Immutability",
            "customer_company_name": "Orijinal Firma",
            "items": [{"description": "Item", "quantity": 1.0, "unit_price_usd": 100.0, "vat_rate": 20.0}],
        },
    )
    quote_id = create_res.json()["id"]
    client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "sent"})
    client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "accepted"})

    # PUT blocked
    put_res = client.put(f"/api/v1/quotes/{quote_id}", json={"title": "Yeni"})
    assert put_res.status_code == 409

    # Revision blocked
    rev_res = client.post(f"/api/v1/quotes/{quote_id}/revisions")
    assert rev_res.status_code == 409
    assert "Kabul edilmiş teklifler ticari geçmiş olarak değiştirilemez" in rev_res.json()["detail"]

    # Verify original preserved
    get_res = client.get(f"/api/v1/quotes/{quote_id}")
    assert get_res.json()["customer_company_name"] == "Orijinal Firma"
    assert get_res.json()["title"] == "Accepted Immutability"


def test_draft_revision_blocked(test_setup):
    """Test M: Taslak durumundaki tekliften değişikliksiz boş revizyon açılmaya çalışılırsa 409 döner."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Draft Rev Test"})
    quote_id = create_res.json()["id"]

    rev_res = client.post(f"/api/v1/quotes/{quote_id}/revisions")
    assert rev_res.status_code == 409
    assert "Taslak durumundaki teklif doğrudan düzenlenebilir" in rev_res.json()["detail"]


def test_revision_chain_flow(test_setup):
    """Test N, O, P, S, U, V, W, X, Y: R0 -> R1 -> R2 revizyon akışı ve bağımsız snapshotlar."""
    client, _ = test_setup
    create_res = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "Revizyon Akışı",
            "customer_company_name": "Firma A",
            "items": [
                {"product_code": "P1", "description": "R0 Kalemi", "quantity": 1.0, "unit_price_usd": 500.0, "vat_rate": 20.0}
            ],
        },
    )
    r0 = create_res.json()
    r0_id = r0["id"]

    # R0'ı gönder
    client.patch(f"/api/v1/quotes/{r0_id}/status", json={"status": "sent"})

    # R0 -> R1 gerçek değişiklikle düzenle
    r1_res = client.put(
        f"/api/v1/quotes/{r0_id}",
        json={
            "title": "R1 Yeni Başlık",
            "items": [
                {"product_code": "P1", "description": "R0 Kalemi", "quantity": 1.0, "unit_price_usd": 500.0, "vat_rate": 20.0},
                {"product_code": "P2", "description": "R1 Ek Kalem", "quantity": 2.0, "unit_price_usd": 100.0, "vat_rate": 20.0},
            ],
        },
    )
    assert r1_res.status_code == 200
    r1 = r1_res.json()
    r1_id = r1["id"]

    assert r1["revision_number"] == 1
    assert r1["status"] == "draft"
    assert r1["root_quote_id"] == r0_id
    assert r1["parent_quote_id"] == r0_id
    assert r1["quote_code_base"] == r0["quote_code_base"]
    assert r1["quote_code"].endswith("-R1")
    assert len(r1["items"]) == 2

    # R0'ın kalemlerinin değişmediğini doğrula
    r0_check = client.get(f"/api/v1/quotes/{r0_id}").json()
    assert len(r0_check["items"]) == 1
    assert r0_check["title"] == "Revizyon Akışı"

    # R1'i sent sonra rejected yap ve R1 üzerinden R2 türet
    p1 = client.patch(f"/api/v1/quotes/{r1_id}/status", json={"status": "sent"})
    assert p1.status_code == 200
    p2 = client.patch(f"/api/v1/quotes/{r1_id}/status", json={"status": "rejected"})
    assert p2.status_code == 200
    r2_res = client.post(f"/api/v1/quotes/{r1_id}/revisions")
    assert r2_res.status_code == 201
    r2 = r2_res.json()

    assert r2["revision_number"] == 2
    assert r2["status"] == "draft"
    assert r2["root_quote_id"] == r0_id
    assert r2["parent_quote_id"] == r1_id
    assert r2["quote_code"].endswith("-R2")
    assert len(r2["items"]) == 2  # R1'deki 2 kalemi devraldı

    # Zincir listeleme
    chain_res = client.get(f"/api/v1/quotes/{r2['id']}/revisions")
    assert chain_res.status_code == 200
    chain = chain_res.json()
    assert len(chain) == 3
    assert [q["revision_number"] for q in chain] == [0, 1, 2]


def test_historical_revision_edit_creates_max_plus_one(test_setup):
    """TP-015C Kural 2: R0, R1, R2 varken geçmişteki R0 açılıp değiştirilirse R0/R1/R2 korunur ve R3 (max+1) oluşur."""
    client, _ = test_setup
    r0 = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "R0 Başlık",
            "notes": "R0 Not",
            "items": [{"product_code": "CAM-1", "description": "Kamera 1", "quantity": 2.0, "unit_price_usd": 100.0}],
        },
    ).json()
    r0_id = r0["id"]

    # R0 -> R1
    r1 = client.put(f"/api/v1/quotes/{r0_id}", json={"title": "R1 Başlık", "notes": "R1 Not"}).json()
    assert r1["revision_number"] == 1

    # R1 -> R2
    r2 = client.put(f"/api/v1/quotes/{r1['id']}", json={"title": "R2 Başlık", "notes": "R2 Not"}).json()
    assert r2["revision_number"] == 2

    # Şimdi geçmişteki R0 açılıp gerçek bir değişiklik yapılarak kaydedilir -> R3 oluşmalı
    r3_res = client.put(f"/api/v1/quotes/{r0_id}", json={"notes": "R0 üzerinden R3 Notu"})
    assert r3_res.status_code == 200
    r3 = r3_res.json()
    assert r3["revision_number"] == 3
    assert r3["quote_code"].endswith("-R3")
    assert r3["root_quote_id"] == r0_id
    assert r3["parent_quote_id"] == r0_id
    assert r3["title"] == "R0 Başlık"  # R0'ın snapshot'ını temel aldı
    assert r3["notes"] == "R0 üzerinden R3 Notu"

    # R0, R1 ve R2 hiç bozulmamış olmalı
    assert client.get(f"/api/v1/quotes/{r0_id}").json()["notes"] == "R0 Not"
    assert client.get(f"/api/v1/quotes/{r1['id']}").json()["notes"] == "R1 Not"
    assert client.get(f"/api/v1/quotes/{r2['id']}").json()["notes"] == "R2 Not"


def test_archive_does_not_break_max_revision_rule(test_setup):
    """Test R & AD (TP-015C): R0 -> R1 varken R1 arşivlense bile yeni revizyon numarası max+1 (R2) olur."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Archive Latest Test"})
    r0_id = create_res.json()["id"]
    client.patch(f"/api/v1/quotes/{r0_id}/status", json={"status": "sent"})

    r1_res = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    r1_id = r1_res.json()["id"]
    assert r1_res.json()["revision_number"] == 1

    # R1'i arşivle (soft-delete)
    del_res = client.delete(f"/api/v1/quotes/{r1_id}")
    assert del_res.status_code == 200

    # R0 üzerinden yeni değişiklik kaydedildiğinde R1 ile çakışmaz, R2 üretir
    r2_res = client.put(f"/api/v1/quotes/{r0_id}", json={"title": "Arşiv Sonrası R2"})
    assert r2_res.status_code == 200
    assert r2_res.json()["revision_number"] == 2
    assert r2_res.json()["quote_code"].endswith("-R2")


def test_deterministic_daily_counter(test_setup):
    """Test AA: Günlük sayaç sıralı artar (1001, 1002...)."""
    client, _ = test_setup
    q1 = client.post("/api/v1/quotes/", json={"customer_id": 1, "title": "Teklif 1"}).json()
    q2 = client.post("/api/v1/quotes/", json={"customer_id": 1, "title": "Teklif 2"}).json()

    # İki teklifin kod tabanları sıralı olmalıdır
    code1 = q1["quote_code_base"]
    code2 = q2["quote_code_base"]
    assert code1 != code2
    seq1 = int(code1[-4:])
    seq2 = int(code2[-4:])
    assert seq2 == seq1 + 1


def test_customer_snapshot_preservation(test_setup):
    """Test AC: Müşteri bilgileri teklif üzerinde kalıcı saklanır."""
    client, _ = test_setup
    payload = {
        "customer_id": 999,
        "title": "Snapshot Test",
        "customer_company_name": "Gude Corp",
        "customer_contact_name": "Mehmet Cenk",
        "customer_phone": "+905550001122",
        "customer_address": "İstanbul, Türkiye",
        "customer_email": "cenk@gude.com",
        "customer_tax_number": "1234567890",
        "customer_tax_office": "Kadıköy",
        "items": [],
    }
    res = client.post("/api/v1/quotes/", json=payload)
    assert res.status_code == 201
    q = res.json()
    assert q["customer_company_name"] == "Gude Corp"
    assert q["customer_tax_number"] == "1234567890"
    assert q["customer_tax_office"] == "Kadıköy"


def test_not_found(test_setup):
    """Test Z: Var olmayan teklif için 404 döner."""
    client, _ = test_setup
    res = client.get("/api/v1/quotes/999999")
    assert res.status_code == 404


def test_precise_decimal_calculations(test_setup):
    """Test C: 0.1 + 0.2 gibi float hassasiyet problemlerinin Decimal ile önlendiği doğrulanır."""
    client, _ = test_setup
    payload = {
        "customer_id": 10,
        "title": "Hassas Finans Testi",
        "exchange_rate": 30.0,
        "items": [
            {"description": "A", "quantity": 3.0, "unit_price_usd": 0.1, "vat_rate": 20.0},
            {"description": "B", "quantity": 1.0, "unit_price_usd": 0.2, "vat_rate": 20.0},
        ],
    }
    res = client.post("/api/v1/quotes/", json=payload)
    assert res.status_code == 201
    d = res.json()
    # 3 * 0.1 = 0.3; 1 * 0.2 = 0.2. Toplam subtotal = 0.5
    assert d["subtotal_usd"] == 0.5
    # KDV: 0.5 * 20% = 0.1
    assert d["vat_total_usd"] == 0.1
    # Genel Toplam USD = 0.6
    assert d["total_amount_usd"] == 0.6
    # TRY: 0.5 * 30 = 15.0; VAT TRY = 3.0; Total TRY = 18.0
    assert d["subtotal"] == 15.0
    assert d["vat_total"] == 3.0
    assert d["total_amount"] == 18.0


def test_soft_delete_and_list_filters(test_setup):
    """Test AD: Soft delete (is_active=False) ve liste filtreleri doğrulanır."""
    client, _ = test_setup
    q1 = client.post("/api/v1/quotes/", json={"customer_id": 50, "title": "Aktif 1"}).json()
    q2 = client.post("/api/v1/quotes/", json={"customer_id": 50, "title": "Silinecek"}).json()
    q3 = client.post("/api/v1/quotes/", json={"customer_id": 51, "title": "Müşteri 51"}).json()

    # q2 silinir
    del_res = client.delete(f"/api/v1/quotes/{q2['id']}")
    assert del_res.status_code == 200
    assert del_res.json()["status"] == "ok"

    # Varsayılan listeleme q2'yi içermez
    active_list = client.get("/api/v1/quotes/").json()
    active_ids = [q["id"] for q in active_list]
    assert q1["id"] in active_ids
    assert q2["id"] not in active_ids
    assert q3["id"] in active_ids

    # include_inactive=True q2'yi de içerir
    all_list = client.get("/api/v1/quotes/?include_inactive=true").json()
    all_ids = [q["id"] for q in all_list]
    assert q2["id"] in all_ids

    # customer_id filtresi
    c50_list = client.get("/api/v1/quotes/?customer_id=50").json()
    assert all(q["customer_id"] == 50 for q in c50_list)
    assert q1["id"] in [q["id"] for q in c50_list]
    assert q3["id"] not in [q["id"] for q in c50_list]


def test_revision_collision_unique_constraint(test_setup):
    """Test AB: Veritabanında aynı root için aynı revision_number kaydetme girişimi kontrollü 409 üretir."""
    client, session_factory = test_setup
    q = client.post("/api/v1/quotes/", json={"customer_id": 1, "title": "Collision Test"}).json()
    q_id = q["id"]
    client.patch(f"/api/v1/quotes/{q_id}/status", json={"status": "sent"})

    # İlk R1 normal oluşur
    r1 = client.post(f"/api/v1/quotes/{q_id}/revisions").json()
    assert r1["revision_number"] == 1

    # Veritabanı seviyesinde aynı root_quote_id ve revision_number=1 ile manuel çakışma zorlaması:
    async def force_duplicate():
        async with session_factory() as session:
            dup = Quote(
                quote_code_base=q["quote_code_base"],
                quote_code=f"{q['quote_code_base']}-R1-DUP",
                revision_number=1,
                root_quote_id=q_id,
                customer_id=1,
                title="Dup",
            )
            session.add(dup)
            with pytest.raises(Exception):
                await session.commit()

    asyncio.run(force_duplicate())


def test_tp015c_noop_save_does_not_create_revision(test_setup):
    """TP-015C Kural 3: Gerçek değişiklik yoksa (boşluk, None vs '', sayı formatı farkları dahil) yeni revision oluşmaz."""
    client, _ = test_setup
    r0 = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "No-Op Teklif",
            "description": None,
            "notes": "",
            "exchange_rate": 35.5,
            "show_vat": True,
            "items": [
                {
                    "product_code": "DS-2CD1023G2-I",
                    "description": "2MP IP Bullet Kamera",
                    "quantity": 4,
                    "unit": "Adet",
                    "unit_price_usd": 100,
                    "discount_rate": 0,
                    "vat_rate": 20,
                }
            ],
        },
    ).json()
    r0_id = r0["id"]

    # 1. Boş / aynı değerlerle PUT (None vs "", 100 vs 100.0000, source_list_price=100.0)
    noop_res = client.put(
        f"/api/v1/quotes/{r0_id}",
        json={
            "customer_id": 101,
            "title": "  No-Op Teklif  ",
            "description": "   ",
            "notes": None,
            "exchange_rate": "35.500000",
            "show_vat": True,
            "issued_at": r0["created_at"],
            "exchange_rate_date": r0["created_at"],
            "items": [
                {
                    "product_code": "DS-2CD1023G2-I",
                    "description": "2MP IP Bullet Kamera  ",
                    "quantity": "4.0000",
                    "unit": "Adet",
                    "price_currency": "USD",
                    "source_list_price": 100.0,
                    "source_unit_price": 100.0,
                    "discount_rate": 0.0,
                    "vat_rate": 20.0,
                }
            ],
        },
    )
    assert noop_res.status_code == 200
    after_noop = noop_res.json()
    assert after_noop["id"] == r0_id
    assert after_noop["revision_number"] == 0

    chain = client.get(f"/api/v1/quotes/{r0_id}/revisions").json()
    assert len(chain) == 1
    assert chain[0]["revision_number"] == 0


def test_tp015c_double_click_retry_does_not_jump_r1_to_r2(test_setup):
    """TP-015C Kural 3: R0 -> R1 değişikliği çift tıklama / retry ile tekrar gönderildiğinde R2'ye sıçramaz."""
    client, _ = test_setup
    r0 = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "Çift Tık Testi",
            "exchange_rate": 35.0,
            "items": [
                {"product_code": "CAM-1", "description": "Kamera", "quantity": 2, "unit_price_usd": 100}
            ],
        },
    ).json()
    r0_id = r0["id"]

    edit_payload = {
        "title": "Çift Tık Testi",
        "exchange_rate": 35.0,
        "items": [
            {"product_code": "CAM-1", "description": "Kamera", "quantity": 5, "unit_price_usd": 100}
        ],
    }

    # İlk kayıt -> R1 oluşur
    first_save = client.put(f"/api/v1/quotes/{r0_id}", json=edit_payload).json()
    assert first_save["revision_number"] == 1
    r1_id = first_save["id"]

    # Aynı R0 üzerinde ikinci (retry / çift tık) kayıt -> R1 döner, R2 oluşmaz
    second_save_on_r0 = client.put(f"/api/v1/quotes/{r0_id}", json=edit_payload).json()
    assert second_save_on_r0["id"] == r1_id
    assert second_save_on_r0["revision_number"] == 1

    # R1 üzerinde aynı payload ile kayıt -> R1 döner, R2 oluşmaz
    save_on_r1 = client.put(f"/api/v1/quotes/{r1_id}", json=edit_payload).json()
    assert save_on_r1["id"] == r1_id
    assert save_on_r1["revision_number"] == 1

    chain = client.get(f"/api/v1/quotes/{r0_id}/revisions").json()
    assert [q["revision_number"] for q in chain] == [0, 1]


def test_tp015c_catalog_and_customer_changes_do_not_affect_r0_snapshot(test_setup):
    """TP-015C Kural 5, 6: Katalog ürün adı/fiyatı ve müşteri kartı değişse bile eski R0 snapshot'ı değişmez."""
    client, _ = test_setup
    cust = client.post(
        "/api/v1/customers/",
        json={
            "company_name": "Eski Müşteri A.Ş.",
            "contact_name": "Ali Veli",
            "phone": "05320000000",
            "address": "Eski Adres",
        },
    ).json()
    prod = client.post(
        "/api/v1/products",
        json={
            "name": "Kamera A",
            "sku": "CAM-A-01",
            "list_price": 100.0,
            "currency": "USD",
            "vat_rate": 20.0,
        },
    ).json()

    # Müşteri snapshot alanları açıkça gönderilmese bile DB'den o anki müşteri kartından dondurulur
    r0 = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": cust["id"],
            "title": "Katalog İzolasyon Testi",
            "exchange_rate": 34.0,
            "items": [
                {
                    "product_code": prod["sku"],
                    "description": prod["name"],
                    "quantity": 1,
                    "unit_price_usd": 100.0,
                    "vat_rate": 20.0,
                }
            ],
        },
    ).json()
    r0_id = r0["id"]
    assert r0["customer_company_name"] == "Eski Müşteri A.Ş."

    # Canlı müşteri ve canlı ürün kataloğunu güncelle: Kamera A (100) -> Kamera B (200)
    client.put(f"/api/v1/customers/{cust['id']}", json={"company_name": "Yeni Müşteri A.Ş."})
    client.put(
        f"/api/v1/products/{prod['id']}",
        json={"name": "Kamera B", "sku": "CAM-B-02", "list_price": 200.0},
    )

    # R0 tekrar okunduğunda canlı katalogdan veya canlı müşteriden etkilenmemeli
    r0_reloaded = client.get(f"/api/v1/quotes/{r0_id}").json()
    assert r0_reloaded["customer_company_name"] == "Eski Müşteri A.Ş."
    assert r0_reloaded["items"][0]["product_code"] == "CAM-A-01"
    assert r0_reloaded["items"][0]["description"] == "Kamera A"
    assert r0_reloaded["items"][0]["unit_price_usd"] == 100.0
    assert r0_reloaded["total_amount_usd"] == 120.0


def test_tp015c_exchange_rate_vat_and_show_vat_isolated_per_revision(test_setup):
    """TP-015C Kural 7: Kur, KDV oranı ve show_vat tercihi her revizyonda bağımsız saklanır."""
    client, _ = test_setup
    r0 = client.post(
        "/api/v1/quotes/",
        json={
            "customer_id": 101,
            "title": "Kur ve KDV Snapshot",
            "exchange_rate": 34.0,
            "show_vat": True,
            "items": [
                {"product_code": "NVR-1", "description": "8 Kanal NVR", "quantity": 1, "unit_price_usd": 200.0, "vat_rate": 20.0}
            ],
        },
    ).json()
    r0_id = r0["id"]

    # R0 üzerinde kur 36.0 ve show_vat=False yapılarak kaydedilir -> R1 oluşur
    r1 = client.put(
        f"/api/v1/quotes/{r0_id}",
        json={"exchange_rate": 36.0, "show_vat": False},
    ).json()
    assert r1["revision_number"] == 1
    assert r1["exchange_rate"] == 36.0
    assert r1["show_vat"] is False
    assert r1["total_amount"] == 240.0 * 36.0

    # R0 hala 34.0 kur ve show_vat=True korumalı
    r0_after = client.get(f"/api/v1/quotes/{r0_id}").json()
    assert r0_after["exchange_rate"] == 34.0
    assert r0_after["show_vat"] is True
    assert r0_after["total_amount"] == 240.0 * 34.0


def test_tp015c_item_reorder_creates_new_revision(test_setup):
    """TP-015C Kural 3: Kalem satır sırası değişimi gerçek değişikliktir ve yeni revizyon üretir."""
    client, _ = test_setup
    item_a = {"product_code": "A", "description": "Kalem A", "quantity": 1, "unit_price_usd": 50.0, "vat_rate": 20.0}
    item_b = {"product_code": "B", "description": "Kalem B", "quantity": 1, "unit_price_usd": 80.0, "vat_rate": 20.0}

    r0 = client.post(
        "/api/v1/quotes/",
        json={"customer_id": 101, "title": "Sıralama Testi", "exchange_rate": 35.0, "items": [item_a, item_b]},
    ).json()
    r0_id = r0["id"]

    # Sıralamayı [item_b, item_a] yap -> R1 oluşmalı
    r1 = client.put(
        f"/api/v1/quotes/{r0_id}",
        json={"items": [item_b, item_a]},
    ).json()
    assert r1["revision_number"] == 1
    assert [it["product_code"] for it in r1["items"]] == ["B", "A"]

    # R0 kendi sıralamasını [A, B] korumalı
    r0_after = client.get(f"/api/v1/quotes/{r0_id}").json()
    assert [it["product_code"] for it in r0_after["items"]] == ["A", "B"]


def _fetch_family_chain(session_factory, root_id):
    """Aile zincirini bağımsız bir oturumda okur (detached Quote listesi; items yüklü)."""
    from app.services import quote_service

    async def _read():
        async with session_factory() as session:
            return await quote_service._fetch_family_chain_desc(session, root_id)

    return asyncio.run(_read())


def _install_racing_family_read(monkeypatch, stale_chain):
    """
    Eşzamanlı iki PUT'u deterministik simüle eder: update_quote'un İLK aile okuması,
    rakip isteğin R1'i commit etmesinden ÖNCEki (yalnız R0'lı) durumu görür. Böylece istek
    R1 eklemeye çalışır ve gerçek DB unique constraint'i IntegrityError üretir.
    IntegrityError sonrasındaki tekrar okuma gerçek (güncel) DB durumunu döner.
    Dönüş: çağrı sayacı (2 = ilk okuma + IntegrityError sonrası tekrar okuma).
    """
    from app.services import quote_service

    real_fetch = quote_service._fetch_family_chain_desc
    calls = {"n": 0}

    async def racing_fetch(session, chain_root_id):
        calls["n"] += 1
        if calls["n"] == 1:
            return list(stale_chain)
        return await real_fetch(session, chain_root_id)

    monkeypatch.setattr(quote_service, "_fetch_family_chain_desc", racing_fetch)
    return calls


def _race_r0_payload():
    return {
        "customer_id": 101,
        "title": "Yarış Testi",
        "exchange_rate": 35.0,
        "items": [{"product_code": "CAM-1", "description": "Kamera", "quantity": 2, "unit_price_usd": 100}],
    }


def _race_edit_payload(quantity):
    return {
        "title": "Yarış Testi",
        "exchange_rate": 35.0,
        "items": [{"product_code": "CAM-1", "description": "Kamera", "quantity": quantity, "unit_price_usd": 100}],
    }


def test_tp015c1_concurrent_duplicate_save_is_idempotent(test_setup, monkeypatch):
    """TP-015C.1: Aynı R0 + aynı hedefle iki eşzamanlı PUT -> tek R1; ikinci istek IntegrityError sonrası mevcut R1'i döner (409 yok, R2 yok)."""
    client, session_factory = test_setup
    r0 = client.post("/api/v1/quotes/", json=_race_r0_payload()).json()
    r0_id = r0["id"]

    # İki istek de aile okumasını R1 oluşmadan ÖNCE yapmış (latest=R0 görüyor)
    stale_chain = _fetch_family_chain(session_factory, r0_id)
    assert [q.revision_number for q in stale_chain] == [0]

    # İstek A: R0 -> R1 oluşturur
    first = client.put(f"/api/v1/quotes/{r0_id}", json=_race_edit_payload(5))
    assert first.status_code == 200
    r1 = first.json()
    assert r1["revision_number"] == 1

    # İstek B: aynı hedef; latest=R0 sanıp R1 ekler -> unique constraint -> IntegrityError -> rollback -> tekrar oku
    calls = _install_racing_family_read(monkeypatch, stale_chain)
    second = client.put(f"/api/v1/quotes/{r0_id}", json=_race_edit_payload(5))
    assert calls["n"] == 2, "IntegrityError -> rollback -> yeniden okuma yolu çalışmadı"
    assert second.status_code == 200
    assert second.json()["id"] == r1["id"]
    assert second.json()["revision_number"] == 1

    # Tek R1, R2 yok; R0 dokunulmamış
    chain = client.get(f"/api/v1/quotes/{r0_id}/revisions").json()
    assert [q["revision_number"] for q in chain] == [0, 1]
    r0_after = client.get(f"/api/v1/quotes/{r0_id}").json()
    assert r0_after["items"][0]["quantity"] == 2


def test_tp015c1_concurrent_different_target_keeps_conflict(test_setup, monkeypatch):
    """TP-015C.1: Eşzamanlı yarışta ikinci isteğin hedefi oluşan R1'den FARKLIYSA gerçek 409 korunur; R2 oluşmaz, R1 bozulmaz."""
    client, session_factory = test_setup
    r0 = client.post("/api/v1/quotes/", json=_race_r0_payload()).json()
    r0_id = r0["id"]

    stale_chain = _fetch_family_chain(session_factory, r0_id)

    # İstek A: R1 (quantity=5)
    first = client.put(f"/api/v1/quotes/{r0_id}", json=_race_edit_payload(5))
    assert first.status_code == 200
    r1_id = first.json()["id"]

    # İstek B: farklı hedef (quantity=9) -> IntegrityError -> tekrar okuma -> fingerprint farklı -> 409
    calls = _install_racing_family_read(monkeypatch, stale_chain)
    second = client.put(f"/api/v1/quotes/{r0_id}", json=_race_edit_payload(9))
    assert calls["n"] == 2, "IntegrityError -> rollback -> yeniden okuma yolu çalışmadı"
    assert second.status_code == 409
    assert "çakışma" in second.json()["detail"]

    chain = client.get(f"/api/v1/quotes/{r0_id}/revisions").json()
    assert [q["revision_number"] for q in chain] == [0, 1]
    r1_after = client.get(f"/api/v1/quotes/{r1_id}").json()
    assert r1_after["items"][0]["quantity"] == 5


def test_quote_item_show_image_persistence_and_revision(test_setup):
    """Her teklif kalemi icin ayri show_image tercihi saklanir ve degisince yeni revizyon uretir."""
    client, _ = test_setup
    payload = {
        "customer_id": 101,
        "title": "Gorsel Secenek Testi",
        "exchange_rate": 35.0,
        "items": [
            {
                "product_code": "DS-2CE10DF0T-PF",
                "description": "ColorVu Kamera",
                "quantity": 1,
                "unit": "Adet",
                "unit_price_usd": 58.0,
                "vat_rate": 20.0,
            },
            {
                "product_code": "DS-2CE70DF0T-PF",
                "description": "ColorVu Dome Kamera",
                "quantity": 2,
                "unit": "Adet",
                "unit_price_usd": 58.0,
                "vat_rate": 20.0,
                "show_image": False,
            },
        ],
    }
    res = client.post("/api/v1/quotes/", json=payload)
    assert res.status_code == 201, res.text
    r0 = res.json()
    assert r0["items"][0]["show_image"] is True
    assert r0["items"][1]["show_image"] is False

    # Kalem 0'in gorsel tercihini kapatalim -> R1 olusmali, R0 ayni kalmali
    r1_payload = {
        "title": "Gorsel Secenek Testi",
        "exchange_rate": 35.0,
        "items": [
            {**payload["items"][0], "show_image": False},
            dict(payload["items"][1]),
        ],
    }
    up = client.put(f"/api/v1/quotes/{r0['id']}", json=r1_payload)
    assert up.status_code == 200, up.text
    r1 = up.json()
    assert r1["revision_number"] == 1
    assert r1["items"][0]["show_image"] is False
    assert r1["items"][1]["show_image"] is False

    r0_after = client.get(f"/api/v1/quotes/{r0['id']}").json()
    assert r0_after["items"][0]["show_image"] is True

    # Ayni degerlerle tekrar PUT -> no-op (R2 olusmaz)
    noop = client.put(f"/api/v1/quotes/{r1['id']}", json=r1_payload)
    assert noop.status_code == 200, noop.text
    assert noop.json()["id"] == r1["id"]
    assert noop.json()["revision_number"] == 1

    # Older clients omit the field on PUT. Preserve hidden rows on reorder.
    for row in r1_payload["items"]:
        row.pop("show_image")
    r1_payload["items"].reverse()
    legacy = client.put(f"/api/v1/quotes/{r1['id']}", json=r1_payload)
    assert legacy.status_code == 200, legacy.text
    assert not any(row["show_image"] for row in legacy.json()["items"])
    r1_payload["items"][0]["show_image"] = True
    restored = client.put(f"/api/v1/quotes/{legacy.json()['id']}", json=r1_payload)
    assert restored.status_code == 200
    assert [row["show_image"] for row in restored.json()["items"]] == [True, False]
