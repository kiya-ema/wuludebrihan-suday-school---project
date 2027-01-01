"""activate_license behaviour, concurrency and the two-phone transfer flow."""
import threading

import psycopg
import pytest

from conftest import dsn


def activate(conn, code, device, ip=None):
    return conn.execute("select public.activate_license(%s, %s, %s)", (code, device, ip)).fetchone()[0]


def test_invalid_code(db, new_device):
    assert activate(db, "WB-NOPE-NOPE", new_device())["status"] == "invalid_code"


def test_invalid_device_id_rejected(db, paid_code):
    assert activate(db, paid_code(), "short")["status"] == "invalid_device"


def test_unpaid_then_paid_via_chapa_order(db, new_device):
    device = new_device()
    order = db.execute("select public.create_license_order('0911223344', %s)", (device,)).fetchone()[0]
    assert order["currency"] == "ETB"
    assert order["tx_ref"].startswith("wb-")
    assert activate(db, order["activation_code"], device)["status"] == "unpaid"

    paid = db.execute(
        "select public.mark_license_paid(%s, %s, 'chapa-ref')", (order["tx_ref"], order["amount"])
    ).fetchone()[0]
    assert paid == {"status": "paid", "activation_code": order["activation_code"]}
    again = db.execute(
        "select public.mark_license_paid(%s, %s, 'chapa-ref')", (order["tx_ref"], order["amount"])
    ).fetchone()[0]
    assert again["status"] == "already_paid"

    # Activation works with either the activation code or the tx_ref.
    result = activate(db, order["tx_ref"], device)
    assert result["status"] == "bound"
    assert result["license_id"]


def test_mark_paid_rejects_underpayment(db, new_device):
    order = db.execute("select public.create_license_order('0911223344', %s)", (new_device(),)).fetchone()[0]
    result = db.execute("select public.mark_license_paid(%s, 1, 'x')", (order["tx_ref"],)).fetchone()[0]
    assert result["status"] == "amount_mismatch"


def test_create_order_validates_input(db, new_device):
    with pytest.raises(psycopg.errors.InvalidParameterValue):
        db.execute("select public.create_license_order('not-a-phone', %s)", (new_device(),))


def test_create_order_limits_pending_orders_per_device(db, new_device):
    device = new_device()
    for _ in range(5):
        db.execute("select public.create_license_order('0911223344', %s)", (device,))
    with pytest.raises(psycopg.errors.ProgramLimitExceeded):
        db.execute("select public.create_license_order('0911223344', %s)", (device,))


def test_bound_already_bound_and_mismatch(db, paid_code, new_device):
    code, phone_a, phone_b = paid_code(), new_device(), new_device()
    assert activate(db, code, phone_a)["status"] == "bound"
    assert activate(db, code.lower(), phone_a)["status"] == "already_bound"
    assert activate(db, code, phone_b)["status"] == "device_mismatch"


def test_revoked(db, paid_code, new_device):
    code, device = paid_code(), new_device()
    assert activate(db, code, device)["status"] == "bound"
    db.execute("select public.admin_revoke_license(%s, 'refund')", (code,))
    assert activate(db, code, device)["status"] == "revoked"


def test_rate_limit_on_repeated_invalid_codes(db, new_device):
    device = new_device()
    for i in range(20):
        assert activate(db, f"WB-BAD0-{i:04d}", device)["status"] == "invalid_code"
    assert activate(db, "WB-BAD0-9999", device)["status"] == "rate_limited"


def test_rate_limit_by_ip(db, new_device):
    for i in range(20):
        activate(db, f"WB-BAD1-{i:04d}", new_device(), "10.0.0.9")
    assert activate(db, "WB-BAD1-9999", new_device(), "10.0.0.9")["status"] == "rate_limited"


def _race(database, code, devices):
    barrier = threading.Barrier(len(devices))
    results = [None] * len(devices)

    def worker(index, device):
        with psycopg.connect(dsn(database), autocommit=True) as conn:
            barrier.wait()
            results[index] = activate(conn, code, device)["status"]

    threads = [threading.Thread(target=worker, args=(i, d)) for i, d in enumerate(devices)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    return results


def test_concurrent_activation_binds_exactly_one_device(database, paid_code, new_device):
    code = paid_code()
    devices = [new_device() for _ in range(12)]
    results = _race(database, code, devices)
    assert results.count("bound") == 1
    assert results.count("device_mismatch") == 11

    winner = devices[results.index("bound")]
    with psycopg.connect(dsn(database), autocommit=True) as conn:
        stored = conn.execute(
            "select device_id from public.app_licenses where phone_or_code = %s", (code,)
        ).fetchone()[0]
    assert stored == winner


def test_concurrent_activation_same_device_is_idempotent(database, paid_code, new_device):
    device = new_device()
    results = _race(database, paid_code(), [device] * 8)
    assert results.count("bound") == 1
    assert results.count("already_bound") == 7


def test_two_phone_transfer_flow(db, new_device):
    """Phone A pays + unlocks, Phone B is refused, admin resets, Phone B unlocks."""
    phone_a, phone_b = new_device(), new_device()
    order = db.execute("select public.create_license_order('0911223344', %s)", (phone_a,)).fetchone()[0]
    code = order["activation_code"]
    db.execute("select public.mark_license_paid(%s, %s, 'ref')", (order["tx_ref"], order["amount"]))

    assert activate(db, code, phone_a)["status"] == "bound"
    assert activate(db, code, phone_b)["status"] == "device_mismatch"

    assert db.execute("select public.request_device_reset(%s, %s, 'new phone')", (code, phone_b)).fetchone()[0] == "requested"
    assert db.execute("select public.request_device_reset(%s, %s, 'again')", (code, phone_b)).fetchone()[0] == "already_requested"
    request_id = db.execute(
        "select r.id from public.device_reset_requests r join public.app_licenses l on l.id = r.license_id "
        "where l.phone_or_code = %s and r.status = 'pending'",
        (code,),
    ).fetchone()[0]
    assert db.execute("select public.admin_resolve_reset_request(%s, true)", (request_id,)).fetchone()[0] == "approved"

    assert activate(db, code, phone_b)["status"] == "bound"
    assert activate(db, code, phone_a)["status"] == "device_mismatch"

    audit = db.execute(
        "select details->>'previous_device_id' from public.admin_audit a "
        "join public.app_licenses l on l.id = a.license_id where l.phone_or_code = %s and action = 'reset_device'",
        (code,),
    ).fetchone()[0]
    assert audit == phone_a


def test_admin_reset_device_directly(db, paid_code, new_device):
    code, phone_a, phone_b = paid_code(), new_device(), new_device()
    activate(db, code, phone_a)
    assert db.execute("select public.admin_reset_device(%s, 'lost phone')", (code,)).fetchone()[0] == "reset"
    assert activate(db, code, phone_b)["status"] == "bound"


def test_license_status_for_reverification(db, paid_code, new_device):
    code, device = paid_code(), new_device()
    license_id = activate(db, code, device)["license_id"]
    status = lambda dev: db.execute("select public.license_status(%s, %s)", (license_id, dev)).fetchone()[0]
    assert status(device) == "already_bound"
    assert status(new_device()) == "device_mismatch"
    db.execute("select public.admin_revoke_license(%s)", (code,))
    assert status(device) == "revoked"
