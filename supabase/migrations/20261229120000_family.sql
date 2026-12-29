-- Sirbna server: families, live locations, places, history and messages.
--
-- Rules this file enforces, whatever the app does:
--   * People only ever see their own family.
--   * The app can't write locations, history or messages directly. It calls the
--     functions below, which work out who is calling.
--   * While someone has paused sharing, their location isn't stored at all.
--   * History is kept for 30 days.

create schema if not exists private;
revoke all on schema private from public;

create table public.families (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 40),
  invite_code text not null unique,
  invite_expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

-- One row per person. A person belongs to one family at a time.
create table public.members (
  id uuid primary key references auth.users (id) on delete cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  lat double precision check (lat between -90 and 90),
  lng double precision check (lng between -180 and 180),
  battery smallint check (battery between 0 and 100),
  located_at timestamptz,
  paused_until timestamptz,
  joined_at timestamptz not null default now(),
  check ((lat is null) = (lng is null))
);
create index on public.members (family_id);

create table public.places (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  radius integer not null default 150 check (radius between 100 and 500),
  alerts boolean not null default true,
  created_at timestamptz not null default now()
);
create index on public.places (family_id);

-- Names are copied in, so history still reads well after a place is deleted.
create table public.events (
  id bigint generated always as identity primary key,
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  member_name text not null,
  place_name text not null,
  type text not null check (type in ('arrived', 'left')),
  alert boolean not null,
  created_at timestamptz not null default now()
);
create index on public.events (family_id, created_at desc);

create table public.messages (
  id bigint generated always as identity primary key,
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  member_name text not null,
  kind text not null check (kind in ('ask', 'reply', 'sos')),
  body text check (char_length(body) <= 80),
  lat double precision,
  lng double precision,
  created_at timestamptz not null default now()
);
create index on public.messages (family_id, created_at desc);

-- Who is currently inside which place. Only the functions use it.
create table private.presence (
  member_id uuid not null references public.members (id) on delete cascade,
  place_id uuid not null references public.places (id) on delete cascade,
  inside boolean not null,
  primary key (member_id, place_id)
);

-- Helpers -------------------------------------------------------------------

create function private.my_family() returns uuid
language sql stable security definer set search_path = '' as $$
  select family_id from public.members where id = auth.uid()
$$;

create function private.new_code() returns text
language sql volatile set search_path = '' as $$
  select upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10))
$$;

create function private.meters(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision
) returns double precision
language sql immutable set search_path = '' as $$
  select 12742000 * asin(least(1, sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2)
    + cos(radians(lat1)) * cos(radians(lat2))
      * power(sin(radians(lng2 - lng1) / 2), 2)
  )))
$$;

-- The caller's row, or an error if they aren't in a family.
create function private.me() returns public.members
language plpgsql stable security definer set search_path = '' as $$
declare
  found_member public.members;
begin
  select * into found_member from public.members where id = auth.uid();
  if not found then
    raise exception 'not_in_family';
  end if;
  return found_member;
end
$$;

-- What the app calls --------------------------------------------------------

create function public.create_family(family_name text, my_name text)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  new_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if private.my_family() is not null then
    raise exception 'already_in_family';
  end if;
  insert into public.families (name, invite_code, invite_expires_at)
  values (trim(family_name), private.new_code(), now() + interval '7 days')
  returning id into new_id;
  insert into public.members (id, family_id, name)
  values (auth.uid(), new_id, trim(my_name));
  return new_id;
end
$$;

create function public.join_family(code text, my_name text) returns uuid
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
  insert into public.members (id, family_id, name)
  values (auth.uid(), target, trim(my_name));
  return target;
end
$$;

-- A new code also stops the old one from working.
create function public.renew_invite() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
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

-- Leaving erases the person's data. The last one out erases the family's.
create function public.leave_family() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  perform 1 from public.families where id = me.family_id for update;
  delete from public.members where id = me.id;
  delete from public.families f
  where f.id = me.family_id
    and not exists (select 1 from public.members m where m.family_id = f.id);
end
$$;

