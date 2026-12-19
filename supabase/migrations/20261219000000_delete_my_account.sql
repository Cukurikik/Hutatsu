-- B16: in-app account deletion.
--
-- Contract used by SupabaseAccountRemote:
--   select public.delete_my_account(p_dry_run => true);   -- preflight
--   select public.delete_my_account(p_dry_run => false);  -- delete
-- Returns true only for a signed-in caller and deletes ONLY the
-- caller's own rows (auth.uid()), never a parameterised user id.
-- The app never carries a service-role key; this SECURITY DEFINER
-- function is the only deletion path.
--
-- Cascade coverage (audited against supabase/migrations):
--   * FK on delete cascade from auth.users: profiles, sync_items,
--     sync_user_state, sync_mutations, profile_sync_leases.
--   * Legacy tables keyed by user_key text (no FK) are deleted
--     explicitly below, as are watch_rooms (host_key) and
--     tv_pairings (app_user_id). Each delete is guarded by
--     to_regclass so a project missing a legacy table still works.
--   * keepalive_state holds no user data. sync_private bridge
--     journals are server-side migration bookkeeping, not user
--     content; they are intentionally untouched.
-- Synced collections are tombstoned by the client before this runs;
-- the tombstone rows then cascade away with the auth user, which is
-- safe because no session for the deleted account can resurrect
-- them.

create or replace function public.delete_my_account(
  p_dry_run boolean default false
)
returns boolean
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid := auth.uid();
  legacy_table text;
begin
  if uid is null then
    return false;
  end if;
  if p_dry_run then
    return true;
  end if;

  foreach legacy_table in array array[
    'mylist',
    'history',
    'backups',
    'reading_history',
    'viewer_profiles',
    'profile_mylist',
    'profile_history',
    'profile_reading_history',
    'profile_list_categories',
    'profile_mylist_categories',
    'mylist_sync_clock',
    'mylist_sync_tombstones',
    'series_groups',
    'subscriptions',
    'notifications'
  ]
  loop
    if to_regclass('public.' || legacy_table) is not null then
      execute format(
        'delete from public.%I where user_key = $1', legacy_table
      ) using uid::text;
    end if;
  end loop;

  if to_regclass('public.watch_rooms') is not null then
    delete from public.watch_rooms where host_key = uid::text;
  end if;
  if to_regclass('public.tv_pairings') is not null then
    delete from public.tv_pairings where app_user_id = uid::text;
  end if;

  delete from public.profiles where id = uid;
  delete from auth.users where id = uid;
  return true;
end;
$$;

revoke all on function public.delete_my_account(boolean) from public;
revoke all on function public.delete_my_account(boolean) from anon;
grant execute on function public.delete_my_account(boolean)
  to authenticated;
