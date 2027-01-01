# Two-phone QA runbook

Goal: prove 60 s lock → Chapa/Telebirr payment → unlock on Phone A → `device_mismatch` on
Phone B → admin reset → transfer to Phone B. Use Chapa **test** keys first, then repeat
once with live keys and a real small payment before release.

## Prerequisites
- Backend set up ([SUPABASE_SETUP.md](SUPABASE_SETUP.md)); all six GitHub secrets set.
- A green *Build APK* run. Download the artifact; install `…-arm64-v8a.apk`
  (or `armeabi-v7a` on old 32-bit phones) on **Phone A** and **Phone B**
  (*Settings → allow install from this source*).
- Verify checksums: compare `sha256` shown by a file manager / `SHA256SUMS.txt`.
- Admin console open and signed in.

| # | Phone | Step | Expected |
|---|---|---|---|
| 1 | A | Open the app | Home: ውሉደ ብርሃን, feast banner with today's Ethiopian date, 2 featured cards, icon grid. All Ge'ez text renders (no boxes). |
| 2 | A | Browse Mezmur (season chips, search `ብርሀን`), Bible (ማውጫ drawer, ብሉይ/ሐዲስ tabs, highlight a verse), Sinksar, Gitsawe, Foundations, Answers, Christian Living | Content loads offline (try airplane mode), A-/A+ changes text size. |
| 3 | A | Wait until 60 s after first launch | Paywall *የሙከራ ጊዜዎ አብቅቷል* replaces everything. Back button does nothing. Force-close + reopen → still locked. |
| 4 | A | (Tamper check) set the phone clock back 1 h, reopen | Still locked, clock warning shown. Restore automatic time. |
| 5 | A | Enter phone + name → **በChapa ይክፈሉ** → choose Telebirr → pay (test number) | Chapa checkout opens; after paying, the app shows the activation code card, then *ተሳክቷል!* and the home screen. Note the code `WB-XXXX-XXXX`. |
| 6 | Admin | Search the code | status `paid`, `device_id` set, source `chapa`. `payment_events` has webhook/client_verify rows. |
| 7 | A | Airplane mode, force-close, reopen | Still unlocked (offline receipt). Settings shows "ከመስመር ውጭ እስከ …". |
| 8 | B | Install, open, wait 60 s | Paywall. |
| 9 | B | **የማግበሪያ ኮድ አለኝ** → enter A's code → **አግብር** | Red *device_mismatch* message; transfer button appears. |
| 10 | B | Tap **ወደዚህ ስልክ እንዲተላለፍ ጠይቅ** | Green *requested* message. Tapping again → *already_requested*. |
| 11 | Admin | *የስልክ ማስተላለፍ* tab → **አጽድቅ** | Request disappears; `admin_audit` has `reset_device` with the old device id. |
| 12 | B | Enter the code again | *ተሳክቷል!* → home screen. |
| 13 | A | Online: Settings → **ፈቃዱን አሁን አረጋግጥ** (or wait for the 12 h re-check) | A locks (device_mismatch). |
| 14 | Admin | Create a manual code (office receipt) and use it on A | A unlocks (source `manual`). |
| 15 | Admin | Revoke that code; on A press re-verify | A locks with *revoked* message. |
| 16 | A/B | Publish a notice; open ግጻዌ → 📣 drawer | Notice visible; **የቴሌግራም ቻናል ዝመና** opens the Telegram channel. |
| 17 | A/B | Ask a question in ኦርቶዶክሳዊ መልሶች; approve it in admin with an answer | Appears under *ከምእመናን የተጠየቁ* after reopening. |

Record phone models, Android versions, APK file name and checksum with the results.

### QA builds
Actions → Build APK → *Run workflow* with `reset_trial` to restart the trial on every launch
(and show a reset button), `trial_seconds` to shorten/lengthen it, or `disable_lock` to test
content without the paywall. Never distribute `-qa` APKs on Telegram.
