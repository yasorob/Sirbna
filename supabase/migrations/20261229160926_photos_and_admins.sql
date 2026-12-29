-- A photo for each person, that only their family can see.
--
-- It has its own table because the app reads the members again each time
-- someone moves. members.photo_at tells it when a photo is worth reading.

alter table public.members add column photo_at timestamptz;

create table public.photos (
  member_id uuid primary key references public.members (id)
    on delete cascade on update cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  -- A small square JPEG in base64. The app makes it about 320 pixels wide.
  jpeg text not null check (
    char_length(jpeg) <= 120000 and jpeg ~ '^/9j/[A-Za-z0-9+/]+={0,2}$'
  )
);
create index on public.photos (family_id);

alter table public.photos enable row level security;
revoke all on public.photos from anon, authenticated;
grant select on public.photos to authenticated;
create policy "see my family's photos" on public.photos for select
  to authenticated using (family_id = (select private.my_family()));

-- Everyone sets their own photo. Null takes it away.
create function public.set_photo(photo text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if photo is null then
    delete from public.photos where member_id = me.id;
  else
    insert into public.photos (member_id, family_id, jpeg)
    values (me.id, me.family_id, photo)
    on conflict (member_id) do update set jpeg = excluded.jpeg;
  end if;
  update public.members
  set photo_at = case when photo is null then null else clock_timestamp() end
  where id = me.id;
end
$$;
revoke all on function public.set_photo(text) from public, anon;
grant execute on function public.set_photo(text) to authenticated;

-- Admins --------------------------------------------------------------------

-- When the last admin leaves, the one who has been here longest takes over,
-- and the family is told.
create or replace function private.keep_an_admin(family uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  next public.members;
begin
  update public.members set role = 'admin'
  where id = (
    select id from public.members where family_id = family
    order by joined_at, id limit 1
  ) and not exists (
    select 1 from public.members where family_id = family and role = 'admin'
  ) returning * into next;
  if next.id is not null then
    perform private.note(family, next.id, next.name, 'admin_on', next.name);
  end if;
end
$$;

-- An admin can step down, but never the only one: they pick another first.
create or replace function public.set_admin(member uuid, is_admin boolean)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
  target public.members;
begin
  -- The lock keeps two admins from demoting each other at once.
  perform 1 from public.families where id = me.family_id for update;
  me := private.require_admin();
  select * into target from public.members
  where id = member and family_id = me.family_id;
  if target.id is null then
    raise exception 'not_in_family';
  end if;
  if (target.role = 'admin') = is_admin then
    return;
  end if;
  if not is_admin and not exists (
    select 1 from public.members
    where family_id = me.family_id and role = 'admin' and id <> member
  ) then
    raise exception 'last_admin';
  end if;
  update public.members
  set role = case when is_admin then 'admin' else 'member' end
  where id = member;
  perform private.note(
    me.family_id, me.id, me.name,
    case when is_admin then 'admin_on' else 'admin_off' end, target.name
  );
end
$$;

-- Whoever has a return code becomes that person. So a code for an admin comes
-- from another admin. Only a family with a single admin has to let anyone make
-- it, or that admin could never come back.
create or replace function public.make_return_code(member uuid) returns text
language plpgsql security definer set search_path = '' as $$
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
  if target.role = 'admin' and me.role <> 'admin' and exists (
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

-- Joining ------------------------------------------------------------------

-- Someone who deleted the app may join with an invite instead of their return
-- code, and would then be in the family twice. Their own name gives it away.
create or replace function public.join_family(code text, my_name text)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  target uuid;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if private.my_family() is not null then
    raise exception 'already_in_family';
  end if;
  -- The lock keeps two people from taking the last seat at once.
  select id into target from public.families
  where invite_code = upper(trim(code)) and invite_expires_at > now()
  for update;
  if target is null then
    raise exception 'bad_code';
  end if;
  if (select count(*) from public.members where family_id = target) >= 20 then
    raise exception 'family_full';
  end if;
  if exists (
    select 1 from public.members
    where family_id = target and lower(trim(name)) = lower(trim(my_name))
  ) then
    raise exception 'name_taken';
  end if;
  insert into public.members (id, family_id, name, last_read)
  values (
    auth.uid(), target, trim(my_name),
    (select coalesce(max(id), 0) from public.messages where family_id = target)
  );
  perform private.note(target, auth.uid(), trim(my_name), 'joined', null);
  return target;
end
$$;
