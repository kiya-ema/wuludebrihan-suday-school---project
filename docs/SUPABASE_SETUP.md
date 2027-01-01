# Supabase setup (browser only)

## 1. Create the project
supabase.com → *New project* (region closest to Ethiopia, e.g. `eu-central-1`). Save the
database password in your password manager.

## 2. Run the migrations (SQL Editor)
Dashboard → **SQL Editor** → *New query*. Paste and **Run** each file from
`supabase/migrations/` **in filename order** (open the file on GitHub → *Raw* → copy):

1. `20270101000100_core_schema.sql`
2. `20270101000200_license_functions.sql`
3. `20270101000300_rls_and_grants.sql`
4. `20270101000400_storage.sql`

All migrations are re-runnable. After a later repository update, re-run only the changed/new files.

## 3. Create the first admin
1. **Authentication → Users → Add user → Create new user** (email + strong password, *Auto confirm*).
2. SQL Editor:
   ```sql
   insert into public.admin_users (user_id, note)
   select id, 'office admin' from auth.users where email = 'admin@example.org';
   ```
3. **Authentication → Providers → Email**: disable *Allow new users to sign up* (admins are added by hand).

## 4. Edge Functions (dashboard editor)
**Edge Functions → Deploy a new function → Via Editor**. For each function below: name it
exactly, replace the editor contents with the file from GitHub, click **Deploy**.

| Function name | Source file | Verify JWT |
| --- | --- | --- |
| `activate` | `supabase/functions/activate/index.ts` | ON |
| `create-order` | `supabase/functions/create-order/index.ts` | ON |
| `verify-payment` | `supabase/functions/verify-payment/index.ts` | ON |
| `chapa-webhook` | `supabase/functions/chapa-webhook/index.ts` | **OFF** (Chapa sends no Supabase JWT) |

Each file is self-contained (single file) so it can be pasted as-is. *Alternative:* add the
optional secrets and run Actions → **Deploy Supabase (optional)**, which does steps 2 and 4 with
the Supabase CLI in the cloud.

## 5. Edge Function secrets
**Edge Functions → Secrets** (Project Settings → Edge Functions):

| Name | Value |
| --- | --- |
| `CHAPA_SECRET_KEY` | Chapa dashboard → API → **Secret key** (`CHASECK-…`) |
| `CHAPA_WEBHOOK_SECRET` | The secret you type in Chapa → Webhooks (any long random string) |
| `LICENSE_SIGNING_KEY` | `LICENSE_SIGNING_KEY.txt` from the *Generate signing secrets* artifact |
| `OFFLINE_GRACE_DAYS` | optional, default `7` — how long a phone stays unlocked offline |

`SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are injected automatically.

## 6. Chapa
1. Chapa dashboard → **Webhooks**: URL `https://<project-ref>.supabase.co/functions/v1/chapa-webhook`,
   secret = `CHAPA_WEBHOOK_SECRET`, events: successful charges.
2. Use **test keys** first (Chapa test phone numbers), then switch the three Chapa keys to live
   keys after KYC approval.
3. Set the price: SQL Editor → `update app_settings set value = '150' where key = 'price_etb';`

## 7. Settings the app reads
```sql
update app_settings set value = '"https://t.me/your_channel"' where key = 'telegram_channel_url';
update app_settings set value = '7' where key = 'offline_grace_days';
```

## 8. Smoke test (SQL Editor)
```sql
select public.admin_create_manual_code('0911000000', 150, 'smoke test');   -- returns WB-XXXX-XXXX
select public.activate_license('WB-XXXX-XXXX', 'dev-smoke-test-000000000');  -- {"status":"bound",...}
select public.activate_license('WB-XXXX-XXXX', 'dev-another-phone-00000000'); -- device_mismatch
select public.admin_revoke_license('WB-XXXX-XXXX', 'smoke test cleanup');
```
