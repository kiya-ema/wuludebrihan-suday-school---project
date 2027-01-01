# Telegram release checklist

1. [ ] `pubspec.yaml` version bumped (e.g. `1.0.1+1`); content reviewed (`sample_entries` is 0
       in `content-pack.json` — run `python tools/build_db.py --require-reviewed` in CI by
       adding the flag to the workflow once the real content is in).
2. [ ] Two-phone QA ([QA_RUNBOOK.md](QA_RUNBOOK.md)) passed on a build from the same commit.
3. [ ] Tag `v1.0.1` created → *Build APK* green → GitHub Release has the APKs + `SHA256SUMS.txt`.
4. [ ] Chapa keys are **live** keys; price in `app_settings` is correct.
5. [ ] Post to the channel:
   - `wuludebrihan-v1.0.1-arm64-v8a.apk` (most phones) and `wuludebrihan-v1.0.1-armeabi-v7a.apk`
     (older phones). Do not post `x86_64` or `-qa` APKs.
   - The SHA-256 lines for both files from `SHA256SUMS.txt`.
6. [ ] **Pinned install guide** (update once):
   > ውሉደ ብርሃን መተግበሪያን ለመጫን፦
   > 1. ከላይ ያለውን `arm64-v8a` ፋይል ያውርዱ (የማይሠራ ከሆነ `armeabi-v7a`)።
   > 2. ፋይሉን ይክፈቱ → "ከዚህ ምንጭ መጫን ፍቀድ" → ጫን።
   > 3. ማረጋገጫ (SHA-256)፦ `<checksum>` — ከዚህ ቻናል ውጭ የተላኩ ፋይሎችን አይጫኑ።
   > 4. ክፍያ በቴሌብር/ሲቢኢ ብር በመተግበሪያው ውስጥ፤ ፈቃዱ ለአንድ ስልክ ብቻ ነው።
   > 5. ስልክ ሲቀይሩ በመተግበሪያው "ወደዚህ ስልክ እንዲተላለፍ ጠይቅ" ይጫኑ ወይም ቢሮውን ያነጋግሩ።
7. [ ] Keep the `debug-symbols-<run>` artifact (or download it) for crash decoding.
8. [ ] Updates install over the old version only when signed with the same keystore.
