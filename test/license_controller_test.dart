import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wuludebrihan/licensing/device_id.dart';
import 'package:wuludebrihan/licensing/key_value_store.dart';
import 'package:wuludebrihan/licensing/license_api.dart';
import 'package:wuludebrihan/licensing/license_controller.dart';
import 'package:wuludebrihan/licensing/receipt.dart';

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

/// In-memory stand-in for the Supabase backend (mirrors activate_license).
class FakeBackend implements LicenseApi {
  FakeBackend(this.keyPair, this.clock);

  final SimpleKeyPair keyPair;
  final DateTime Function() clock;
  final Map<String, ({String status, String? device})> licenses = {};
  bool offline = false;
  int reverifyCalls = 0;

  Future<String> _sign(String deviceId) async {
    final iat = clock().millisecondsSinceEpoch ~/ 1000;
    final body = _b64(utf8.encode(jsonEncode({'v': 1, 'lid': 'lic-1', 'did': deviceId, 'st': 'paid', 'iat': iat, 'exp': iat + 7 * 86400})));
    final sig = await Ed25519().sign(utf8.encode(body), keyPair: keyPair);
    return '$body.${_b64(sig.bytes)}';
  }

  @override
  Future<ActivationResult> activate({required String code, required String deviceId}) async {
    if (offline) throw const LicenseApiException('network', offline: true);
    final l = licenses[code];
    if (l == null) return const ActivationResult('invalid_code');
    if (l.status == 'revoked') return const ActivationResult('revoked');
    if (l.status != 'paid') return const ActivationResult('unpaid');
    if (l.device == null) {
      licenses[code] = (status: 'paid', device: deviceId);
      return ActivationResult('bound', licenseId: 'lic-1', receipt: await _sign(deviceId));
    }
    if (l.device == deviceId) return ActivationResult('already_bound', licenseId: 'lic-1', receipt: await _sign(deviceId));
    return const ActivationResult('device_mismatch');
  }

  @override
  Future<ActivationResult> reverify({required String licenseId, required String deviceId}) async {
    reverifyCalls++;
    if (offline) throw const LicenseApiException('network', offline: true);
    final l = licenses.values.first;
    if (l.status == 'revoked') return const ActivationResult('revoked');
    if (l.device != deviceId) return const ActivationResult('device_mismatch');
    return ActivationResult('already_bound', licenseId: 'lic-1', receipt: await _sign(deviceId));
  }

  @override
  Future<OrderInfo> createOrder({required String phone, required String deviceId}) async {
    licenses['WB-AAAA-BBBB'] = (status: 'pending', device: null);
    return const OrderInfo(txRef: 'wb-000000000000000000000001', activationCode: 'WB-AAAA-BBBB', amount: 150, currency: 'ETB');
  }

  @override
  Future<String> verifyPayment(String txRef) async {
    final l = licenses['WB-AAAA-BBBB'];
    return l?.status == 'paid' ? 'paid' : 'not_paid';
  }

  @override
  Future<String> requestDeviceReset({required String code, required String deviceId, String? reason}) async => 'requested';
}

