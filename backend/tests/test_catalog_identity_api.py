"""TP-016: Katalog kimliği (Marka · Model · Kısa ad) ve veri güvenliği sözleşmesi.

Flutter katalog/form ekranları bu davranışlara dayanır:
- model kodu, marka, ürün adı ve tip ile sunucu tarafında arama,
- `model_code` yanıtında dahili SKU/hash sızmaz,
- kısmi güncelleme ürün ID'sini, dahili SKU'yu ve katalog görselini bozmaz.
"""

from __future__ import annotations

from tests.test_products_api import test_setup  # noqa: F401  (fixture)

INTERNAL_SKU = "v075|hikvision|ds-2cd1023g2-liuf|cb26f66cbef8"
CATALOG_IMAGE = "assets/product_images_v075/Hikvision_DS-2CD1023G2-LIUF.png"


def _create_hikvision(client, **overrides):
    payload = {
        "name": "DS-2CD1023G2-LIUF",
        "sku": INTERNAL_SKU,
        "brand": "Hikvision",
        "display_name": "2MP Fixed Bullet Network Kamera",
        "category": "Kamera ve Kayıt",
        "sub_category": "IP",
        "device_type": "Bullet",
        "service_price_usd": 55,
        "site_price_usd": 60,
        "source_image_path": CATALOG_IMAGE,
        "import_source": "v075",
        **overrides,
    }
    res = client.post("/api/v1/products/", json=payload)
    assert res.status_code == 201, res.text
    return res.json()


def _create_decoy(client):
    res = client.post(
        "/api/v1/products/",
        json={
            "name": "Kart Okuyucu KR-100",
            "sku": "seed|acme|kr-100|aa11bb22cc33",
            "brand": "Acme",
            "category": "Kart Okuyucu",
        },
    )
    assert res.status_code == 201, res.text
    return res.json()


def _search(client, term):
    res = client.get("/api/v1/products/", params={"search": term})
    assert res.status_code == 200, res.text
    return [p["id"] for p in res.json()]


def test_catalog_search_finds_by_model_brand_name_and_type(test_setup):
    client, _ = test_setup
    target = _create_hikvision(client)
    _create_decoy(client)

    for term in [
        "1023",  # model kodunun parçası
        "DS-2CD1023G2-LIUF",  # tam model kodu
        "ds-2cd1023g2-liuf",  # küçük harf
        "Hikvision",  # marka
        "2 MP",  # kısa ad (2MP) — sözcük ayrık yazılsa da
        "Bullet",  # cihaz tipi / ad
        "kamera bullet",  # ad + tip, sırayla bağımsız
        "Kamera ve Kayıt",  # kategori
    ]:
        assert _search(client, term) == [target["id"]], term

    assert _search(client, "DS-9999") == []


def test_response_model_code_never_exposes_internal_identity(test_setup):
    client, _ = test_setup
    hik = _create_hikvision(client)
    decoy = _create_decoy(client)

    assert hik["model_code"] == "DS-2CD1023G2-LIUF"
    # Model kalıbı içermeyen ürün: yanıt adı döndürür; dahili anahtar asla değil.
    assert decoy["model_code"] == "Kart Okuyucu KR-100"
    for product in (hik, decoy):
        assert "|" not in product["model_code"]
        assert not product["model_code"].startswith(("v07", "seed"))
        # Dahili SKU DB'de ve API'de eşleştirme için durur (değiştirilmez).
        assert "|" in product["sku"]


def test_partial_update_preserves_id_internal_sku_and_catalog_image(test_setup):
    client, _ = test_setup
    created = _create_hikvision(client)

    res = client.put(
        f"/api/v1/products/{created['id']}",
        json={
            "brand": "Hikvision",
            "display_name": "2 MP Bullet IP Kamera",
            "list_price": 75.5,
            "supplier": "Güde",
        },
    )
    assert res.status_code == 200, res.text
    updated = res.json()

    assert updated["id"] == created["id"]
    assert updated["sku"] == INTERNAL_SKU
    assert updated["source_image_path"] == CATALOG_IMAGE
    assert updated["import_source"] == "v075"
    assert updated["name"] == "DS-2CD1023G2-LIUF"
    assert updated["display_name"] == "2 MP Bullet IP Kamera"
    assert updated["list_price"] == 75.5
    assert updated["service_price_usd"] == 55.0
    assert updated["site_price_usd"] == 60.0
    assert updated["model_code"] == "DS-2CD1023G2-LIUF"


def test_local_image_override_round_trip_keeps_catalog_original(test_setup):
    client, _ = test_setup
    created = _create_hikvision(client)

    # Özel görsel: yalnız image_url yazılır, katalog orijinali (source_image_path) kalır.
    res = client.put(
        f"/api/v1/products/{created['id']}", json={"image_url": "local:u1abc.png"}
    )
    assert res.status_code == 200, res.text
    assert res.json()["image_url"] == "local:u1abc.png"
    assert res.json()["source_image_path"] == CATALOG_IMAGE

    # Özel görseli kaldır: katalog orijinaline dönülür, hiçbir yol kaybolmaz.
    res = client.put(f"/api/v1/products/{created['id']}", json={"image_url": None})
    assert res.status_code == 200, res.text
    assert res.json()["image_url"] is None
    assert res.json()["source_image_path"] == CATALOG_IMAGE
    assert res.json()["sku"] == INTERNAL_SKU


def test_update_clearing_optional_identity_fields_is_explicit(test_setup):
    client, _ = test_setup
    created = _create_hikvision(client, supplier="Güde")

    # Kullanıcı formda alanı boşaltırsa açıkça null gönderilir ve uygulanır;
    # gönderilmeyen alanlar ise dokunulmadan kalır.
    res = client.put(f"/api/v1/products/{created['id']}", json={"supplier": None})
    assert res.status_code == 200, res.text
    assert res.json()["supplier"] is None
    assert res.json()["brand"] == "Hikvision"
    assert res.json()["display_name"] == "2MP Fixed Bullet Network Kamera"
