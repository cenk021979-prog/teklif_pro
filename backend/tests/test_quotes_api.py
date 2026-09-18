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
    """Test C & D: Taslak durumundaki teklif doğrudan PUT ile güncellenir ve toplamlar Decimal ile yeniden hesaplanır."""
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
    assert updated["title"] == "Yeni Başlık"
    assert len(updated["items"]) == 2
    # 3*200 = 600, vat 120; 1*50 = 50, vat 10. Total sub: 650, vat: 130, grand: 780
    assert updated["subtotal_usd"] == 650.0
    assert updated["vat_total_usd"] == 130.0
    assert updated["total_amount_usd"] == 780.0


def test_sent_put_content_blocked(test_setup):
    """Test E: 'sent' durumundaki teklife PUT içerik değişikliği 409 Conflict döner."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Sent Test"})
    quote_id = create_res.json()["id"]

    # Status PATCH -> sent
    patch_res = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "sent"})
    assert patch_res.status_code == 200

    # PUT content attempt
    put_res = client.put(f"/api/v1/quotes/{quote_id}", json={"title": "Değiştirilemez"})
    assert put_res.status_code == 409
    assert "doğrudan değiştirilemez" in put_res.json()["detail"]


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
    """Test M: Taslak durumundaki tekliften revizyon açılmaya çalışılırsa 409 döner."""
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

    # R0 -> R1 revizyonu aç
    r1_res = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    assert r1_res.status_code == 201
    r1 = r1_res.json()

    assert r1["revision_number"] == 1
    assert r1["status"] == "draft"
    assert r1["root_quote_id"] == r0_id
    assert r1["parent_quote_id"] == r0_id
    assert r1["quote_code_base"] == r0["quote_code_base"]
    assert r1["quote_code"].endswith("-R1")
    assert len(r1["items"]) == 1
    assert r1["items"][0]["description"] == "R0 Kalemi"

    # R1 taslağını düzenle (kalem ekle)
    r1_id = r1["id"]
    client.put(
        f"/api/v1/quotes/{r1_id}",
        json={
            "title": "R1 Yeni Başlık",
            "items": [
                {"product_code": "P1", "description": "R0 Kalemi", "quantity": 1.0, "unit_price_usd": 500.0, "vat_rate": 20.0},
                {"product_code": "P2", "description": "R1 Ek Kalem", "quantity": 2.0, "unit_price_usd": 100.0, "vat_rate": 20.0},
            ],
        },
    )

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


def test_no_branching_rule(test_setup):
    """Test Q: R0 -> R1 varken tekrar R0 üzerinden revizyon açma isteği 409 ile engellenir."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Branching Test"})
    r0_id = create_res.json()["id"]
    client.patch(f"/api/v1/quotes/{r0_id}/status", json={"status": "sent"})

    # R0 -> R1 oluştur
    r1_res = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    assert r1_res.status_code == 201

    # Tekrar R0 üzerinden revizyon dene => 409
    dup_rev = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    assert dup_rev.status_code == 409
    assert "en son revizyonu üzerinden" in dup_rev.json()["detail"]


def test_archive_does_not_break_latest_rule(test_setup):
    """Test R & AD: R0 -> R1 varken R1 arşivlense bile R0 tekrar latest sayılamaz; 409 döner."""
    client, _ = test_setup
    create_res = client.post("/api/v1/quotes/", json={"customer_id": 101, "title": "Archive Latest Test"})
    r0_id = create_res.json()["id"]
    client.patch(f"/api/v1/quotes/{r0_id}/status", json={"status": "sent"})

    r1_res = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    r1_id = r1_res.json()["id"]

    # R1'i arşivle (soft-delete)
    del_res = client.delete(f"/api/v1/quotes/{r1_id}")
    assert del_res.status_code == 200

    # R0 üzerinden revizyon iste => hâlâ 409 dönmeli!
    r0_rev = client.post(f"/api/v1/quotes/{r0_id}/revisions")
    assert r0_rev.status_code == 409
    assert "en son revizyonu üzerinden" in r0_rev.json()["detail"]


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
        "customer_email": "cenk@gudeteknoloji.com.tr",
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
