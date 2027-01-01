# Admin operations

Two equivalent ways, both browser-only:

* **Admin console** — `admin/index.html`. Host it on any static host (GitHub Pages via the
  `Admin console (GitHub Pages)` workflow, Netlify Drop, Cloudflare Pages) or open the file
  directly. Enter the Supabase URL + anon key once, sign in with an admin user.
* **SQL Editor** — snippets below. The SQL Editor runs as `postgres`, which the admin
  functions accept.

All admin functions re-check `is_privileged()` server-side and write to `admin_audit`.

| Task | SQL |
| --- | --- |
| Office/receipt payment → new code | `select admin_create_manual_code('0911…', 150, 'receipt #123');` |
| Mark an existing order paid | `select admin_mark_paid('WB-XXXX-XXXX', 'receipt #123');` |
| Revoke (refund, abuse) | `select admin_revoke_license('WB-XXXX-XXXX', 'refund');` |
| Phone upgrade: clear device | `select admin_reset_device('WB-XXXX-XXXX', 'new phone');` |
| Approve an in-app transfer request | `select admin_resolve_reset_request('<request uuid>', true);` |
| List pending transfer requests | `select r.*, l.phone_or_code from device_reset_requests r join app_licenses l on l.id = r.license_id where r.status = 'pending';` |
| Find a license | `select * from app_licenses where phone_or_code = 'WB-…' or phone = '0911…' or tx_ref = 'wb-…';` |
| Publish a notice | `insert into notices (title, body, is_published, published_at) values ('…', '…', true, now());` |
| Approve a question with a teacher's answer | `update questions set status='approved', answer='…', answered_by='መምህር …', answered_at=now() where id='…';` |
| Audit trail | `select * from admin_audit order by created_at desc limit 50;` |

## Device transfer policy (recommended)
1. User installs on the new phone, enters the code → sees `device_mismatch` → taps
   *ወደዚህ ስልክ እንዲተላለፍ ጠይቅ* (creates a `device_reset_requests` row).
2. Admin confirms identity (phone call / receipt) → approves → user enters the code again.
3. The old phone locks at its next online re-check (at most `reverifyInterval`, 12 h) or when
   its offline receipt expires (`OFFLINE_GRACE_DAYS`).

## Publishing a content pack (no APK rebuild)
1. Edit reviewed content under `content/` (GitHub web editor), bump `content_version` in
   `content/manifest.json`, commit to `main`.
2. From the *Build APK* run, download the `content-db-<run>` artifact.
3. Admin console → *የይዘት ጥቅሎች* → pick `wuludebrihan.db` (uploads to the public
   `content-packs` bucket, computes SHA-256) → enter the version → **አትም**.
4. Phones download it on next launch (or Settings → *ዝመና ፈልግ*); the app verifies the SHA-256
   and schema before swapping it in. Bookmarks/highlights live in a separate DB and are kept.
