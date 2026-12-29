-- A return code that stays the same, and a week to undo the last one leaving.

-- When the last person leaves, the family can wait here to be taken back.
alter table public.families add column erase_at timestamptz;

-- A family that waits keeps its last person under an id that belongs to nobody,
-- so that phone is free to start or join another family meanwhile.
alter table public.members drop constraint members_id_fkey;

create function private.erase_closed() returns void
language sql security definer set search_path = '' as $$
  delete from public.families where erase_at <= now()
$$;
revoke all on function private.erase_closed() from public;

-- The code people keep for themselves. Made once.
create function private.kept_code(member uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  kept text;
begin
  select c.code into kept from private.return_codes c
  where c.member_id = member and c.expires_at is null;
  if kept is null then
    insert into private.return_codes (code, member_id)
    values (private.long_code(), member) returning code into kept;
  end if;
  return kept;
end
$$;
revoke all on function private.kept_code(uuid) from public;

create or replace function public.my_return_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  return private.kept_code(me.id);
end
$$;

-- For someone whose code was seen by others.
create function public.new_return_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  delete from private.return_codes where member_id = me.id;
  return private.kept_code(me.id);
end
$$;

-- With keep, the last person's family waits a week, and this returns the code
-- that brings it back. Otherwise what was theirs is erased right away.
drop function public.leave_family();
create function public.leave_family(keep boolean default false) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  kept text;
begin
  perform private.erase_closed();
  perform 1 from public.families where id = me.family_id for update;
  if keep and not exists (
    select 1 from public.members where family_id = me.family_id and id <> me.id
  ) then
    kept := private.kept_code(me.id);
    delete from private.presence where member_id = me.id;
    update public.members
    set id = gen_random_uuid(), lat = null, lng = null, located_at = null
    where id = me.id;
    update public.families
    set erase_at = now() + interval '7 days', invite_expires_at = now()
    where id = me.family_id;
    return kept;
  end if;
  delete from public.members where id = me.id;
  delete from public.families f
  where f.id = me.family_id
    and not exists (select 1 from public.members m where m.family_id = f.id);
  if exists (select 1 from public.families where id = me.family_id) then
    perform private.keep_an_admin(me.family_id);
    perform private.note(me.family_id, null, me.name, 'left', null);
  end if;
  return null;
end
$$;

create or replace function public.rejoin_family(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  old_id uuid;
  back public.members;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if private.my_family() is not null then
    raise exception 'already_in_family';
  end if;
  perform private.erase_closed();
  select c.member_id into old_id from private.return_codes c
  where c.code = upper(regexp_replace(rejoin_family.code, '[^0-9A-Za-z]', '', 'g'))
    and (c.expires_at is null or c.expires_at > now())
  for update;
  if old_id is null then
    raise exception 'bad_code';
  end if;
  update public.members set id = auth.uid(), lat = null, lng = null,
    located_at = null
  where id = old_id returning * into back;
  -- A code that someone else made works once. Their own stays the same, so
  -- what they wrote down keeps working.
  delete from private.return_codes
  where member_id = back.id and expires_at is not null;
  delete from private.presence where member_id = back.id;
  update public.families
  set erase_at = null, invite_code = private.new_code(),
      invite_expires_at = now() + interval '7 days'
  where id = back.family_id and erase_at is not null;
  perform private.note(back.family_id, back.id, back.name, 'returned', null);
  return back.family_id;
end
$$;

revoke all on function
  public.leave_family(boolean), public.new_return_code() from public, anon;
grant execute on function
  public.leave_family(boolean), public.new_return_code() to authenticated;

-- Places --------------------------------------------------------------------

-- A new or moved place starts from where everyone is, so the very next arrival
-- counts. Without this, the first reading after it was only a starting point.
create or replace function private.forget_presence() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.presence where place_id = new.id;
  insert into private.presence (member_id, place_id, inside)
  select m.id, new.id,
    private.meters(m.lat, m.lng, new.lat, new.lng) <= new.radius
  from public.members m
  where m.family_id = new.family_id and m.lat is not null
    and m.located_at > now() - interval '1 hour';
  return new;
end
$$;
create trigger place_added after insert on public.places
  for each row execute function private.forget_presence();

-- Erases on time where the server can keep time.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule(
      'erase-closed-families', '17 * * * *', 'select private.erase_closed()'
    );
  end if;
end
$$;
