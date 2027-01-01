import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wuludebrihan/licensing/receipt.dart';

void main() {
  // Produced by the real Edge Function signer (supabase/functions/tests/make_receipt_fixture.ts).
  final fixture = jsonDecode(File('test/fixtures/license_receipt_fixture.json').readAsStringSync()) as Map<String, dynamic>;

  test('verifies a receipt signed by the activate Edge Function', () async {
    final receipt = await ReceiptVerifier(fixture['public_key'] as String).verify(fixture['receipt'] as String);
    expect(receipt, isNotNull);
    expect(receipt!.deviceId, fixture['device_id']);
    expect(receipt.licenseId, '00000000-0000-4000-8000-000000000001');
    expect(receipt.expiresAt.difference(receipt.issuedAt), const Duration(days: 7));
    expect(receipt.isValidFor(fixture['device_id'] as String, receipt.issuedAt.add(const Duration(days: 1))), isTrue);
    expect(receipt.isValidFor('another-device-000000', receipt.issuedAt), isFalse);
    expect(receipt.isValidFor(fixture['device_id'] as String, receipt.expiresAt), isFalse);
  });

  test('rejects tampered payloads and wrong keys', () async {
    final token = fixture['receipt'] as String;
    final parts = token.split('.');
    final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[0])))) as Map<String, dynamic>;
    payload['did'] = 'attacker-device-0000000';
    final forged = '${base64Url.encode(utf8.encode(jsonEncode(payload))).replaceAll('=', '')}.${parts[1]}';
    final verifier = ReceiptVerifier(fixture['public_key'] as String);
    expect(await verifier.verify(forged), isNull);
    expect(await verifier.verify('garbage'), isNull);
    expect(await ReceiptVerifier(base64.encode(List.filled(32, 7))).verify(token), isNull);
    expect(ReceiptVerifier('').isConfigured, isFalse);
  });
}
