import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'data/content_store.dart';
import 'data/user_db.dart';
import 'licensing/device_id.dart';
import 'licensing/key_value_store.dart';
import 'licensing/license_api.dart';
import 'licensing/license_controller.dart';
import 'licensing/receipt.dart';
import 'services/audio_service.dart';
import 'services/content_pack_service.dart';
import 'services/reader_settings.dart';
import 'services/remote_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SupabaseClient? supabase;
  if (AppConfig.backendConfigured) {
    try {
      await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
      supabase = Supabase.instance.client;
    } on Object catch (e) {
      debugPrint('Supabase unavailable, running offline: $e');
    }
  }

  final support = await getApplicationSupportDirectory();
  final store = await ContentStore.open(Directory(p.join(support.path, 'content')));
  final userDb = await UserDb.open(p.join(support.path, 'user.db'));
  final reader = await ReaderSettings.load(userDb);
  final remote = RemoteService(supabase);

  final secure = SecureKeyValueStore();
  final license = LicenseController(
    store: secure,
    deviceIds: DeviceIdService(secure),
    api: HttpLicenseApi(baseUrl: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey),
    verifier: ReceiptVerifier(AppConfig.licensePublicKey),
    trialSeconds: AppConfig.trialSeconds,
    disableLock: AppConfig.qaDisableLock,
    resetTrialOnLaunch: AppConfig.qaResetTrial,
    reverifyInterval: AppConfig.reverifyInterval,
  );
  await license.init();

  final packs = ContentPackService(
    remote: remote,
    store: store,
    tempDir: await getTemporaryDirectory(),
    appBuild: AppConfig.appBuild,
  );
  unawaited(packs.checkAndInstall());

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: store),
        Provider.value(value: userDb),
        ChangeNotifierProvider.value(value: reader),
        ChangeNotifierProvider.value(value: license),
        Provider.value(value: remote),
        Provider.value(value: packs),
        ChangeNotifierProvider(create: (_) => AudioService(Directory(p.join(support.path, 'audio')))),
      ],
      child: const WuludebrihanApp(),
    ),
  );
}
