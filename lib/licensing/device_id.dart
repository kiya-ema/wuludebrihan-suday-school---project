import 'dart:convert';

import 'package:android_id/android_id.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import 'key_value_store.dart';

/// App-scoped device identifier used for the 1-device license lock.
///
/// Derived from Android's SSAID (which Android 8+ scopes per app-signing key
/// and per user, and which survives reinstalls), hashed so the raw value never
/// leaves the phone. Falls back to a random UUID. Cached in secure storage.
class DeviceIdService {
  DeviceIdService(this._store, {Future<String?> Function()? androidId, String Function()? randomId})
      : _androidId = androidId ?? (() => const AndroidId().getId()),
        _randomId = randomId ?? (() => const Uuid().v4().replaceAll('-', ''));

  static const storageKey = 'wb.device_id';

  final KeyValueStore _store;
  final Future<String?> Function() _androidId;
  final String Function() _randomId;
  String? _cached;

  Future<String> get() async {
    if (_cached != null) return _cached!;
    final stored = await _store.read(storageKey);
    if (stored != null && stored.length >= 16) return _cached = stored;

    String? ssaid;
    try {
      ssaid = await _androidId();
    } on Object {
      ssaid = null;
    }
    final id = (ssaid != null && ssaid.isNotEmpty)
        ? 'a-${sha256.convert(utf8.encode('wuludebrihan:$ssaid')).toString().substring(0, 40)}'
        : 'r-${_randomId()}';
    await _store.write(storageKey, id);
    return _cached = id;
  }
}