create function public.update_location(
  new_lat double precision,
  new_lng double precision,
  new_battery integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  place public.places;
  was boolean;
  is_in boolean;
begin
  if me.paused_until > now() then
    return;
  end if;
  update public.members
  set lat = new_lat,
      lng = new_lng,
      battery = coalesce(new_battery, battery),
      located_at = now(),
      paused_until = null
  where id = me.id;

  for place in select * from public.places where family_id = me.family_id loop
    select p.inside into was from private.presence p
    where p.member_id = me.id and p.place_id = place.id;
    -- GPS drifts, so leaving takes 60 meters more than arriving.
    is_in := private.meters(new_lat, new_lng, place.lat, place.lng)
      <= place.radius + case when was then 60 else 0 end;
    insert into private.presence (member_id, place_id, inside)
    values (me.id, place.id, is_in)
    on conflict (member_id, place_id) do update set inside = excluded.inside;
    -- The first reading only records where the person is.
    if was is not null and was <> is_in then
      insert into public.events
        (family_id, member_id, member_name, place_name, type, alert)
      values (
        me.family_id, me.id, me.name, place.name,
        case when is_in then 'arrived' else 'left' end, place.alerts
      );
      delete from public.events
      where family_id = me.family_id
        and created_at < now() - interval '30 days';
    end if;
  end loop;
end
$$;

-- Pausing also erases the last location. Pass null to start sharing again.
create function public.pause_sharing(until timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if until is null or until <= now() then
    update public.members set paused_until = null where id = me.id;
    return;
  end if;
  update public.members
  set paused_until = until, lat = null, lng = null, located_at = null
  where id = me.id;
  delete from private.presence where member_id = me.id;
end
$$;

create function public.ask_where() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if exists (
    select 1 from public.messages
    where member_id = me.id and kind = 'ask'
      and created_at > now() - interval '20 seconds'
  ) then
    raise exception 'too_soon';
  end if;
  insert into public.messages (family_id, member_id, member_name, kind)
  values (me.family_id, me.id, me.name, 'ask');
  delete from public.messages
  where family_id = me.family_id and created_at < now() - interval '30 days';
end
$$;

create function public.send_reply(body text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  insert into public.messages (family_id, member_id, member_name, kind, body)
  values (me.family_id, me.id, me.name, 'reply', trim(send_reply.body));
end
$$;

-- Never limited and works while paused: pressing SOS shares this one location.
create function public.send_sos(
  at_lat double precision default null,
  at_lng double precision default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  insert into public.messages
    (family_id, member_id, member_name, kind, lat, lng)
  values (me.family_id, me.id, me.name, 'sos', at_lat, at_lng);
end
$$;

-- Who may see and do what ---------------------------------------------------

alter table public.families enable row level security;
alter table public.members enable row level security;
alter table public.places enable row level security;
alter table public.events enable row level security;
alter table public.messages enable row level security;
alter table private.presence enable row level security;

revoke all on public.families, public.members, public.places, public.events,
  public.messages from anon, authenticated;
grant select on public.families, public.members, public.places, public.events,
  public.messages to authenticated;
grant insert (family_id, name, lat, lng, radius, alerts)
  on public.places to authenticated;
grant update (name, lat, lng, radius, alerts) on public.places to authenticated;
grant delete on public.places to authenticated;

grant usage on schema private to authenticated;
revoke all on all functions in schema private from public;
grant execute on function private.my_family() to authenticated;

create policy "see my family" on public.families for select to authenticated
  using (id = (select private.my_family()));
create policy "see my family's people" on public.members for select
  to authenticated using (family_id = (select private.my_family()));
create policy "see my family's places" on public.places for select
  to authenticated using (family_id = (select private.my_family()));
create policy "add places to my family" on public.places for insert
  to authenticated with check (family_id = (select private.my_family()));
create policy "change my family's places" on public.places for update
  to authenticated using (family_id = (select private.my_family()))
  with check (family_id = (select private.my_family()));
create policy "delete my family's places" on public.places for delete
  to authenticated using (family_id = (select private.my_family()));
create policy "see my family's history" on public.events for select
  to authenticated using (
    family_id = (select private.my_family())
    and created_at > now() - interval '30 days'
  );
create policy "see my family's messages" on public.messages for select
  to authenticated using (
    family_id = (select private.my_family())
    and created_at > now() - interval '30 days'
  );

revoke all on function
  public.create_family(text, text), public.join_family(text, text),
  public.renew_invite(), public.leave_family(),
  public.update_location(double precision, double precision, integer),
  public.pause_sharing(timestamptz), public.ask_where(),
  public.send_reply(text), public.send_sos(double precision, double precision)
  from public, anon;
grant execute on function
  public.create_family(text, text), public.join_family(text, text),
  public.renew_invite(), public.leave_family(),
  public.update_location(double precision, double precision, integer),
  public.pause_sharing(timestamptz), public.ask_where(),
  public.send_reply(text), public.send_sos(double precision, double precision)
  to authenticated;

-- Live updates to the phones.
alter publication supabase_realtime
  add table public.members, public.places, public.events, public.messages;
