import 'dart:convert';

import 'package:http/http.dart' as http;

/// Server responses from the Edge Functions / RPCs.
class ActivationResult {
  const ActivationResult(this.status, {this.licenseId, this.receipt});

  /// invalid_code | invalid_device | unpaid | bound | already_bound |
  /// device_mismatch | revoked | rate_limited
  final String status;
  final String? licenseId;
  final String? receipt;

  bool get isSuccess => status == 'bound' || status == 'already_bound';
}

class OrderInfo {
  const OrderInfo({required this.txRef, required this.activationCode, required this.amount, required this.currency});

  final String txRef;
  final String activationCode;
  final num amount;
  final String currency;

  Map<String, Object> toJson() =>
      {'tx_ref': txRef, 'activation_code': activationCode, 'amount': amount, 'currency': currency};

  factory OrderInfo.fromJson(Map<String, dynamic> j) => OrderInfo(
        txRef: j['tx_ref'] as String,
        activationCode: j['activation_code'] as String,
        amount: j['amount'] as num,
        currency: (j['currency'] as String?) ?? 'ETB',
      );
}

class LicenseApiException implements Exception {
  const LicenseApiException(this.code, {this.offline = false});

  final String code;
  final bool offline;

  @override
  String toString() => 'LicenseApiException($code, offline: $offline)';
}

abstract class LicenseApi {
  Future<ActivationResult> activate({required String code, required String deviceId});
  Future<ActivationResult> reverify({required String licenseId, required String deviceId});
  Future<OrderInfo> createOrder({required String phone, required String deviceId});

  /// paid | already_paid | not_paid | unknown_tx_ref | amount_mismatch | revoked
  Future<String> verifyPayment(String txRef);

  /// requested | already_requested | not_needed | invalid_code | unpaid | invalid_device
  Future<String> requestDeviceReset({required String code, required String deviceId, String? reason});
}

/// Calls the Supabase Edge Functions with the public anon key.
class HttpLicenseApi implements LicenseApi {
  HttpLicenseApi({required this.baseUrl, required this.anonKey, http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final String anonKey;
  final http.Client _client;

  Map<String, String> get _headers => {
        'apikey': anonKey,
        'Authorization': 'Bearer $anonKey',
        'Content-Type': 'application/json',
      };

  Future<Map<String, dynamic>> _post(String path, Map<String, Object?> body) async {
    if (baseUrl.isEmpty || anonKey.isEmpty) throw const LicenseApiException('not_configured');
    late http.Response response;
    try {
      response = await _client
          .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
    } on Object {
      throw const LicenseApiException('network', offline: true);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (decoded is Map<String, dynamic>) {
      if (response.statusCode >= 500) throw LicenseApiException(decoded['error'] as String? ?? 'server_error');
      if (decoded.containsKey('status') || response.statusCode < 300) return decoded;
      throw LicenseApiException(decoded['error'] as String? ?? 'http_${response.statusCode}');
    }
    if (decoded is String && response.statusCode < 300) return {'status': decoded};
    throw LicenseApiException('http_${response.statusCode}');
  }

  ActivationResult _activation(Map<String, dynamic> j) => ActivationResult(
        j['status'] as String,
        licenseId: j['license_id'] as String?,
        receipt: j['receipt'] as String?,
      );

  @override
  Future<ActivationResult> activate({required String code, required String deviceId}) async =>
      _activation(await _post('/functions/v1/activate', {'code': code, 'device_id': deviceId}));

  @override
  Future<ActivationResult> reverify({required String licenseId, required String deviceId}) async =>
      _activation(await _post('/functions/v1/activate', {'license_id': licenseId, 'device_id': deviceId}));

  @override
  Future<OrderInfo> createOrder({required String phone, required String deviceId}) async =>
      OrderInfo.fromJson(await _post('/functions/v1/create-order', {'phone': phone, 'device_id': deviceId}));

  @override
  Future<String> verifyPayment(String txRef) async =>
      (await _post('/functions/v1/verify-payment', {'tx_ref': txRef}))['status'] as String;

  @override
  Future<String> requestDeviceReset({required String code, required String deviceId, String? reason}) async =>
      (await _post('/rest/v1/rpc/request_device_reset', {
        'p_code': code,
        'p_new_device_id': deviceId,
        'p_reason': reason,
      }))['status'] as String;
}