void main() {
  late DateTime now;
  late SimpleKeyPair keys;
  late String publicKey;

  setUp(() async {
    now = DateTime(2027, 1, 1, 9);
    keys = await Ed25519().newKeyPair();
    publicKey = base64.encode((await keys.extractPublicKey()).bytes);
  });

  LicenseController phone(FakeBackend backend, MemoryKeyValueStore store, String androidId, {bool disableLock = false}) =>
      LicenseController(
        store: store,
        deviceIds: DeviceIdService(store, androidId: () async => androidId),
        api: backend,
        verifier: ReceiptVerifier(publicKey),
        trialSeconds: 60,
        disableLock: disableLock,
        clock: () => now,
      );

  test('trial runs for 60 seconds then locks', () async {
    final c = phone(FakeBackend(keys, () => now), MemoryKeyValueStore(), 'phone-a');
    await c.init();
    expect(c.state, LicenseState.trial);
    expect(c.trialRemaining, const Duration(seconds: 60));
    now = now.add(const Duration(seconds: 59));
    c.refresh();
    expect(c.state, LicenseState.trial);
    now = now.add(const Duration(seconds: 2));
    c.refresh();
    expect(c.state, LicenseState.locked);
    c.dispose();
  });

  test('trial start survives restarts', () async {
    final store = MemoryKeyValueStore();
    final backend = FakeBackend(keys, () => now);
    final first = phone(backend, store, 'phone-a');
    await first.init();
    first.dispose();
    now = now.add(const Duration(minutes: 5));
    final second = phone(backend, store, 'phone-a');
    await second.init();
    expect(second.state, LicenseState.locked);
    second.dispose();
  });

  test('moving the clock backwards does not extend the trial', () async {
    final store = MemoryKeyValueStore();
    final backend = FakeBackend(keys, () => now);
    final c = phone(backend, store, 'phone-a');
    await c.init();
    now = now.add(const Duration(minutes: 10));
    c.refresh();
    c.dispose();
    now = now.subtract(const Duration(hours: 1));
    final again = phone(backend, store, 'phone-a');
    await again.init();
    expect(again.clockTampered, isTrue);
    expect(again.state, LicenseState.locked);
    again.dispose();
  });

  test('two-phone flow: pay on A, mismatch on B, reset, transfer to B', () async {
    final backend = FakeBackend(keys, () => now);
    final storeA = MemoryKeyValueStore();
    final a = phone(backend, storeA, 'phone-a');
    await a.init();
    now = now.add(const Duration(seconds: 61));
    a.refresh();
    expect(a.isLocked, isTrue);

    final order = await a.createOrder('0911223344');
    expect(await a.completeOrder(order), 'not_paid');
    backend.licenses[order.activationCode] = (status: 'paid', device: null); // Chapa webhook
    expect(await a.completeOrder(order), 'bound');
    expect(a.state, LicenseState.licensed);
    expect(await storeA.read(LicenseController.kPendingOrder), isNull);

    final b = phone(backend, MemoryKeyValueStore(), 'phone-b');
    await b.init();
    now = now.add(const Duration(seconds: 61));
    b.refresh();
    expect(await b.activate(order.activationCode), 'device_mismatch');
    expect(b.isLocked, isTrue);
    expect(await b.requestDeviceReset(order.activationCode), 'requested');

    backend.licenses[order.activationCode] = (status: 'paid', device: null); // admin reset
    expect(await b.activate(order.activationCode), 'bound');
    expect(b.state, LicenseState.licensed);

    // Phone A loses its license on the next online re-verification.
    expect(await a.reverify(), 'device_mismatch');
    expect(a.isLocked, isTrue);
    a.dispose();
    b.dispose();
  });

  test('licensed device works offline until the receipt expires', () async {
    final backend = FakeBackend(keys, () => now);
    backend.licenses['WB-CODE-0001'] = (status: 'paid', device: null);
    final store = MemoryKeyValueStore();
    final c = phone(backend, store, 'phone-a');
    await c.init();
    expect(await c.activate('WB-CODE-0001'), 'bound');
    c.dispose();

    backend.offline = true;
    now = now.add(const Duration(days: 6));
    final offline = phone(backend, store, 'phone-a');
    await offline.init();
    expect(offline.state, LicenseState.licensed);
    offline.dispose();

    now = now.add(const Duration(days: 2));
    final expired = phone(backend, store, 'phone-a');
    await expired.init();
    expect(expired.state, LicenseState.locked);

    backend.offline = false;
    expect(await expired.reverify(), 'already_bound');
    expect(expired.state, LicenseState.licensed);
    expired.dispose();
  });

  test('revocation locks a licensed device', () async {
    final backend = FakeBackend(keys, () => now);
    backend.licenses['WB-CODE-0002'] = (status: 'paid', device: null);
    final c = phone(backend, MemoryKeyValueStore(), 'phone-a');
    await c.init();
    await c.activate('WB-CODE-0002');
    now = now.add(const Duration(minutes: 5));
    backend.licenses['WB-CODE-0002'] = (status: 'revoked', device: c.deviceId);
    expect(await c.reverify(), 'revoked');
    expect(c.isLocked, isTrue);
    c.dispose();
  });

  test('receipts for another device are ignored', () async {
    final backend = FakeBackend(keys, () => now);
    backend.licenses['WB-CODE-0003'] = (status: 'paid', device: null);
    final store = MemoryKeyValueStore();
    final a = phone(backend, store, 'phone-a');
    await a.init();
    await a.activate('WB-CODE-0003');
    a.dispose();
    // Copy phone A's secure storage to phone B (e.g. a cloned backup).
    final cloned = MemoryKeyValueStore()..values.addAll(store.values);
    cloned.values.remove(DeviceIdService.storageKey);
    now = now.add(const Duration(minutes: 2));
    backend.offline = true;
    final b = phone(backend, cloned, 'phone-b');
    await b.init();
    expect(b.isLicensed, isFalse);
    b.dispose();
  });

  test('QA flag disables the lock', () async {
    final c = phone(FakeBackend(keys, () => now), MemoryKeyValueStore(), 'phone-a', disableLock: true);
    await c.init();
    now = now.add(const Duration(days: 1));
    c.refresh();
    expect(c.state, LicenseState.qaUnlocked);
    expect(c.isLocked, isFalse);
    c.dispose();
  });

  test('device id is stable, hashed and cached', () async {
    final store = MemoryKeyValueStore();
    final id1 = await DeviceIdService(store, androidId: () async => 'abc').get();
    final id2 = await DeviceIdService(MemoryKeyValueStore(), androidId: () async => 'abc').get();
    expect(id1, id2);
    expect(id1, startsWith('a-'));
    expect(id1.contains('abc'), isFalse);
    final fallback = await DeviceIdService(MemoryKeyValueStore(), androidId: () async => null, randomId: () => 'f' * 32).get();
    expect(fallback, 'r-${'f' * 32}');
    expect(await DeviceIdService(store, androidId: () async => 'other').get(), id1);
  });
}
