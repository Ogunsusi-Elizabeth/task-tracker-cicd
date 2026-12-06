# Task Tracker CI/CD Project

A small Flask task tracker for practicing automated testing, Docker, persistent storage, GitHub Actions, and deployment to AWS EC2.

## Current status

The Flask app supports adding, completing, and deleting tasks. SQLite stores task data, and `/healthz` checks both the app and its database. Automated API tests, a Docker image, and a Compose setup are now included. Deployment, EC2, and rollback remain future milestones.

## Run locally

Requires Python 3.11 or newer.

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
python -m flask --app app run --debug
```

Open <http://127.0.0.1:5000>. The local SQLite database is created at `instance/tasks.sqlite3`.

## Automated tests

Install the development requirements (the command above includes pytest), then run:

```powershell
python -m pytest
```

The tests call the Flask app through its test client and use a fresh temporary SQLite database per test. They cover health, creating/listing, input validation, completion, deletion, and missing tasks.

## Run with Docker

With Docker Desktop running and its engine available:

```powershell
docker compose up --build -d
docker compose ps
```

Open <http://localhost:8000>. Compose mounts the named `task-data` volume at `/data`, where the container stores `tasks.sqlite3`. Recreating or updating the container keeps this volume, so tasks remain. To stop the app while keeping data, run `docker compose down`. To deliberately erase the saved tasks too, run `docker compose down --volumes`.

The image runs Gunicorn as a non-root user and Docker checks `/healthz` periodically. The app uses `DATABASE_PATH` so tests can point each run at an isolated temporary database and the container can use its persistent volume.

## Health check

With the app running, open <http://127.0.0.1:5000/healthz>. A healthy response is `{"status":"ok"}`.

## Project milestones

1. Build and verify the application locally.
2. Add automated tests and a Docker image. (Files are in place; execution awaits a usable Python/Docker runtime.)
3. Run the container with a persistent volume.
4. Deploy to an EC2 instance with only required network access.
5. Add a GitHub Actions workflow that tests before building and deploying.
6. Demonstrate an update and a rollback while keeping task data.

No live deployment URL is available yet.
