-- Roles between admin and member, and for children, with rights that an admin
-- can change for each person.
--
--   admin   everything, always
--   deputy  helps to run the family
--   member  as everybody was until now
--   child   can't change what belongs to the whole family
--
-- Everyone sees their own rights in the app, and a change is told in the chat.

alter table public.members
  drop constraint members_role_check,
  add constraint members_role_check
    check (role in ('admin', 'deputy', 'member', 'child')),
  -- Null for what comes with the role.
  add column rights text[] check (
    rights <@ array['places', 'invite', 'checks', 'meet', 'messages',
      'people', 'family', 'leave']
  );

create function private.role_rights(role text) returns text[]
language sql immutable set search_path = '' as $$
  select case role
    when 'deputy' then array['places', 'invite', 'checks', 'meet', 'messages', 'people', 'family']
    when 'child' then array['meet']
    else array['places', 'invite', 'checks', 'meet']
  end
$$;

create function private.can(who public.members, wanted text) returns boolean
language sql immutable set search_path = '' as $$
  select who.role = 'admin'
    or (wanted = 'leave' and who.role <> 'child')
    or wanted = any (coalesce(who.rights, private.role_rights(who.role)))
$$;

create function private.require(wanted text) returns public.members
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if not private.can(me, wanted) then
    raise exception 'not_allowed';
  end if;
  return me;
end
$$;

-- For the rules on tables that the app writes itself.
create function private.i_can(wanted text) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((
    select private.can(m, wanted) from public.members m
    where m.id = (select auth.uid())
  ), false)
$$;

-- A new role starts with its own rights.
create function private.new_role() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.rights := null;
  return new;
end
$$;
create trigger role_changed before update of role on public.members
  for each row when (old.role is distinct from new.role)
  execute function private.new_role();

drop policy "add places to my family" on public.places;
drop policy "change my family's places" on public.places;
drop policy "delete my family's places" on public.places;
create policy "add places to my family" on public.places for insert
  to authenticated with check (
    family_id = (select private.my_family()) and (select private.i_can('places'))
  );
create policy "change my family's places" on public.places for update
  to authenticated using (
    family_id = (select private.my_family()) and (select private.i_can('places'))
  ) with check (family_id = (select private.my_family()));
create policy "delete my family's places" on public.places for delete
  to authenticated using (
    family_id = (select private.my_family()) and (select private.i_can('places'))
  );

-- Roles and rights ----------------------------------------------------------

