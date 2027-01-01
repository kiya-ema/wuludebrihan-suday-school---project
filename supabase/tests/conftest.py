"""Shared fixtures: build a throw-away database from the migrations."""
import os
import pathlib
import uuid

import psycopg
import pytest

ROOT = pathlib.Path(__file__).resolve().parents[1]
MIGRATIONS = sorted((ROOT / "migrations").glob("*.sql"))
BOOTSTRAP = ROOT / "tests" / "bootstrap_plain_postgres.sql"

HOST = os.environ.get("PGHOST", "localhost")
PORT = os.environ.get("PGPORT", "5432")
USER = os.environ.get("PGUSER", "postgres")
PASSWORD = os.environ.get("PGPASSWORD", "postgres")


def dsn(dbname, user=USER, password=PASSWORD):
    return f"host={HOST} port={PORT} dbname={dbname} user={user} password={password}"


@pytest.fixture(scope="session")
def database():
    name = f"wb_test_{uuid.uuid4().hex[:8]}"
    with psycopg.connect(dsn("postgres"), autocommit=True) as admin:
        admin.execute(f'create database "{name}"')
    with psycopg.connect(dsn(name), autocommit=True) as conn:
        conn.execute(BOOTSTRAP.read_text())
        for migration in MIGRATIONS:
            conn.execute(migration.read_text())
        # Migrations must be idempotent (re-runnable from the SQL Editor).
        for migration in MIGRATIONS:
            conn.execute(migration.read_text())
    yield name
    with psycopg.connect(dsn("postgres"), autocommit=True) as admin:
        admin.execute(f'drop database "{name}" with (force)')


@pytest.fixture
def db(database):
    """Superuser connection (equivalent to the Supabase SQL Editor)."""
    with psycopg.connect(dsn(database), autocommit=True) as conn:
        yield conn


@pytest.fixture
def connect_as(database):
    """Connect the way PostgREST does: as `authenticator`, then switch role."""
    opened = []

    def _connect(role, sub=None):
        conn = psycopg.connect(dsn(database, "authenticator", "authenticator"), autocommit=True)
        claims = {"role": role}
        if sub:
            claims["sub"] = str(sub)
        import json

        conn.execute("select set_config('request.jwt.claims', %s, false)", (json.dumps(claims),))
        conn.execute(f"set role {role}")
        opened.append(conn)
        return conn

    yield _connect
    for conn in opened:
        conn.close()


@pytest.fixture
def new_device():
    return lambda: "dev-" + uuid.uuid4().hex


@pytest.fixture
def paid_code(db):
    def _make():
        return db.execute("select public.admin_create_manual_code('0911000000', 150, 'test')").fetchone()[0][
            "activation_code"
        ]

    return _make
