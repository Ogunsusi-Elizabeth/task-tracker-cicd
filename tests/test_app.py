"""API tests using a separate temporary SQLite database for each test."""

import pytest

from app import app, init_db


@pytest.fixture
def client(tmp_path):
    app.config.update(TESTING=True, DATABASE_PATH=tmp_path / "tasks.sqlite3")
    init_db()
    with app.test_client() as test_client:
        yield test_client


def test_health_check(client):
    response = client.get("/healthz")

    assert response.status_code == 200
    assert response.json == {"status": "ok"}


def test_create_and_list_task(client):
    created = client.post("/api/tasks", json={"title": "Write tests"})

    assert created.status_code == 201
    assert created.json["title"] == "Write tests"
    assert created.json["completed"] is False

    listed = client.get("/api/tasks")
    assert listed.status_code == 200
    assert [task["title"] for task in listed.json] == ["Write tests"]


@pytest.mark.parametrize("payload", [{}, {"title": "   "}, {"title": 42}])
def test_reject_invalid_task_title(client, payload):
    response = client.post("/api/tasks", json=payload)

    assert response.status_code == 400


def test_reject_task_title_over_200_characters(client):
    response = client.post("/api/tasks", json={"title": "x" * 201})

    assert response.status_code == 400


def test_complete_and_delete_task(client):
    task = client.post("/api/tasks", json={"title": "Deploy"}).json

    completed = client.patch(
        f"/api/tasks/{task['id']}", json={"completed": True}
    )
    assert completed.status_code == 200
    assert completed.json["completed"] is True

    deleted = client.delete(f"/api/tasks/{task['id']}")
    assert deleted.status_code == 204
    assert client.get("/api/tasks").json == []


def test_update_missing_task_returns_404(client):
    response = client.patch("/api/tasks/999", json={"completed": True})

    assert response.status_code == 404


def test_reject_non_boolean_completed_value(client):
    task = client.post("/api/tasks", json={"title": "Deploy"}).json

    response = client.patch(
        f"/api/tasks/{task['id']}", json={"completed": "yes"}
    )

    assert response.status_code == 400
