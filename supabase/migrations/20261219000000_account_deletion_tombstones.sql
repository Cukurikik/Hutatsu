-- Account deletion tombstones (in-app delete account).
--
-- When a user deletes their account, the delete-account Edge
-- Function writes a tombstone FIRST, then deletes the user's
-- rows, then deletes the auth user. The tombstone closes the
-- resurrection window: a queued sync push from another device
-- (or a retry of this one) that lands while deletion is in
-- flight — or after a partial failure left the auth user
-- alive — is refused by trigger instead of recreating rows
-- for an account the owner already deleted.
--
-- Access model: RLS enabled, NO policies, grants revoked from
-- public/anon/authenticated. Only the service role (Edge
-- Function) can read or write tombstones. The email is stored
-- only as a SHA-256 hash so support can recognise a repeat
-- deletion request without keeping the deleted address.

create table if not exists public.account_tombstones (
  user_id uuid primary key,
  email_hash text not null check (email_hash ~ '^[0-9a-f]{64}$'),
  deleted_at timestamptz not null default now()
);

alter table public.account_tombstones enable row level security;
revoke all on public.account_tombstones from public, anon, authenticated;

-- Guard: refuse sync writes for a tombstoned account. Runs as
-- the table owner via trigger; the function only reads the
-- tombstone table and raises, it never writes.
create or replace function public.reject_tombstoned_sync_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.account_tombstones t
    where t.user_id = new.user_id
  ) then
    raise exception 'account_deleted' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.reject_tombstoned_sync_write()
  from public, anon, authenticated;

drop trigger if exists sync_items_reject_tombstoned on public.sync_items;
create trigger sync_items_reject_tombstoned
  before insert or update on public.sync_items
  for each row execute function public.reject_tombstoned_sync_write();

drop trigger if exists sync_mutations_reject_tombstoned
  on public.sync_mutations;
create trigger sync_mutations_reject_tombstoned
  before insert or update on public.sync_mutations
  for each row execute function public.reject_tombstoned_sync_write();
