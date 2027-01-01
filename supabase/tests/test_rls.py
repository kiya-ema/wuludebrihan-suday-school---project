"""Row level security and function grants, exercised through the PostgREST roles."""
import uuid

import psycopg
import pytest


def test_anon_cannot_read_licenses(connect_as, paid_code):
    paid_code()
    anon = connect_as("anon")
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("select * from public.app_licenses")


def test_anon_cannot_call_activate_or_mark_paid(connect_as):
    anon = connect_as("anon")
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("select public.activate_license('x', 'y')")
    anon2 = connect_as("anon")
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon2.execute("select public.mark_license_paid('x', 1, 'y')")


def test_authenticated_non_admin_cannot_read_or_administer(connect_as, paid_code):
    code = paid_code()
    user = connect_as("authenticated", uuid.uuid4())
    assert user.execute("select count(*) from public.app_licenses").fetchone()[0] == 0
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        user.execute("select public.admin_mark_paid(%s)", (code,))
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        user.execute("select public.admin_create_manual_code()")


def test_admin_can_administer(db, connect_as, paid_code):
    admin_id = uuid.uuid4()
    db.execute("insert into auth.users (id, email) values (%s, 'admin@example.org')", (admin_id,))
    db.execute("insert into public.admin_users (user_id) values (%s)", (admin_id,))
    admin = connect_as("authenticated", admin_id)
    code = admin.execute("select public.admin_create_manual_code('0911', 150, 'office receipt')").fetchone()[0][
        "activation_code"
    ]
    assert admin.execute("select count(*) from public.app_licenses where phone_or_code = %s", (code,)).fetchone()[0] == 1
    assert admin.execute("select public.admin_revoke_license(%s)", (code,)).fetchone()[0] == "revoked"
    assert admin.execute("select public.admin_mark_paid(%s)", (code,)).fetchone()[0] == "paid"
    admin.execute("insert into public.notices (title, body, is_published) values ('ማስታወቂያ', 'ሰላም', true)")


def test_service_role_can_activate(connect_as, paid_code):
    service = connect_as("service_role")
    result = service.execute(
        "select public.activate_license(%s, %s)", (paid_code(), "dev-" + uuid.uuid4().hex)
    ).fetchone()[0]
    assert result["status"] == "bound"


def test_question_submission_is_moderated(db, connect_as):
    anon = connect_as("anon")
    anon.execute("insert into public.questions (question, asker_name) values ('ጾም ለምን እንጾማለን?', 'ዮሐንስ')")
    # Not visible until approved.
    assert anon.execute("select count(*) from public.questions").fetchone()[0] == 0
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("insert into public.questions (question, status) values ('fake approved?', 'approved')")
    db.execute("update public.questions set status = 'approved', answer = 'መልስ' where asker_name = 'ዮሐንስ'")
    assert anon.execute("select count(*) from public.questions").fetchone()[0] == 1
    assert anon.execute("select question, answer from public.questions").fetchone()[1] == "መልስ"
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("select asker_name from public.questions")


def test_anon_reads_only_published_content(db, connect_as):
    db.execute("insert into public.notices (title, body, is_published) values ('draft', 'x', false), ('live', 'y', true)")
    anon = connect_as("anon")
    titles = {r[0] for r in anon.execute("select title from public.notices").fetchall()}
    assert "live" in titles and "draft" not in titles
    keys = {r[0] for r in anon.execute("select key from public.app_settings").fetchall()}
    assert "price_etb" in keys and "offline_grace_days" not in keys
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("update public.notices set title = 'hacked'")


def test_anon_can_request_device_reset(db, connect_as, paid_code):
    code = paid_code()
    db.execute("select public.activate_license(%s, %s)", (code, "dev-" + uuid.uuid4().hex))
    anon = connect_as("anon")
    assert anon.execute(
        "select public.request_device_reset(%s, %s, 'upgrade')", (code, "dev-" + uuid.uuid4().hex)
    ).fetchone()[0] == "requested"
    with pytest.raises(psycopg.errors.InsufficientPrivilege):
        anon.execute("select * from public.device_reset_requests")
