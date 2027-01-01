-- Row Level Security + function grants.
-- Principle: the mobile app (anon key) can only read published content and
-- submit questions / reset requests. Licensing writes happen exclusively in
-- security-definer functions called by Edge Functions (service_role) or admins.

alter table public.admin_users           enable row level security;
alter table public.app_settings          enable row level security;
alter table public.app_licenses          enable row level security;
alter table public.device_reset_requests enable row level security;
alter table public.payment_events        enable row level security;
alter table public.activation_attempts   enable row level security;
alter table public.admin_audit           enable row level security;
alter table public.notices               enable row level security;
alter table public.questions             enable row level security;
alter table public.content_packs         enable row level security;

-- admin_users: a signed-in user can see whether they are an admin.
drop policy if exists admin_users_self on public.admin_users;
create policy admin_users_self on public.admin_users
  for select to authenticated using (user_id = auth.uid() or public.is_admin());

-- app_settings
drop policy if exists app_settings_public_read on public.app_settings;
create policy app_settings_public_read on public.app_settings
  for select to anon, authenticated using (is_public or public.is_admin());
drop policy if exists app_settings_admin_write on public.app_settings;
create policy app_settings_admin_write on public.app_settings
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Licensing tables: admins may read; writes only via functions.
drop policy if exists app_licenses_admin_read on public.app_licenses;
create policy app_licenses_admin_read on public.app_licenses
  for select to authenticated using (public.is_admin());
drop policy if exists device_reset_requests_admin_read on public.device_reset_requests;
create policy device_reset_requests_admin_read on public.device_reset_requests
  for select to authenticated using (public.is_admin());
drop policy if exists payment_events_admin_read on public.payment_events;
create policy payment_events_admin_read on public.payment_events
  for select to authenticated using (public.is_admin());
drop policy if exists activation_attempts_admin_read on public.activation_attempts;
create policy activation_attempts_admin_read on public.activation_attempts
  for select to authenticated using (public.is_admin());
drop policy if exists admin_audit_admin_read on public.admin_audit;
create policy admin_audit_admin_read on public.admin_audit
  for select to authenticated using (public.is_admin());

-- Notices
drop policy if exists notices_public_read on public.notices;
create policy notices_public_read on public.notices
  for select to anon, authenticated using (is_published or public.is_admin());
drop policy if exists notices_admin_write on public.notices;
create policy notices_admin_write on public.notices
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Questions: anyone may submit a pending question; only approved ones are
-- public (without the submitter's name); admins read the full queue.
drop policy if exists questions_public_read on public.questions;
create policy questions_public_read on public.questions
  for select to anon using (status = 'approved');
drop policy if exists questions_admin_read on public.questions;
create policy questions_admin_read on public.questions
  for select to authenticated using (public.is_admin());
drop policy if exists questions_public_submit on public.questions;
create policy questions_public_submit on public.questions
  for insert to anon, authenticated
  with check (status = 'pending' and answer is null and answered_at is null and answered_by is null);
drop policy if exists questions_admin_write on public.questions;
create policy questions_admin_write on public.questions
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists questions_admin_delete on public.questions;
create policy questions_admin_delete on public.questions
  for delete to authenticated using (public.is_admin());

-- Content packs
drop policy if exists content_packs_public_read on public.content_packs;
create policy content_packs_public_read on public.content_packs
  for select to anon, authenticated using (is_published or public.is_admin());
drop policy if exists content_packs_admin_write on public.content_packs;
create policy content_packs_admin_write on public.content_packs
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Table privileges (RLS still applies on top).
revoke all on all tables in schema public from anon, authenticated;
grant select on public.app_settings, public.notices, public.content_packs to anon, authenticated;
grant select (id, question, category, status, answer, answered_at, created_at) on public.questions to anon;
grant select on public.questions to authenticated;
grant insert (question, asker_name, category) on public.questions to anon, authenticated;
grant select on public.admin_users, public.app_licenses, public.device_reset_requests,
                public.payment_events, public.activation_attempts, public.admin_audit to authenticated;
grant insert, update, delete on public.notices, public.content_packs, public.app_settings to authenticated;
grant update (status, answer, answered_by, answered_at, category), delete on public.questions to authenticated;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

-- Function privileges.
revoke execute on all functions in schema public from public, anon, authenticated;

grant execute on function public.is_admin()      to anon, authenticated, service_role;
grant execute on function public.is_privileged() to anon, authenticated, service_role;
grant execute on function public.normalize_code(text) to anon, authenticated, service_role;

-- Service role only (Edge Functions).
grant execute on function public.activate_license(text, text, text)          to service_role;
grant execute on function public.create_license_order(text, text)            to service_role;
grant execute on function public.mark_license_paid(text, numeric, text)      to service_role;
grant execute on function public.license_status(uuid, text)                  to service_role;
grant execute on function public.generate_activation_code()                  to service_role;

-- App (anon) may ask for a device reset; an admin must approve it.
grant execute on function public.request_device_reset(text, text, text) to anon, authenticated, service_role;

-- Admin RPCs (each re-checks is_privileged()).
grant execute on function public.assert_privileged()                          to authenticated, service_role;
grant execute on function public.admin_find_license(text)                     to authenticated, service_role;
grant execute on function public.admin_create_manual_code(text, numeric, text) to authenticated, service_role;
grant execute on function public.admin_mark_paid(text, text)                  to authenticated, service_role;
grant execute on function public.admin_revoke_license(text, text)            to authenticated, service_role;
grant execute on function public.admin_reset_device(text, text)              to authenticated, service_role;
grant execute on function public.admin_resolve_reset_request(uuid, boolean)  to authenticated, service_role;

-- New functions are not executable by anon/authenticated unless granted explicitly.
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