create function public.set_role(member uuid, new_role text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
  target public.members;
begin
  if new_role = 'admin' then
    perform public.set_admin(member, true);
    return;
  end if;
  if new_role is null or new_role not in ('deputy', 'member', 'child') then
    raise exception 'bad_role';
  end if;
  select * into target from public.members
  where id = member and family_id = me.family_id;
  if target.id is null then
    raise exception 'not_in_family';
  end if;
  if target.role = new_role then
    return;
  end if;
  if target.role = 'admin' then
    -- Checks that another admin stays, and says so.
    perform public.set_admin(member, false);
    if new_role = 'member' then
      return;
    end if;
  end if;
  update public.members set role = new_role where id = member;
  perform private.note(
    me.family_id, me.id, me.name, 'role_' || new_role, target.name
  );
end
$$;

-- Null brings back what comes with the role.
create function public.set_rights(member uuid, new_rights text[]) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
  target public.members;
begin
  select * into target from public.members
  where id = member and family_id = me.family_id;
  if target.id is null then
    raise exception 'not_in_family';
  end if;
  if target.role = 'admin' then
    raise exception 'not_allowed';
  end if;
  update public.members set rights = new_rights where id = member;
  -- Several switches in a row are one piece of news.
  if not exists (
    select 1 from public.messages
    where family_id = me.family_id and kind = 'system' and body = 'rights'
      and extra = target.name and created_at > now() - interval '10 minutes'
  ) then
    perform private.note(me.family_id, me.id, me.name, 'rights', target.name);
  end if;
end
$$;

revoke all on function
  private.role_rights(text), private.can(public.members, text),
  private.require(text), private.i_can(text), private.new_role(),
  public.set_role(uuid, text), public.set_rights(uuid, text[]) from public;
grant execute on function private.i_can(text),
  public.set_role(uuid, text), public.set_rights(uuid, text[]) to authenticated;

-- As before, with the right that each now needs ------------------------------

create or replace function private.keep_an_admin(family uuid)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  next public.members;
begin
  update public.members set role = 'admin'
  where id = (
    select id from public.members where family_id = family
    order by array_position(array['admin', 'deputy', 'member', 'child'], role),
      joined_at, id limit 1
  ) and not exists (
    select 1 from public.members where family_id = family and role = 'admin'
  ) returning * into next;
  if next.id is not null then
    perform private.note(family, next.id, next.name, 'admin_on', next.name);
  end if;
end
$$;

create or replace function public.delete_check(check_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('checks');
begin
  delete from public.checks where id = check_id and family_id = me.family_id;
end
$$;

create or replace function public.delete_message(message bigint)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.me();
begin
  update public.direct
  set body = null, lat = null, lng = null, deleted_at = now(),
      sender_emoji = null, receiver_emoji = null
  where id = message and sender = me.id;
  if found then
    delete from private.direct_media where message_id = message;
    return;
  end if;
  update public.messages
  set body = null, lat = null, lng = null, deleted_at = now()
  where id = message and family_id = me.family_id
    and kind in ('text', 'location')
    and (member_id = me.id or private.can(me, 'messages'));
  if not found then
    raise exception 'not_yours';
  end if;
  delete from public.reactions where message_id = message;
end
$$;

create or replace function public.end_meetup()
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.me();
  gone public.meetups;
begin
  delete from public.meetups
  where family_id = me.family_id
    and (made_by = me.id or made_by is null or me.role in ('admin', 'deputy')
      or expires_at < now())
  returning * into gone;
  if gone.family_id is null then
    if exists (select 1 from public.meetups where family_id = me.family_id) then
      raise exception 'not_yours';
    end if;
    return;
  end if;
  if gone.expires_at > now() then
    perform private.note(me.family_id, me.id, me.name, 'meet_off', gone.name);
  end if;
end
$$;

create or replace function public.leave_family(keep boolean DEFAULT false)
 returns text
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('leave');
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

create or replace function public.make_return_code(member uuid)
 returns text
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.me();
  target public.members;
  made text;
begin
  select * into target from public.members
  where id = member and family_id = me.family_id;
  if target.id is null then
    raise exception 'not_in_family';
  end if;
  if me.role = 'child' and not private.can(me, 'people') then
    raise exception 'not_allowed';
  end if;
  if target.role in ('admin', 'deputy') and me.role <> 'admin' and exists (
    select 1 from public.members
    where family_id = me.family_id and role = 'admin' and id <> target.id
  ) then
    raise exception 'admin_only';
  end if;
  delete from private.return_codes
  where member_id = target.id and expires_at is not null;
  insert into private.return_codes (code, member_id, expires_at)
  values (private.long_code(), target.id, now() + interval '1 day')
  returning code into made;
  perform private.note(me.family_id, me.id, me.name, 'return_code', target.name);
  return made;
end
$$;

create or replace function public.remove_member(member uuid)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('people');
  gone text;
begin
  if member = me.id then
    raise exception 'not_yourself';
  end if;
  if me.role <> 'admin' and exists (
    select 1 from public.members
    where id = member and role in ('admin', 'deputy')
  ) then
    raise exception 'admin_only';
  end if;
  delete from public.members where id = member and family_id = me.family_id
  returning name into gone;
  if gone is null then
    raise exception 'not_in_family';
  end if;
  update public.families
  set invite_code = private.new_code(),
      invite_expires_at = now() + interval '7 days'
  where id = me.family_id;
  perform private.note(me.family_id, me.id, me.name, 'removed', gone);
end
$$;

create or replace function public.rename_family(new_name text)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('family');
begin
  update public.families set name = trim(new_name) where id = me.family_id;
  perform private.note(me.family_id, me.id, me.name, 'renamed', trim(new_name));
end
$$;

create or replace function public.renew_invite()
 returns text
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('invite');
  new_invite text;
begin
  update public.families
  set invite_code = private.new_code(),
      invite_expires_at = now() + interval '7 days'
  where id = me.family_id
  returning invite_code into new_invite;
  return new_invite;
end
$$;

create or replace function public.save_check(member uuid, place uuid, due_time text, on_days integer[], time_zone text, check_id uuid DEFAULT NULL::uuid)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('checks');
  here timestamp;
begin
  begin
    here := now() at time zone time_zone;
  exception when others then
    raise exception 'bad_time';
  end;
  if not exists (
    select 1 from public.members where id = member and family_id = me.family_id
  ) or not exists (
    select 1 from public.places where id = place and family_id = me.family_id
  ) then
    raise exception 'not_in_family';
  end if;
  if check_id is null then
    if (select count(*) from public.checks where family_id = me.family_id) >= 30
    then
      raise exception 'too_many';
    end if;
    insert into public.checks
      (family_id, member_id, place_id, due, days, zone, last_day)
    values (
      me.family_id, member, place, due_time::time, on_days::smallint[],
      time_zone,
      -- One for a time that has passed starts with the next day.
      case when here::time >= due_time::time then here::date end
    );
  else
    update public.checks set
      member_id = member, place_id = place, due = due_time::time,
      days = on_days::smallint[], zone = time_zone,
      last_day = case when here::time >= due_time::time then here::date end
    where id = check_id and family_id = me.family_id;
  end if;
end
$$;

create or replace function public.set_meetup(to_name text, to_lat double precision, to_lng double precision, meet_time timestamp with time zone DEFAULT NULL::timestamp with time zone)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('meet');
begin
  if meet_time < now() - interval '5 minutes'
      or meet_time > now() + interval '7 days' then
    raise exception 'bad_time';
  end if;
  delete from public.meetups where family_id = me.family_id;
  insert into public.meetups
    (family_id, name, lat, lng, meet_at, made_by, expires_at)
  values (
    me.family_id, trim(to_name), to_lat, to_lng, meet_time, me.id,
    coalesce(meet_time, now()) + interval '4 hours'
  );
  insert into public.meet_answers values (me.id, me.family_id, true);
  -- The time travels with the name, so each phone words it itself.
  perform private.note(
    me.family_id, me.id, me.name, 'meet',
    trim(to_name) || '|' || coalesce(extract(epoch from meet_time)::bigint::text, '')
  );
end
$$;

create or replace function public.set_speed_limit(km integer)
 returns void
 language plpgsql
 security definer
 set search_path = ''
as $$
declare
  me public.members := private.require('family');
begin
  update public.families set speed_limit = km where id = me.family_id;
end
$$;
