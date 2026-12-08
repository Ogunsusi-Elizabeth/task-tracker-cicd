# Task Tracker CI/CD on AWS

A small Flask task tracker used to demonstrate automated testing, Docker images, persistent SQLite storage, GitHub Actions, deployment to one AWS EC2 instance, health checks, and rollback.

## Live application

- App: [http://16.170.233.130:8000](http://16.170.233.130:8000)
- Health check: [http://16.170.233.130:8000/healthz](http://16.170.233.130:8000/healthz)
- Source repository: [Ogunsusi-Elizabeth/task-tracker-cicd](https://github.com/Ogunsusi-Elizabeth/task-tracker-cicd)

The EC2 public IP can change after the instance is stopped and started. If that happens, update the links above with the current public IP from the EC2 console. The demo endpoint currently uses HTTP.

## What the app does

- Add a task
- Mark a task complete or incomplete
- Delete a task
- Check application and database health at `/healthz`

Tasks are stored in SQLite at `/data/tasks.sqlite3` inside the container. Docker mounts the named volume `task-tracker-data` at `/data`, so replacing the container preserves its tasks.

## Architecture

```mermaid
flowchart LR
    Dev[Developer pushes to main] --> Repo[Public GitHub repository]
    Repo --> Tests[GitHub Actions: pytest]
    Tests -->|pass| Build[Build Docker image]
    Tests -->|fail| Stop[Stop: no publish or deployment]
    Build -->|GitHub OIDC short-lived role| ECR[Private Amazon ECR repository]
    Build --> Deploy[GitHub Actions deploy job]
    Deploy -->|Systems Manager Run Command| EC2[Ubuntu EC2 instance]
    EC2 -->|instance role pulls image| ECR
    EC2 --> Docker[Docker container on port 8000]
    Docker --> Volume[(task-tracker-data volume)]
    Volume --> SQLite[(SQLite database)]
    User[Browser] -->|HTTP :8000| Docker
```

## CI/CD flow

The workflow in `.github/workflows/ci.yml` runs on pushes to `main` and pull requests.

1. GitHub Actions installs the development requirements and runs `pytest`.
2. Only after tests pass on a push to `main`, Actions builds the Docker image and pushes commit-specific and `latest` tags to private Amazon ECR.
3. The deploy job uses GitHub OIDC to assume the `task-tracker-github-deploy` AWS role. It sends a deployment script to EC2 through Systems Manager; it does not need a private SSH key or a public SSH rule for GitHub runners.
4. The EC2 instance role authenticates Docker to ECR and pulls the image.
5. The deploy script replaces the `task-tracker` container, mounts the same `task-tracker-data` volume, and checks both the Docker health status and `/healthz`.
6. If the new container fails its health check, the script attempts to restore the previously running image.

`DEPLOY_ENABLED` is a GitHub Actions repository variable used to pause/resume automatic deployment. GitHub settings also include the `AWS_ROLE_ARN` repository secret and the `AWS_REGION` and `EC2_INSTANCE_ID` repository variables. Secret values and private keys must not be committed to this repository.

## Manual rollback

The `Roll back task tracker` workflow is started manually from **GitHub → Actions → Roll back task tracker → Run workflow** on the `main` branch. After each successful deployment, the EC2 script records the prior image in `/var/lib/task-tracker/previous-image`. The rollback workflow restores that image, checks health, and continues mounting the same `task-tracker-data` volume. It updates the saved rollback target so another run can switch back to the image that was active before rollback.

## Run locally

Requires Python 3.11 or newer.

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements-dev.txt
.\.venv\Scripts\python.exe -m flask --app app run --debug
```

Open <http://127.0.0.1:5000>. The local database is created at `instance/tasks.sqlite3`. Calling the venv's Python executable directly avoids needing to enable PowerShell script activation.

## Run automated tests

```powershell
.\.venv\Scripts\python.exe -m pytest
```

The tests use Flask's test client and a temporary SQLite database. They cover the health endpoint, task creation and listing, input validation, completion, deletion, and missing tasks.

## Run with Docker Compose

With a working Docker Engine:

```powershell
docker compose up --build -d
docker compose ps
```

Open <http://localhost:8000>. Compose stores data in the named `task-data` volume. `docker compose down` keeps the volume; `docker compose down --volumes` deletes it and the saved tasks.

The image runs Gunicorn as a non-root user and defines a Docker health check for `/healthz`.

## AWS access used by the deployment

- GitHub deploy role: `task-tracker-github-deploy`, trusted only for this repository's `main` branch using immutable repository IDs.
- EC2 role: `portfolio-docker-ssm-role`, with Systems Manager permissions and read-only ECR pull access.
- ECR repository: private `task-tracker-cicd` in `eu-north-1`.
- EC2 Security Group: TCP port 8000 permits browser access; SSH remains restricted to the administrator's IP.

## Evidence for assessment

Capture or save these from GitHub Actions and the browser:

| Evidence | What it demonstrates |
|---|---|
| Successful CI/CD run | Tests, image publish, and EC2 deployment all pass |
| Failed-test run | The test job fails and image publishing/deployment are skipped |
| Live app after a push | The changed intro is visible on the deployed app |
| Persistence check | The same saved task remains after deployment/replacement |
| Rollback run and live app | The prior intro returns and the task remains after rollback |

## Project explanation

The project automates delivery of a small web application. Automated tests gate image creation and deployment, private ECR stores versioned Docker images, SQLite data persists in a Docker volume, and health checks plus rollback provide a recovery path.
