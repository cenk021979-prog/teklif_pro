from fastapi.testclient import TestClient

from app.main import create_app


def test_health_endpoint_is_available_under_versioned_api() -> None:
    client = TestClient(create_app())

    response = client.get("/api/v1/health")

    assert response.status_code == 200
    assert response.json() == {
        "status": "ok",
        "service": "teklif-pro-api",
        "version": "0.1.0",
        "environment": "development",
    }


def test_openapi_contract_exposes_health_endpoint() -> None:
    client = TestClient(create_app())

    response = client.get("/openapi.json")

    assert response.status_code == 200
    assert "/api/v1/health" in response.json()["paths"]

