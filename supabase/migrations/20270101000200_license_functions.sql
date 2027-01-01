-- License activation, payment marking and admin operations.

-- Unambiguous activation code, e.g. WB-7KQ4-M9XD (no 0/O/1/I/L).
create or replace function public.generate_activation_code()
returns text
language plpgsql
volatile
set search_path = public, extensions
as $$
declare
  alphabet constant text := '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
  bytes bytea := extensions.gen_random_bytes(8);
  code  text := '';
  i     int;
begin
  for i in 0..7 loop
    code := code || substr(alphabet, (get_byte(bytes, i) % length(alphabet)) + 1, 1);
  end loop;
  return 'WB-' || substr(code, 1, 4) || '-' || substr(code, 5, 4);
end;
$$;

create or replace function public.normalize_code(p_code text)
returns text
language sql
immutable
as $$
  select upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
$$;

-- ---------------------------------------------------------------------------
-- activate_license: atomic 1-device binding.
-- Returns jsonb {status, license_id?, bound_at?} where status is one of
--   invalid_code | unpaid | bound | already_bound | device_mismatch | revoked | rate_limited
-- ---------------------------------------------------------------------------
create or replace function public.activate_license(
  p_code      text,
  p_device_id text,
  p_client_ip text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code    text := public.normalize_code(p_code);
  v_license public.app_licenses%rowtype;
  v_result  text;
  v_recent  int;
begin
  if p_device_id is null or char_length(p_device_id) not between 16 and 128 then
    return jsonb_build_object('status', 'invalid_device');
  end if;

  select count(*) into v_recent
    from public.activation_attempts
   where result = 'invalid_code'
     and created_at > now() - interval '1 hour'
     and (device_id = p_device_id or (p_client_ip is not null and client_ip = p_client_ip));
  if v_recent >= 20 then
    return jsonb_build_object('status', 'rate_limited');
  end if;

  select * into v_license
    from public.app_licenses
   where v_code <> ''
     and (upper(phone_or_code) = v_code or upper(tx_ref) = v_code)
   order by created_at
   limit 1
   for update;

  if not found then
    v_result := 'invalid_code';
  elsif v_license.status = 'revoked' then
    v_result := 'revoked';
  elsif v_license.status <> 'paid' then
    v_result := 'unpaid';
  elsif v_license.device_id is null then
    update public.app_licenses
       set device_id = p_device_id, bound_at = now()
     where id = v_license.id
     returning * into v_license;
    v_result := 'bound';
  elsif v_license.device_id = p_device_id then
    v_result := 'already_bound';
  else
    v_result := 'device_mismatch';
  end if;

  insert into public.activation_attempts (device_id, client_ip, result)
  values (p_device_id, p_client_ip, v_result);

  if v_result in ('bound', 'already_bound') then
    return jsonb_build_object(
      'status', v_result,
      'license_id', v_license.id,
      'bound_at', v_license.bound_at
    );
  end if;
  return jsonb_build_object('status', v_result);
end;
$$;

-- ---------------------------------------------------------------------------
-- create_license_order: called by the `create-order` Edge Function before
-- Chapa checkout. Creates a pending license with a server-generated tx_ref
-- and activation code.
-- ---------------------------------------------------------------------------
create or replace function public.create_license_order(p_phone text, p_device_id text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_price   numeric;
  v_code    text;
  v_tx_ref  text;
  v_pending int;
begin
  if p_device_id is null or char_length(p_device_id) not between 16 and 128 then
    raise exception 'invalid device id' using errcode = '22023';
  end if;
  if p_phone is null or p_phone !~ '^\+?[0-9]{9,13}$' then
    raise exception 'invalid phone number' using errcode = '22023';
  end if;

  select count(*) into v_pending
    from public.app_licenses
   where status = 'pending'
     and note = 'device:' || p_device_id
     and created_at > now() - interval '1 day';
  if v_pending >= 5 then
    raise exception 'too many pending orders for this device' using errcode = '54000';
  end if;

  select (value #>> '{}')::numeric into v_price from public.app_settings where key = 'price_etb';
  v_tx_ref := 'wb-' || encode(extensions.gen_random_bytes(12), 'hex');

  loop
    v_code := public.generate_activation_code();
    exit when not exists (select 1 from public.app_licenses where phone_or_code = v_code);
  end loop;

  insert into public.app_licenses (tx_ref, phone_or_code, status, source, phone, amount_etb, note)
  values (v_tx_ref, v_code, 'pending', 'chapa', p_phone, v_price, 'device:' || p_device_id);

  return jsonb_build_object(
    'tx_ref', v_tx_ref,
    'activation_code', v_code,
    'amount', v_price,
    'currency', 'ETB'
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- mark_license_paid: idempotent; called only after server-side Chapa
-- verification (webhook or verify-payment Edge Function).
-- ---------------------------------------------------------------------------
create or replace function public.mark_license_paid(
  p_tx_ref    text,
  p_amount    numeric,
  p_reference text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype;
begin
  select * into v_license from public.app_licenses where tx_ref = p_tx_ref for update;
  if not found then
    return jsonb_build_object('status', 'unknown_tx_ref');
  end if;
  if v_license.status = 'revoked' then
    return jsonb_build_object('status', 'revoked');
  end if;
  if v_license.status = 'paid' then
    return jsonb_build_object('status', 'already_paid', 'activation_code', v_license.phone_or_code);
  end if;
  if v_license.amount_etb is not null and p_amount < v_license.amount_etb then
    return jsonb_build_object('status', 'amount_mismatch');
  end if;

  update public.app_licenses
     set status = 'paid', paid_at = now(), payment_reference = p_reference
   where id = v_license.id;

  return jsonb_build_object('status', 'paid', 'activation_code', v_license.phone_or_code);
end;
$$;

-- ---------------------------------------------------------------------------
-- license_status: used by the periodic online re-verification.
-- ---------------------------------------------------------------------------
create or replace function public.license_status(p_license_id uuid, p_device_id text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case
           when l.id is null then 'invalid_code'
           when l.status = 'revoked' then 'revoked'
           when l.status <> 'paid' then 'unpaid'
           when l.device_id is distinct from p_device_id then 'device_mismatch'
           else 'already_bound'
         end
    from (select 1) dummy
    left join public.app_licenses l on l.id = p_license_id;
$$;

-- ---------------------------------------------------------------------------
-- Device reset requests (self-service, moderated by an admin).
-- ---------------------------------------------------------------------------
create or replace function public.request_device_reset(
  p_code          text,
  p_new_device_id text,
  p_reason        text default null
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype;
  v_open    int;
begin
  if p_new_device_id is null or char_length(p_new_device_id) not between 16 and 128 then
    return 'invalid_device';
  end if;
  select * into v_license from public.app_licenses
   where upper(phone_or_code) = public.normalize_code(p_code)
      or upper(tx_ref) = public.normalize_code(p_code)
   limit 1;
  if not found then
    return 'invalid_code';
  end if;
  if v_license.status <> 'paid' then
    return 'unpaid';
  end if;
  if v_license.device_id is null or v_license.device_id = p_new_device_id then
    return 'not_needed';
  end if;
  select count(*) into v_open from public.device_reset_requests
   where license_id = v_license.id and status = 'pending';
  if v_open >= 1 then
    return 'already_requested';
  end if;
  insert into public.device_reset_requests (license_id, new_device_id, reason)
  values (v_license.id, p_new_device_id, left(p_reason, 500));
  return 'requested';
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin operations (admins via the admin web page, or the SQL Editor).
-- ---------------------------------------------------------------------------
create or replace function public.assert_privileged()
returns void
language plpgsql
stable
as $$
begin
  if not public.is_privileged() then
    raise exception 'admin privileges required' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.admin_find_license(p_code text)
returns public.app_licenses
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype;
begin
  perform public.assert_privileged();
  select * into v_license from public.app_licenses
   where upper(phone_or_code) = public.normalize_code(p_code)
      or upper(tx_ref) = public.normalize_code(p_code)
      or phone = p_code
   order by created_at desc
   limit 1
   for update;
  if not found then
    raise exception 'license not found for %', p_code using errcode = 'P0002';
  end if;
  return v_license;
end;
$$;

-- Manual receipt / office payment: issues a new paid activation code.
create or replace function public.admin_create_manual_code(
  p_phone     text default null,
  p_amount    numeric default null,
  p_note      text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_code text;
  v_id   uuid;
begin
  perform public.assert_privileged();
  loop
    v_code := public.generate_activation_code();
    exit when not exists (select 1 from public.app_licenses where phone_or_code = v_code);
  end loop;
  insert into public.app_licenses (tx_ref, phone_or_code, status, source, phone, amount_etb, paid_at, note)
  values ('manual-' || lower(replace(v_code, '-', '')), v_code, 'paid', 'manual', p_phone, p_amount, now(), p_note)
  returning id into v_id;
  insert into public.admin_audit (action, license_id, details)
  values ('create_manual_code', v_id, jsonb_build_object('phone', p_phone, 'amount', p_amount, 'note', p_note));
  return jsonb_build_object('activation_code', v_code, 'license_id', v_id);
end;
$$;

create or replace function public.admin_mark_paid(p_code text, p_note text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype := public.admin_find_license(p_code);
begin
  if v_license.status = 'paid' then
    return 'already_paid';
  end if;
  update public.app_licenses
     set status = 'paid', paid_at = now(), revoked_at = null,
         note = coalesce(p_note, note)
   where id = v_license.id;
  insert into public.payment_events (tx_ref, source, verified, payload)
  values (v_license.tx_ref, 'admin', true, jsonb_build_object('note', p_note));
  insert into public.admin_audit (action, license_id, details)
  values ('mark_paid', v_license.id, jsonb_build_object('note', p_note));
  return 'paid';
end;
$$;

create or replace function public.admin_revoke_license(p_code text, p_reason text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype := public.admin_find_license(p_code);
begin
  update public.app_licenses
     set status = 'revoked', revoked_at = now()
   where id = v_license.id;
  insert into public.admin_audit (action, license_id, details)
  values ('revoke', v_license.id, jsonb_build_object('reason', p_reason));
  return 'revoked';
end;
$$;

-- Clears the device binding so the next activation binds the new phone.
create or replace function public.admin_reset_device(p_code text, p_reason text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_license public.app_licenses%rowtype := public.admin_find_license(p_code);
begin
  update public.app_licenses
     set device_id = null, bound_at = null
   where id = v_license.id;
  insert into public.admin_audit (action, license_id, details)
  values ('reset_device', v_license.id,
          jsonb_build_object('previous_device_id', v_license.device_id, 'reason', p_reason));
  return 'reset';
end;
$$;

create or replace function public.admin_resolve_reset_request(p_request_id uuid, p_approve boolean)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req public.device_reset_requests%rowtype;
  v_prev text;
begin
  perform public.assert_privileged();
  select * into v_req from public.device_reset_requests where id = p_request_id for update;
  if not found or v_req.status <> 'pending' then
    return 'not_pending';
  end if;
  if p_approve then
    select device_id into v_prev from public.app_licenses where id = v_req.license_id for update;
    update public.app_licenses set device_id = null, bound_at = null where id = v_req.license_id;
    insert into public.admin_audit (action, license_id, details)
    values ('reset_device', v_req.license_id,
            jsonb_build_object('previous_device_id', v_prev, 'request_id', v_req.id,
                               'new_device_id', v_req.new_device_id));
  end if;
  update public.device_reset_requests
     set status = case when p_approve then 'approved' else 'rejected' end,
         resolved_at = now(), resolved_by = auth.uid()
   where id = v_req.id;
  return case when p_approve then 'approved' else 'rejected' end;
end;
$$;
