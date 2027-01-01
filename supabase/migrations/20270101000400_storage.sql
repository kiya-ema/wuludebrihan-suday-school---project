-- Public Storage buckets for Mezmur audio, content packs and announcement images.
-- Skipped automatically on plain Postgres (CI) where the storage schema is absent.
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public)
    values ('mezmur-audio', 'mezmur-audio', true),
           ('content-packs', 'content-packs', true),
           ('announcements', 'announcements', true)
    on conflict (id) do nothing;

    execute $p$drop policy if exists "wb admins manage public buckets" on storage.objects$p$;
    execute $p$
      create policy "wb admins manage public buckets" on storage.objects
        for all to authenticated
        using (bucket_id in ('mezmur-audio', 'content-packs', 'announcements') and public.is_admin())
        with check (bucket_id in ('mezmur-audio', 'content-packs', 'announcements') and public.is_admin())
    $p$;
  end if;
end;
$$;
