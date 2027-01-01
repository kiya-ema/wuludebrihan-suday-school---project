import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'device_id.dart';
import 'key_value_store.dart';
import 'license_api.dart';
import 'receipt.dart';

enum LicenseState { loading, trial, licensed, locked, qaUnlocked }

/// Trial timer + 1-device license state machine.
///
/// * The trial starts on first launch and lasts [trialSeconds].
/// * A paid license is proven by a server-signed receipt bound to this
///   device's id; it works offline until it expires and is refreshed online
///   every [reverifyInterval].
/// * Moving the clock backwards (to stretch the trial or an expired receipt)
///   locks the app until it can re-verify online.
class LicenseController extends ChangeNotifier {
  LicenseController({
    required this._store,
    required this._deviceIds,
    required this._api,
    required this._verifier,
    required this.trialSeconds,
    this.disableLock = false,
    this.resetTrialOnLaunch = false,
    this.reverifyInterval = const Duration(hours: 12),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const kTrialStart = 'wb.trial_started_at';
  static const kLastSeen = 'wb.last_seen_at';
  static const kReceipt = 'wb.license_receipt';
  static const kCode = 'wb.license_code';
  static const kLicenseId = 'wb.license_id';
  static const kLastVerified = 'wb.last_verified_at';
  static const kPendingOrder = 'wb.pending_order';

  static const _clockSkewTolerance = Duration(minutes: 5);

  final KeyValueStore _store;
  final DeviceIdService _deviceIds;
  final LicenseApi _api;
  final ReceiptVerifier _verifier;
  final DateTime Function() _clock;
  final int trialSeconds;
  final bool disableLock;
  final bool resetTrialOnLaunch;
  final Duration reverifyInterval;

  LicenseState _state = LicenseState.loading;
  String _deviceId = '';
  DateTime? _trialStart;
  DateTime? _lastSeen;
  LicenseReceipt? _receipt;
  String? _code;
  bool _clockTampered = false;
  Timer? _ticker;
  bool _reverifying = false;
  DateTime? _lastReverifyAttempt;

  LicenseState get state => _state;
  bool get isLocked => _state == LicenseState.locked;
  bool get isLicensed => _state == LicenseState.licensed;
  String get deviceId => _deviceId;
  String? get activationCode => _code;
  LicenseReceipt? get receipt => _receipt;
  bool get clockTampered => _clockTampered;
  bool get canVerifyReceipts => _verifier.isConfigured;

  Duration get trialRemaining {
    final start = _trialStart;
    if (start == null) return Duration.zero;
    final left = start.add(Duration(seconds: trialSeconds)).difference(_clock());
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> init() async {
    _deviceId = await _deviceIds.get();
    final now = _clock();

    if (resetTrialOnLaunch) {
      await _store.delete(kTrialStart);
      await _store.delete(kLastSeen);
    }

    final storedStart = _parseTime(await _store.read(kTrialStart));
    if (storedStart == null) {
      _trialStart = now;
      await _store.write(kTrialStart, now.millisecondsSinceEpoch.toString());
    } else {
      _trialStart = storedStart;
    }

    _lastSeen = _parseTime(await _store.read(kLastSeen));
    _clockTampered = _lastSeen != null && now.isBefore(_lastSeen!.subtract(_clockSkewTolerance)) ||
        now.isBefore(_trialStart!.subtract(_clockSkewTolerance));

    _code = await _store.read(kCode);
    final token = await _store.read(kReceipt);
    if (token != null) _receipt = await _verifier.verify(token);

    _evaluate();
    unawaited(_maybeReverify());
  }

  static DateTime? _parseTime(String? raw) {
    final ms = int.tryParse(raw ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  void _evaluate() {
    final now = _clock();
    final previous = _state;
    if (disableLock) {
      _state = LicenseState.qaUnlocked;
    } else if (!_clockTampered && _receipt != null && _receipt!.isValidFor(_deviceId, now)) {
      _state = LicenseState.licensed;
    } else if (!_clockTampered && trialRemaining > Duration.zero) {
      _state = LicenseState.trial;
    } else {
      _state = LicenseState.locked;
    }
    _syncTicker();
    _recordLastSeen(now);
    if (previous != _state || _state == LicenseState.trial) notifyListeners();
  }

  void _syncTicker() {
    final needsTicker = _state == LicenseState.trial || _state == LicenseState.licensed;
    if (needsTicker && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        _evaluate();
        _maybeReverifyWhileRunning();
      });
    } else if (!needsTicker) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  /// Keeps long-running sessions online-verified so the receipt is renewed
  /// before it expires (at most one attempt per hour).
  void _maybeReverifyWhileRunning() {
    if (_state != LicenseState.licensed) return;
    final now = _clock();
    final last = _lastReverifyAttempt;
    if (last != null && now.difference(last).abs() < const Duration(hours: 1)) return;
    _lastReverifyAttempt = now;
    unawaited(_maybeReverify());
  }

  void _recordLastSeen(DateTime now) {
    if (_lastSeen == null || now.difference(_lastSeen!) >= const Duration(seconds: 30)) {
      _lastSeen = now;
      unawaited(_store.write(kLastSeen, now.millisecondsSinceEpoch.toString()));
    }
  }

  /// Re-evaluates immediately (call on app resume).
  void refresh() {
    _evaluate();
    unawaited(_maybeReverify());
  }

  Future<void> _maybeReverify() async {
    final licenseId = await _store.read(kLicenseId);
    if (licenseId == null) return;
    final last = _parseTime(await _store.read(kLastVerified));
    final now = _clock();
    final receiptExpiringSoon =
        _receipt == null || _receipt!.expiresAt.difference(now) < const Duration(days: 2);
    final due = last == null || now.difference(last) >= reverifyInterval || _clockTampered;
    if (due || receiptExpiringSoon || isLocked) await reverify();
  }

  /// Online license check. Network failures keep the current (offline) state.
  Future<String?> reverify() async {
    if (_reverifying) return null;
    final licenseId = await _store.read(kLicenseId);
    if (licenseId == null) return null;
    _reverifying = true;
    try {
      final result = await _api.reverify(licenseId: licenseId, deviceId: _deviceId);
      await _applyServerResult(result);
      return result.status;
    } on LicenseApiException {
      return null;
    } finally {
      _reverifying = false;
    }
  }

  /// Activates with an activation code, phone number or Chapa tx_ref.
  /// Returns the server status (bound, already_bound, device_mismatch, …) or
  /// a client-side status: not_configured, network, invalid_receipt.
  Future<String> activate(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return 'invalid_code';
    if (!_verifier.isConfigured) return 'not_configured';
    try {
      final result = await _api.activate(code: trimmed, deviceId: _deviceId);
      if (result.isSuccess) {
        _code = trimmed;
        await _store.write(kCode, trimmed);
      }
      return await _applyServerResult(result);
    } on LicenseApiException catch (e) {
      return e.offline ? 'network' : e.code;
    }
  }

  Future<String> _applyServerResult(ActivationResult result) async {
    if (result.isSuccess && result.receipt != null) {
      final receipt = await _verifier.verify(result.receipt!);
      if (receipt == null || receipt.deviceId != _deviceId) return 'invalid_receipt';
      _receipt = receipt;
      _clockTampered = false;
      await _store.write(kReceipt, receipt.token);
      await _store.write(kLicenseId, receipt.licenseId);
      await _store.write(kLastVerified, _clock().millisecondsSinceEpoch.toString());
      await _store.delete(kPendingOrder);
    } else if (const {'revoked', 'device_mismatch', 'unpaid', 'invalid_code'}.contains(result.status) &&
        _receipt != null) {
      // The server no longer recognises this device's license: drop the proof.
      _receipt = null;
      await _store.delete(kReceipt);
      await _store.delete(kLicenseId);
    }
    _evaluate();
    return result.status;
  }

  // -- Chapa orders ---------------------------------------------------------
  Future<OrderInfo?> pendingOrder() async {
    final raw = await _store.read(kPendingOrder);
    if (raw == null) return null;
    try {
      return OrderInfo.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  Future<OrderInfo> createOrder(String phone) async {
    final order = await _api.createOrder(phone: phone, deviceId: _deviceId);
    await _store.write(kPendingOrder, jsonEncode(order.toJson()));
    return order;
  }

  /// Confirms a Chapa payment server-side, then activates this device.
  Future<String> completeOrder(OrderInfo order) async {
    try {
      final payment = await _api.verifyPayment(order.txRef);
      if (payment != 'paid' && payment != 'already_paid') return payment;
    } on LicenseApiException catch (e) {
      return e.offline ? 'network' : e.code;
    }
    return activate(order.activationCode);
  }

  Future<String> requestDeviceReset(String code, {String? reason}) async {
    try {
      return await _api.requestDeviceReset(code: code.trim(), deviceId: _deviceId, reason: reason);
    } on LicenseApiException catch (e) {
      return e.offline ? 'network' : e.code;
    }
  }

  /// QA builds only: restart the trial timer.
  Future<void> resetTrialForQa() async {
    final now = _clock();
    _trialStart = now;
    _lastSeen = now;
    _clockTampered = false;
    await _store.write(kTrialStart, now.millisecondsSinceEpoch.toString());
    await _store.write(kLastSeen, now.millisecondsSinceEpoch.toString());
    _evaluate();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
