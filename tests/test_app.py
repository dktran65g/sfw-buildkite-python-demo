import uuid

import pytest

from app import create_app


@pytest.fixture()
def client():
    return create_app().test_client()


def test_health(client):
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.get_json() == {"status": "ok"}


def test_id_is_uuid(client):
    resp = client.get("/id")
    assert resp.status_code == 200
    uuid.UUID(resp.get_json()["id"])


def test_stats(client):
    resp = client.get("/stats?n=3,1,2")
    assert resp.status_code == 200
    assert resp.get_json() == {"count": 3, "sum": 6.0, "mean": 2.0, "sorted": [1.0, 2.0, 3.0]}


@pytest.mark.parametrize("path", ["/stats", "/stats?n=", "/stats?n=1,x"])
def test_stats_bad_input(client, path):
    assert client.get(path).status_code == 400
