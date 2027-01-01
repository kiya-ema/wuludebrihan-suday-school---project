# Zero-local-install setup (browser only)

Everything — building the APK, running tests, generating signing keys and
deploying the backend — runs in GitHub Actions or the Supabase dashboard. You
only need a web browser, a GitHub account, a Supabase account and a Chapa
merchant account. No Flutter, Dart, Gradle, Java or emulator on your computer.

## 1. Repository

1. Keep this repository **private** (it will hold signing-key artifacts briefly).
2. GitHub → **Actions** tab → enable workflows if asked.

## 2. Generate signing keys (one time)

1. Actions → **Generate signing secrets (one-time)** → *Run workflow* → type `GENERATE`.
2. Open the finished run → download the `signing-secrets-DELETE-AFTER-USE` artifact (zip).
3. Follow `README.txt` inside it (summary below), then **delete the artifact** from the run page.
4. Keep `upload-keystore.jks` + `key.properties` in two safe places. If they are lost,
   installed apps can never be updated — users would have to uninstall and reinstall.

> Never re-run this workflow after the first public release: new keys produce APKs
> that cannot update the existing installs.

## 3. GitHub Actions secrets

GitHub → Settings → Secrets and variables → Actions → **New repository secret**:

| Secret | Where it comes from | Secret? |
| --- | --- | --- |
| `SUPABASE_URL` | Supabase → Project Settings → API → Project URL | public value |
| `SUPABASE_ANON_KEY` | Supabase → Project Settings → API → `anon` / publishable key | public value (RLS protects data) |
| `CHAPA_PUBLIC_KEY` | Chapa dashboard → Settings → API → **Public key** (`CHAPUBK-…`) | public value |
| `ANDROID_KEYSTORE_BASE64` | `ANDROID_KEYSTORE_BASE64.txt` from step 2 | **secret** |
| `ANDROID_KEY_PROPERTIES_B64` | `ANDROID_KEY_PROPERTIES_B64.txt` from step 2 | **secret** |
| `LICENSE_PUBLIC_KEY` | `LICENSE_PUBLIC_KEY.txt` from step 2 (verifies license receipts) | public value |

Optional **variable** (Settings → Variables): `TELEGRAM_CHANNEL_URL`, e.g. `https://t.me/your_channel`.

Optional, only for the `Deploy Supabase (optional)` workflow: `SUPABASE_ACCESS_TOKEN`
(supabase.com → Account → Access tokens), `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD`.

The Chapa **secret** key, the Chapa webhook secret and `LICENSE_SIGNING_KEY` are
**never** stored in GitHub or in the app — only in Supabase Edge Function secrets.

## 4. Backend

Follow [SUPABASE_SETUP.md](SUPABASE_SETUP.md) (SQL Editor + dashboard, no CLI).

## 5. Build an APK

- Every push to `main` builds APKs automatically.
- Manual: Actions → **Build APK** → *Run workflow*. For QA builds set e.g.
  `trial_seconds = 30` or tick `reset_trial` / `disable_lock` (APK names get a `-qa` suffix;
  these options are ignored on `main` and tags).
- Release: edit `version:` in `pubspec.yaml` (GitHub web editor), commit, then create a tag
  `v1.0.0` (Releases → *Draft a new release* → new tag). The tag build fails unless the
  release keystore secrets exist, and attaches the APKs + `SHA256SUMS.txt` to the GitHub Release.

Artifacts of each run:

| Artifact | Contents |
| --- | --- |
| `wuludebrihan-apks-v<version>-<run>` | `wuludebrihan-v<version>-arm64-v8a.apk` (most phones), `-armeabi-v7a.apk` (older 32-bit phones), `-x86_64.apk` (emulators), `SHA256SUMS.txt`, `content-pack.json` |
| `debug-symbols-<run>` | Obfuscation symbols — keep for decoding crash stack traces |
| `content-db-<run>` | `wuludebrihan.db` + manifest, for publishing a content pack without an APK update |

## 6. QA trade-off (no local emulator)

There is no emulator in this workflow. Quality relies on:

1. CI: `flutter analyze`, Dart unit/DB/widget tests, Python content tests, Postgres
   tests for `activate_license` (including concurrency), and Deno tests for the Edge Functions.
2. Real devices: download the CI artifact on two physical Android phones and run
   [QA_RUNBOOK.md](QA_RUNBOOK.md). Optionally use a cloud device farm
   (e.g. Firebase Test Lab's free tier via the browser) for extra models.

Anything that needs real hardware — Telebirr/CBE Birr checkout, Android Keystore,
font rendering on old phones — is only verified by the two-phone run.
