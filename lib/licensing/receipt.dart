import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// A server-signed activation receipt (see `supabase/functions/activate`).
/// Token: base64url(JSON payload) "." base64url(Ed25519 signature).
class LicenseReceipt {
  const LicenseReceipt({
    required this.licenseId,
    required this.deviceId,
    required this.issuedAt,
    required this.expiresAt,
    required this.token,
  });

  final String licenseId;
  final String deviceId;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final String token;

  /// Receipt is usable offline on [deviceId] at [now].
  bool isValidFor(String deviceId, DateTime now) =>
      deviceId == this.deviceId &&
      now.isBefore(expiresAt) &&
      !now.isBefore(issuedAt.subtract(const Duration(minutes: 10)));
}

class ReceiptVerifier {
  ReceiptVerifier(String publicKeyBase64)
      : _publicKey = publicKeyBase64.trim().isEmpty
            ? null
            : SimplePublicKey(_decode(publicKeyBase64.trim()), type: KeyPairType.ed25519);

  final SimplePublicKey? _publicKey;

  bool get isConfigured => _publicKey != null;

  static List<int> _decode(String value) {
    final normalized = value.replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
    return base64Url.decode(base64Url.normalize(normalized));
  }

  /// Returns the parsed receipt if the signature is valid, otherwise null.
  Future<LicenseReceipt?> verify(String token) async {
    final key = _publicKey;
    if (key == null) return null;
    final parts = token.split('.');
    if (parts.length != 2) return null;
    try {
      final ok = await Ed25519().verify(
        utf8.encode(parts[0]),
        signature: Signature(_decode(parts[1]), publicKey: key),
      );
      if (!ok) return null;
      final payload = jsonDecode(utf8.decode(_decode(parts[0]))) as Map<String, dynamic>;
      if (payload['v'] != 1 || payload['st'] != 'paid') return null;
      return LicenseReceipt(
        licenseId: payload['lid'] as String,
        deviceId: payload['did'] as String,
        issuedAt: DateTime.fromMillisecondsSinceEpoch((payload['iat'] as int) * 1000, isUtc: true),
        expiresAt: DateTime.fromMillisecondsSinceEpoch((payload['exp'] as int) * 1000, isUtc: true),
        token: token,
      );
    } on Object {
      return null;
    }
  }
}
