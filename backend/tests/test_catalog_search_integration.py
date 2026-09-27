from tests.test_products_api import test_setup


def test_ascii_turkish_search_supplier_and_code_are_consistent(test_setup):
    client, _ = test_setup
    created = client.post('/api/v1/products/', json={
        'name': 'IŞIKLI DIŞ KAMERA', 'sku': 'CAM-01', 'supplier': 'Güde Teknoloji',
        'offer_description': 'ÇİFT yönlü görüş', 'match_codes': ['EXT-CAM42'],
    })
    assert created.status_code == 201
    expected = created.json()['id']
    for term in ['gude dis kamera', 'KAMERA dış GÜDE', 'cift gorus ISIKLI', 'EXT-CAM42']:
        result = client.get('/api/v1/products/', params={'search': term})
        assert result.status_code == 200, result.text
        assert [p['id'] for p in result.json()] == [expected], term
    for term in ['gude olmayan', '%', '_']:
        assert client.get('/api/v1/products/', params={'search': term}).json() == []
