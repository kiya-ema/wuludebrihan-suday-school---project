# ውሉደ ብርሃን (Wuludebrihan) Sunday School

Offline-first Android app for the ውሉደ ብርሃን Sunday school — Mezmur, the 81-book Orthodox
Bible, Foundations of Faith, Orthodox Answers, Christian Living, Sinksar and daily Gitsawe —
with a 60-second trial, Chapa/Telebirr payment and a one-device license lock.

**Everything builds in the cloud.** No Flutter, Android Studio, JDK or emulator is needed on
your computer: GitHub Actions builds and tests the signed APKs, Supabase is configured from
its web dashboard.

| Start here | |
| --- | --- |
| [docs/ZERO_INSTALL_SETUP.md](docs/ZERO_INSTALL_SETUP.md) | GitHub secrets, key generation, building APKs |
| [docs/SUPABASE_SETUP.md](docs/SUPABASE_SETUP.md) | SQL Editor migrations, Edge Functions, Chapa webhook |
| [docs/QA_RUNBOOK.md](docs/QA_RUNBOOK.md) | Two-phone test: lock → pay → unlock → mismatch → reset → transfer |
| [docs/ADMIN_OPERATIONS.md](docs/ADMIN_OPERATIONS.md) | Manual receipts, revoke, device reset, notices, Q&A, content packs |
| [docs/TELEGRAM_RELEASE.md](docs/TELEGRAM_RELEASE.md) | Release checklist + pinned install guide |
| [docs/CONTENT_PIPELINE.md](docs/CONTENT_PIPELINE.md) | Adding reviewed Mezmur/Bible/Sinksar/Gitsawe content |
| [docs/SECURITY.md](docs/SECURITY.md) | How licensing works and its honest limits |

## Repository layout

```
.github/workflows/
  build-apk.yml            # tests + signed split-ABI APKs (+ GitHub Release on v* tags)
  generate-secrets.yml     # one-time: upload keystore + license signing key pair
  deploy-supabase.yml      # optional: migrations + Edge Functions via Supabase CLI in CI
  admin-pages.yml          # optional: host admin/index.html on GitHub Pages
admin/index.html           # browser admin console (Supabase Auth + RLS)
android/                   # et.wuludebrihan.app, release signing, R8 rules
  key.properties.example
assets/
  fonts/                   # Noto Sans Ethiopic + Abyssinica SIL (OFL) + SHA256SUMS
  db/                      # wuludebrihan.db is generated in CI (gitignored)
content/                   # reviewed source content (JSON / Markdown / OCR text)
lib/
  config/app_config.dart   # --dart-define values (trial seconds, keys, QA flags)
  theme/                   # strict brand palette + Ethiopic typography
  data/                    # offline content DB, user DB, Ethiopian calendar, search folding
  licensing/               # trial timer, device id, signed receipts, license state machine
  payments/                # Chapa native checkout (Telebirr, CBE Birr, E-Birr, M-Pesa)
  services/                # Supabase notices/Q&A/settings, content packs, audio
  features/                # home, mezmur, bible, foundations, answers, living, sinksar, gitsawe, paywall, search, settings
supabase/
  migrations/              # schema, activate_license RPC, admin RPCs, RLS, storage buckets
  functions/               # activate, create-order, verify-payment, chapa-webhook (+ Deno tests)
  tests/                   # pytest: RLS, grants, activate_license concurrency + transfer flow
test/                      # Dart unit, DB and widget tests
tools/
  build_db.py              # content → SQLite (FTS4) builder, run in CI
  ethiopic_fold.py         # search normalisation shared with the app
  fetch_fonts.sh           # vendors + verifies fonts
```

## How the pieces fit

1. **Content** — `tools/build_db.py` turns reviewed files in `content/` into
   `assets/db/wuludebrihan.db`; the APK ships it, and admins can publish newer content packs
   through Supabase Storage without a rebuild.
2. **Trial** — `TRIAL_SECONDS` (default 60). After that the paywall replaces the navigation
   stack and cannot be dismissed.
3. **Payment** — the `create-order` function creates a pending license (`tx_ref` + activation
   code); Chapa native checkout runs with the public key; `chapa-webhook` / `verify-payment`
   confirm the payment with Chapa's API and mark it paid.
4. **Activation** — the `activate` function calls `activate_license(code, device_id)` (row
   lock, returns `bound` / `already_bound` / `device_mismatch` / `unpaid` / `invalid_code` /
   `revoked`) and returns an Ed25519-signed receipt that keeps the phone unlocked offline for
   `OFFLINE_GRACE_DAYS`, re-verified online every 12 h.
5. **Admin** — manual receipts, revoke, device reset, notices, Q&A moderation and content packs
   from `admin/index.html` or the SQL Editor.

## Optional local development
Only if you ever have a capable machine: Flutter 3.50.4, then
`python tools/build_db.py && flutter pub get && flutter test && flutter run`.
Backend tests: `pytest supabase/tests` (needs Postgres), `deno test --allow-read supabase/functions/tests`.

Fonts: Noto Sans Ethiopic and Abyssinica SIL, SIL Open Font License 1.1 (see `assets/fonts/`).
