"""A small Task Tracker web application backed by SQLite."""

import os
import sqlite3
from pathlib import Path

from flask import Flask, jsonify, render_template, request


app = Flask(__name__)
app.config["DATABASE_PATH"] = Path(
    os.environ.get("DATABASE_PATH", "instance/tasks.sqlite3")
)


def get_db():
    database_path = Path(app.config["DATABASE_PATH"])
    database_path.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(database_path)
    connection.row_factory = sqlite3.Row
    return connection


def init_db():
    with get_db() as connection:
        connection.execute(
            """CREATE TABLE IF NOT EXISTS tasks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 200),
                completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN (0, 1)),
                created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )"""
        )


@app.get("/")
def home():
    return render_template("index.html")


@app.get("/healthz")
def healthz():
    try:
        with get_db() as connection:
            connection.execute("SELECT 1").fetchone()
        return jsonify(status="ok"), 200
    except sqlite3.Error:
        app.logger.exception("Health check could not query SQLite")
        return jsonify(status="error"), 503


@app.get("/api/tasks")
def list_tasks():
    with get_db() as connection:
        rows = connection.execute(
            "SELECT id, title, completed, created_at FROM tasks ORDER BY id DESC"
        ).fetchall()
    return jsonify([dict(row) | {"completed": bool(row["completed"])} for row in rows])


@app.post("/api/tasks")
def create_task():
    payload = request.get_json(silent=True) or {}
    title = payload.get("title", "")
    if not isinstance(title, str) or not title.strip():
        return jsonify(error="Task title is required."), 400
    title = title.strip()
    if len(title) > 200:
        return jsonify(error="Task title must be 200 characters or fewer."), 400

    with get_db() as connection:
        cursor = connection.execute("INSERT INTO tasks (title) VALUES (?)", (title,))
        row = connection.execute(
            "SELECT id, title, completed, created_at FROM tasks WHERE id = ?",
            (cursor.lastrowid,),
        ).fetchone()
    task = dict(row)
    task["completed"] = bool(task["completed"])
    return jsonify(task), 201


@app.patch("/api/tasks/<int:task_id>")
def update_task(task_id):
    payload = request.get_json(silent=True) or {}
    completed = payload.get("completed")
    if not isinstance(completed, bool):
        return jsonify(error="A boolean 'completed' value is required."), 400

    with get_db() as connection:
        cursor = connection.execute(
            "UPDATE tasks SET completed = ? WHERE id = ?", (int(completed), task_id)
        )
        if cursor.rowcount == 0:
            return jsonify(error="Task not found."), 404
        row = connection.execute(
            "SELECT id, title, completed, created_at FROM tasks WHERE id = ?",
            (task_id,),
        ).fetchone()
    task = dict(row)
    task["completed"] = bool(task["completed"])
    return jsonify(task)


@app.delete("/api/tasks/<int:task_id>")
def delete_task(task_id):
    with get_db() as connection:
        cursor = connection.execute("DELETE FROM tasks WHERE id = ?", (task_id,))
    if cursor.rowcount == 0:
        return jsonify(error="Task not found."), 404
    return "", 204


init_db()
