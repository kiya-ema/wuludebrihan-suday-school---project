import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wuludebrihan/app.dart';
import 'package:wuludebrihan/data/content_store.dart';
import 'package:wuludebrihan/data/user_db.dart';
import 'package:wuludebrihan/licensing/device_id.dart';
import 'package:wuludebrihan/licensing/key_value_store.dart';
import 'package:wuludebrihan/licensing/license_controller.dart';
import 'package:wuludebrihan/licensing/receipt.dart';
import 'package:wuludebrihan/services/audio_service.dart';
import 'package:wuludebrihan/services/reader_settings.dart';
import 'package:wuludebrihan/services/remote_service.dart';
import 'package:wuludebrihan/theme/app_colors.dart';
import 'package:wuludebrihan/theme/app_theme.dart';

import 'license_controller_test.dart' show FakeBackend;

class _FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(await File(key).readAsBytes());
}

void main() {
  sqfliteFfiInit();

  test('theme uses the strict palette', () {
    final theme = AppTheme.light();
    expect(theme.colorScheme.primary, AppColors.primaryBrown);
    expect(theme.scaffoldBackgroundColor, AppColors.cream);
    expect(theme.colorScheme.onSurface, AppColors.navy);
    expect(theme.textTheme.bodyMedium!.fontFamily, AppTheme.fontFamily);
    expect(theme.textTheme.bodyMedium!.fontFamilyFallback, contains('AbyssinicaSIL'));
  });

  testWidgets('trial expiry swaps the app for a non-dismissible paywall, activation unlocks it', (tester) async {
    var now = DateTime(2027, 1, 1, 9);
    late ContentStore store;
    late UserDb userDb;
    late LicenseController license;
    late FakeBackend backend;
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('wb_widget');
      store = await ContentStore.open(Directory('${dir.path}/content'), bundle: _FileAssetBundle(), factory: databaseFactoryFfi);
      userDb = await UserDb.open('${dir.path}/user.db', factory: databaseFactoryFfi);
      final keys = await Ed25519().newKeyPair();
      final pub = (await keys.extractPublicKey()).bytes;
      backend = FakeBackend(keys, () => now);
      final kv = MemoryKeyValueStore();
      license = LicenseController(
        store: kv,
        deviceIds: DeviceIdService(kv, androidId: () async => 'widget-phone'),
        api: backend,
        verifier: ReceiptVerifier(base64.encode(pub)),
        trialSeconds: 60,
        clock: () => now,
      );
      await license.init();
    });

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: store),
        Provider.value(value: userDb),
        ChangeNotifierProvider.value(value: ReaderSettings(null, 1)),
        ChangeNotifierProvider.value(value: license),
        Provider.value(value: RemoteService(null)),
        ChangeNotifierProvider(create: (_) => AudioService(Directory.systemTemp)),
      ],
      child: const WuludebrihanApp(),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('ውሉደ ብርሃን'), findsWidgets);
    expect(find.text('መሠረታዊ ትምህርቶች'), findsWidgets);

    now = now.add(const Duration(seconds: 61));
    license.refresh();
    await tester.pumpAndSettle();
    expect(find.text('የሙከራ ጊዜዎ አብቅቷል'), findsOneWidget);

    // Back navigation cannot dismiss the paywall.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('የሙከራ ጊዜዎ አብቅቷል'), findsOneWidget);

    backend.licenses['WB-TEST-0001'] = (status: 'paid', device: null);
    await tester.runAsync(() => license.activate('WB-TEST-0001'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('የሙከራ ጊዜዎ አብቅቷል'), findsNothing);
    expect(find.text('መሠረታዊ ትምህርቶች'), findsWidgets);
    license.dispose();
  });
}
