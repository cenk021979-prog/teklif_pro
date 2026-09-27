from __future__ import annotations

import asyncio
import base64
import io
import zipfile
from decimal import Decimal

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app
from app.models.product import Product
from app.services.product_import_service import (
    apply_catalog_import,
    float_tr,
    parse_imported_rows,
    preview_catalog_import,
    read_xlsx_rows_from_bytes,
)


def _create_minimal_xlsx_bytes(rows: list[list[str]]) -> bytes:
    """Generates a valid, minimal OpenXML .xlsx in memory for testing."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        content_types = (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '</Types>'
        )
        z.writestr("[Content_Types].xml", content_types)

        root_rels = (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>'
        )
        z.writestr("_rels/.rels", root_rels)

        wb = (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets>'
            '</workbook>'
        )
        z.writestr("xl/workbook.xml", wb)

        wb_rels = (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>'
        )
        z.writestr("xl/_rels/workbook.xml.rels", wb_rels)

        # Build sheet1.xml with inlineStr
        sheet_rows = []
        for r_idx, r in enumerate(rows, start=1):
            cell_strs = []
            for c_idx, cell in enumerate(r):
                col_letter = chr(ord("A") + c_idx)
                ref = f"{col_letter}{r_idx}"
                escaped = (
                    str(cell)
                    .replace("&", "&amp;")
                    .replace("<", "&lt;")
                    .replace(">", "&gt;")
                )
                cell_strs.append(f'<c r="{ref}" t="inlineStr"><is><t>{escaped}</t></is></c>')
            sheet_rows.append(f'<row r="{r_idx}">{"".join(cell_strs)}</row>')

        sheet = (
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
            f'<sheetData>{"".join(sheet_rows)}</sheetData>'
            '</worksheet>'
        )
        z.writestr("xl/worksheets/sheet1.xml", sheet)

    buf.seek(0)
    return buf.read()


@pytest.fixture
def test_setup():
    """Isolated in-memory SQLite test environment."""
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
        yield {"engine": engine, "session_factory": session_factory, "client": client}


def test_float_tr_parsing():
    assert float_tr("100") == 100.0
    assert float_tr("1250,50") == 1250.50
    assert float_tr("1.250,50") == 1250.50
    assert float_tr(" 350.75 $ ") == 350.75
    assert float_tr("€ 45,00") == 45.0
    assert float_tr("invalid_price") is None
    assert float_tr(None) is None


def test_read_xlsx_rows_from_bytes():
    raw_data = [
        ["Ana Bölüm", "Marka", "Model", "Fiyat", "Para Birimi"],
        ["Kamera", "Hikvision", "DS-2CD2043G2-I", "120.50", "USD"],
        ["Yangın", "Honeywell", "NOTIFIER-X", "450,00", "EUR"],
    ]
    xlsx_bytes = _create_minimal_xlsx_bytes(raw_data)
    rows = read_xlsx_rows_from_bytes(xlsx_bytes)
    assert len(rows) == 3
    assert rows[0] == ["Ana Bölüm", "Marka", "Model", "Fiyat", "Para Birimi"]
    assert rows[1][0] == "Kamera"
    assert rows[1][2] == "DS-2CD2043G2-I"
    assert rows[2][3] == "450,00"


def test_parse_imported_rows():
    raw_data = [
        ["Ana Bölüm", "Marka", "Model", "Kullanıcı Dostu Ad", "Fiyat", "Para Birimi", "Etiketler"],
        ["Kamera", "Hikvision", "DS-2CD101", "4MP IP Bullet", "120.00", "USD", "IP, 4MP, PoE"],
        ["", "MarkaYok", "", "İsimsiz", "50", "USD", ""],  # Hatalı (Kategori & Model yok)
        ["Alarm", "Ajax", "AJAX-HUB2", "Hub 2 Paneli", "geçersiz_fiyat", "EUR", ""],  # Fiyat hatalı
    ]
    parsed, errors = parse_imported_rows(raw_data)
    # All 3 data rows are parsed: 1 valid, 2 with errors
    assert len(parsed) == 3
    assert parsed[0]["category"] == "Kamera"
    assert parsed[0]["sku"] == "DS-2CD101"
    assert parsed[0]["list_price"] == 120.0
    assert parsed[0]["tags"] == ["IP", "4MP", "PoE"]

    error_row = [p for p in parsed if p["sku"] == "AJAX-HUB2"][0]
    assert "_error" in error_row
    assert "Fiyat okunamadı" in error_row["_error"]



def test_preview_and_apply_catalog_import(test_setup):
    async def _run():
        session_factory = test_setup["session_factory"]
        engine = test_setup["engine"]
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)

        async with session_factory() as session:
            # 1. Setup initial product in DB
            existing_p = Product(
                name="Mevcut Kamera",
                sku="CAM-EXISTING-01",
                category="Kamera",
                brand="Hikvision",
                list_price=Decimal("100.00"),
                price_currency="USD",
                description="Eski açıklama",
                barcode="8690000000001",
                is_active=True,
            )
            session.add(existing_p)
            await session.commit()

            # 2. Test rows: 1 changed, 1 new, 1 error
            test_rows = [
                {
                    "_row_number": 2,
                    "category": "Kamera",
                    "brand": "Hikvision",
                    "sku": "CAM-EXISTING-01",
                    "name": "Mevcut Kamera",
                    "list_price": 150.0,
                    "price_currency": "USD",
                    "description": "Yeni güncel açıklama",
                },
                {
                    "_row_number": 3,
                    "category": "Kamera",
                    "brand": "Dahua",
                    "sku": "CAM-NEW-02",
                    "name": "Yeni Dahua Kamera",
                    "list_price": 85.0,
                    "price_currency": "USD",
                    "description": "Yeni ürün",
                },
                {
                    "_row_number": 4,
                    "_error": "Model / SKU boş",
                    "category": "Kamera",
                    "brand": "Marka",
                    "sku": "",
                    "name": "Model Yok",
                    "list_price": 50.0,
                },
            ]

            report = await preview_catalog_import(session, test_rows)
            assert report["total_rows"] == 3
            assert report["guncellenecek_count"] == 1
            assert report["eklenecek_count"] == 1
            assert report["hatali_count"] == 1

            # 3. Apply changes
            result = await apply_catalog_import(session, report["rows"])
            assert result["success"] is True
            assert result["added_count"] == 1
            assert result["updated_count"] == 1

            # 4. Verify updated product in DB
            updated = await session.get(Product, existing_p.id)
            assert float(updated.list_price) == 150.0
            assert updated.description == "Yeni güncel açıklama"

            # 5. Verify newly added product in DB
            res = await session.execute(select(Product).where(Product.sku == "CAM-NEW-02"))
            new_prod = res.scalar_one_or_none()
            assert new_prod is not None
            assert new_prod.brand == "Dahua"
            assert float(new_prod.list_price) == 85.0

            # 6. Test Idempotency: Preview again should show 0 EKLENECEK, 0 GÜNCELLENECEK, 2 ATLANACAK
            test_rows_idempotent = [
                {
                    "_row_number": 2,
                    "category": "Kamera",
                    "brand": "Hikvision",
                    "sku": "CAM-EXISTING-01",
                    "name": "Mevcut Kamera",
                    "list_price": 150.0,
                    "price_currency": "USD",
                    "description": "Yeni güncel açıklama",
                },
                {
                    "_row_number": 3,
                    "category": "Kamera",
                    "brand": "Dahua",
                    "sku": "CAM-NEW-02",
                    "name": "Yeni Dahua Kamera",
                    "list_price": 85.0,
                    "price_currency": "USD",
                    "description": "Yeni ürün",
                },
            ]
            second_report = await preview_catalog_import(session, test_rows_idempotent)
            assert second_report["eklenecek_count"] == 0
            assert second_report["guncellenecek_count"] == 0
            assert second_report["atlanacak_count"] == 2

    asyncio.run(_run())


def test_api_import_preview_and_apply_e2e(test_setup):
    client: TestClient = test_setup["client"]

    raw_data = [
        ["Ana Bölüm", "Marka", "Model", "Kullanıcı Dostu Ad", "Fiyat", "Para Birimi"],
        ["Interkom", "Akuvox", "AKU-E12W", "Tek Butonlu IP Zil Paneli", "180,00", "USD"],
    ]
    xlsx_bytes = _create_minimal_xlsx_bytes(raw_data)
    b64_str = base64.b64encode(xlsx_bytes).decode("utf-8")

    # 1. Preview API call
    res_preview = client.post(
        "/api/v1/products/import-preview",
        json={"file_bytes_base64": b64_str, "filename": "test_intercom.xlsx"},
    )
    assert res_preview.status_code == 200
    preview_data = res_preview.json()
    assert preview_data["total_rows"] == 1
    assert preview_data["eklenecek_count"] == 1
    assert preview_data["rows"][0]["status"] == "EKLENECEK"
    assert preview_data["rows"][0]["sku"] == "AKU-E12W"

    # 2. Apply API call
    res_apply = client.post(
        "/api/v1/products/import-apply",
        json={"items": preview_data["rows"]},
    )
    assert res_apply.status_code == 200
    apply_data = res_apply.json()
    assert apply_data["success"] is True
    assert apply_data["added_count"] == 1

    # 3. Verify product now exists in products list
    res_list = client.get("/api/v1/products", params={"q": "AKU-E12W"})
    assert res_list.status_code == 200
    prods = res_list.json()
    assert len(prods) == 1
    assert prods[0]["sku"] == "AKU-E12W"
    assert prods[0]["list_price"] == 180.0
