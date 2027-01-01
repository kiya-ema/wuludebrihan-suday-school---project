-- ውሉደ ብርሃን (Wuludebrihan) — core schema: licensing, payments, admin, content metadata.
-- Safe to paste into the Supabase SQL Editor (runs as `postgres`).

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- Admins
-- ---------------------------------------------------------------------------
create table if not exists public.admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  note       text,
  created_at timestamptz not null default now()
);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid());
$$;

-- True for: signed-in admins, the service_role key (Edge Functions), and direct
-- database sessions such as the Supabase SQL Editor (session_user = postgres).
create or replace function public.is_privileged()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_admin()
      or coalesce(
           nullif(current_setting('request.jwt.claim.role', true), ''),
           nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'
         ) = 'service_role'
      or session_user <> 'authenticator';
$$;

-- ---------------------------------------------------------------------------
-- Settings (price, Telegram channel, minimum app version ...)
-- ---------------------------------------------------------------------------
create table if not exists public.app_settings (
  key        text primary key,
  value      jsonb not null,
  is_public  boolean not null default false,
  updated_at timestamptz not null default now()
);

insert into public.app_settings (key, value, is_public) values
  ('price_etb',            '150'::jsonb,                                   true),
  ('telegram_channel_url', '"https://t.me/wuludebrihan"'::jsonb,           true),
  ('min_app_build',        '1'::jsonb,                                     true),
  ('offline_grace_days',   '7'::jsonb,                                     false)
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- Licenses
-- ---------------------------------------------------------------------------
create table if not exists public.app_licenses (
  id            uuid primary key default gen_random_uuid(),
  tx_ref        text unique,
  phone_or_code text not null unique,
  status        text not null default 'pending'
                  check (status in ('pending', 'paid', 'revoked')),
  device_id     text,
  bound_at      timestamptz,
  created_at    timestamptz not null default now(),
  -- operational metadata
  source        text not null default 'chapa' check (source in ('chapa', 'manual')),
  phone         text,
  amount_etb    numeric(12, 2),
  paid_at       timestamptz,
  payment_reference text,
  note          text,
  revoked_at    timestamptz,
  constraint app_licenses_bound_consistent
    check ((device_id is null) = (bound_at is null))
);

create index if not exists app_licenses_device_idx on public.app_licenses (device_id);
create index if not exists app_licenses_phone_idx  on public.app_licenses (phone);

create table if not exists public.device_reset_requests (
  id            uuid primary key default gen_random_uuid(),
  license_id    uuid not null references public.app_licenses (id) on delete cascade,
  new_device_id text not null,
  reason        text,
  status        text not null default 'pending'
                  check (status in ('pending', 'approved', 'rejected')),
  created_at    timestamptz not null default now(),
  resolved_at   timestamptz,
  resolved_by   uuid
);

create table if not exists public.payment_events (
  id         bigserial primary key,
  tx_ref     text,
  source     text not null check (source in ('webhook', 'client_verify', 'admin')),
  verified   boolean not null default false,
  payload    jsonb,
  created_at timestamptz not null default now()
);
create index if not exists payment_events_tx_ref_idx on public.payment_events (tx_ref);

create table if not exists public.activation_attempts (
  id         bigserial primary key,
  device_id  text not null,
  client_ip  text,
  result     text not null,
  created_at timestamptz not null default now()
);
create index if not exists activation_attempts_device_idx on public.activation_attempts (device_id, created_at);
create index if not exists activation_attempts_ip_idx     on public.activation_attempts (client_ip, created_at);

create table if not exists public.admin_audit (
  id         bigserial primary key,
  actor      uuid default auth.uid(),
  action     text not null,
  license_id uuid,
  details    jsonb,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Notices, Q&A moderation, content packs
-- ---------------------------------------------------------------------------
create table if not exists public.notices (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(title) between 1 and 200),
  body         text not null check (char_length(body) between 1 and 5000),
  link_url     text,
  is_published boolean not null default false,
  published_at timestamptz,
  created_at   timestamptz not null default now()
);

create table if not exists public.questions (
  id          uuid primary key default gen_random_uuid(),
  question    text not null check (char_length(question) between 5 and 2000),
  asker_name  text check (asker_name is null or char_length(asker_name) <= 80),
  category    text check (category is null or char_length(category) <= 80),
  status      text not null default 'pending'
                check (status in ('pending', 'approved', 'rejected')),
  answer      text,
  answered_by text,
  answered_at timestamptz,
  created_at  timestamptz not null default now()
);

create table if not exists public.content_packs (
  id              uuid primary key default gen_random_uuid(),
  version         integer not null unique check (version > 0),
  title           text not null,
  description     text,
  download_url    text not null,
  sha256          text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  size_bytes      bigint,
  min_app_build   integer not null default 1,
  is_published    boolean not null default false,
  created_at      timestamptz not null default now()
);
