/// Build-time configuration injected with `--dart-define` (see
/// `.github/workflows/build-apk.yml`). Nothing secret lives here: the Supabase
/// anon key, Chapa *public* key and license *public* key are all safe to ship.
class AppConfig {
  const AppConfig._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const chapaPublicKey = String.fromEnvironment('CHAPA_PUBLIC_KEY');

  /// Base64 raw Ed25519 public key that verifies server-signed activation receipts.
  static const licensePublicKey = String.fromEnvironment('LICENSE_PUBLIC_KEY');

  static const telegramChannelUrl = String.fromEnvironment(
    'TELEGRAM_CHANNEL_URL',
    defaultValue: 'https://t.me/wuludebrihan',
  );

  /// Build number of this APK; content packs may require a minimum build.
  static const appBuild = int.fromEnvironment('APP_BUILD', defaultValue: 1);
  static const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0');

  /// Free reading time before the paywall appears (production default: 60 s).
  static const trialSeconds = int.fromEnvironment('TRIAL_SECONDS', defaultValue: 60);

  /// QA only: never lock the app.
  static const qaDisableLock = bool.fromEnvironment('QA_DISABLE_LOCK');

  /// QA only: restart the trial on every launch and show a "reset trial" button.
  static const qaResetTrial = bool.fromEnvironment('QA_RESET_TRIAL');

  /// How often a licensed device re-checks its license online.
  static const reverifyInterval = Duration(hours: 12);

  static bool get backendConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get isQaBuild => qaDisableLock || qaResetTrial || trialSeconds != 60;
}
