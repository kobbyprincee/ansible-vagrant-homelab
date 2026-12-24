"""Homelab guestbook: a small Flask app backed by PostgreSQL over TLS."""

import json
import os
from contextlib import closing

import psycopg2
from psycopg2.extras import RealDictCursor
from flask import Flask, Response, redirect, render_template, request, url_for

CONFIG_PATH = os.environ.get("APP_CONFIG", "/etc/webapp/config.json")

with open(CONFIG_PATH, encoding="utf-8") as config_file:
    CONFIG = json.load(config_file)

MAX_NAME_LENGTH = 80
MAX_MESSAGE_LENGTH = 1000

app = Flask(__name__)


def connect():
    """Open a TLS-verified connection to PostgreSQL."""
    return psycopg2.connect(
        host=CONFIG["db_host"],
        port=CONFIG["db_port"],
        dbname=CONFIG["db_name"],
        user=CONFIG["db_user"],
        password=CONFIG["db_password"],
        sslmode=CONFIG.get("sslmode", "verify-full"),
        sslrootcert=CONFIG.get("sslrootcert"),
        connect_timeout=5,
    )


def fetch_entries():
    with closing(connect()) as conn:
        with conn, conn.cursor(cursor_factory=RealDictCursor) as cur:
            cur.execute(
                """
                SELECT id, name, message, written_by,
                       to_char(created_at AT TIME ZONE 'UTC',
                               'YYYY-MM-DD HH24:MI:SS') || ' UTC' AS created_at
                FROM guestbook_entries
                ORDER BY created_at DESC, id DESC
                LIMIT 50
                """
            )
            return cur.fetchall()


def render_index(error=None, status=200):
    try:
        entries = fetch_entries()
        load_error = None
    except psycopg2.Error:
        app.logger.exception("Could not read guestbook entries")
        entries = []
        load_error = "The database is unavailable right now."
        if status == 200:
            status = 503
    return (
        render_template(
            "index.html",
            entries=entries,
            node_name=CONFIG["node_name"],
            error=error or load_error,
        ),
        status,
    )


@app.get("/")
def index():
    return render_index()


@app.post("/entries")
def add_entry():
    name = (request.form.get("name") or "").strip()
    message = (request.form.get("message") or "").strip()

    error = None
    if not name or not message:
        error = "Name and message are both required."
    elif len(name) > MAX_NAME_LENGTH:
        error = f"Name must be at most {MAX_NAME_LENGTH} characters."
    elif len(message) > MAX_MESSAGE_LENGTH:
        error = f"Message must be at most {MAX_MESSAGE_LENGTH} characters."

    if error:
        return render_index(error=error, status=400)

    try:
        with closing(connect()) as conn:
            with conn, conn.cursor() as cur:
                cur.execute(
                    "INSERT INTO guestbook_entries (name, message, written_by) "
                    "VALUES (%s, %s, %s)",
                    (name, message, CONFIG["node_name"]),
                )
    except psycopg2.Error:
        app.logger.exception("Could not save guestbook entry")
        return render_index(
            error="The database is unavailable right now.", status=503
        )

    return redirect(url_for("index"), code=303)


@app.get("/healthz")
def healthz():
    try:
        with closing(connect()) as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
                cur.fetchone()
    except psycopg2.Error:
        app.logger.exception("Health check failed")
        return Response("unavailable\n", status=503, mimetype="text/plain")
    return Response("ok\n", status=200, mimetype="text/plain")
