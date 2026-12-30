-- Trips, meeting points, "didn't arrive" alerts, day routes with driving, and
-- photos and voice notes in the chat.

-- On my way -----------------------------------------------------------------

-- One trip per person. The row goes when they arrive.
create table public.trips (
  member_id uuid primary key references public.members (id)
    on delete cascade on update cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  radius integer not null check (radius between 50 and 500),
  start_lat double precision,
  start_lng double precision,
  started_at timestamptz not null default now()
);
create index on public.trips (family_id);

create function public.start_trip(
  to_name text, to_lat double precision, to_lng double precision,
  to_radius integer default 120
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if me.paused_until > now() then
    raise exception 'paused';
  end if;
  if me.lat is not null and me.located_at > now() - interval '10 minutes'
      and private.meters(me.lat, me.lng, to_lat, to_lng) <= to_radius then
    raise exception 'already_there';
  end if;
  insert into public.trips
    (member_id, family_id, name, lat, lng, radius, start_lat, start_lng)
  values (
    me.id, me.family_id, trim(to_name), to_lat, to_lng, to_radius, me.lat, me.lng
  )
  on conflict (member_id) do update set
    name = excluded.name, lat = excluded.lat, lng = excluded.lng,
    radius = excluded.radius, start_lat = excluded.start_lat,
    start_lng = excluded.start_lng, started_at = now();
  perform private.note(me.family_id, me.id, me.name, 'going', trim(to_name));
end
$$;

create function public.stop_trip() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  gone text;
begin
  delete from public.trips where member_id = me.id returning name into gone;
  if gone is not null then
    perform private.note(me.family_id, me.id, me.name, 'going_off', gone);
  end if;
end
$$;

-- Meeting point -------------------------------------------------------------

create table public.meetups (
  family_id uuid primary key references public.families (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 60),
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  -- Null for as soon as possible.
  meet_at timestamptz,
  made_by uuid references public.members (id)
    on delete set null on update cascade,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create table public.meet_answers (
  member_id uuid primary key references public.members (id)
    on delete cascade on update cascade,
  family_id uuid not null references public.meetups (family_id)
    on delete cascade,
  coming boolean not null
);
create index on public.meet_answers (family_id);

create function public.set_meetup(
  to_name text, to_lat double precision, to_lng double precision,
  meet_time timestamptz default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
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

create function public.answer_meetup(coming boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if not exists (
    select 1 from public.meetups
    where family_id = me.family_id and expires_at > now()
  ) then
    raise exception 'meetup_over';
  end if;
  insert into public.meet_answers
  values (me.id, me.family_id, answer_meetup.coming)
  on conflict (member_id) do update set
    coming = excluded.coming, family_id = excluded.family_id;
end
$$;

create function public.end_meetup() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  gone public.meetups;
begin
  delete from public.meetups
  where family_id = me.family_id
    and (made_by = me.id or made_by is null or me.role = 'admin'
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

-- "Tell us if Sara isn't at school by 7:30" ----------------------------------

-- The whole family sees these, also the person they are about.
create table public.checks (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  member_id uuid not null references public.members (id)
    on delete cascade on update cascade,
  place_id uuid not null references public.places (id) on delete cascade,
  due time not null,
  -- 1 is Monday, 7 is Sunday.
  days smallint[] not null
    check (cardinality(days) between 1 and 7 and days <@ '{1,2,3,4,5,6,7}'),
  zone text not null,
  last_day date,
  created_at timestamptz not null default now()
);
create index on public.checks (family_id);

create function public.save_check(
  member uuid, place uuid, due_time text, on_days integer[], time_zone text,
  check_id uuid default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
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

create function public.delete_check(check_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  delete from public.checks where id = check_id and family_id = me.family_id;
end
$$;

create function private.run_checks(at timestamptz default now()) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c record;
  here timestamp;
  midnight timestamptz;
begin
  for c in
    select k.*, m.name as who, m.lat, m.located_at, m.paused_until,
      p.name as place, r.inside
    from public.checks k
    join public.members m on m.id = k.member_id
    join public.places p on p.id = k.place_id
    left join private.presence r
      on r.member_id = k.member_id and r.place_id = k.place_id
  loop
    here := run_checks.at at time zone c.zone;
    if here::time < c.due or here::time > c.due + interval '1 hour'
        and c.due < '23:00' or c.last_day = here::date
        or not extract(isodow from here)::smallint = any (c.days) then
      continue;
    end if;
    update public.checks set last_day = here::date where id = c.id;
    midnight := here::date::timestamp at time zone c.zone;
    -- There now, or was there today.
    if (c.inside and c.located_at >= midnight) or exists (
      select 1 from public.events e
      where e.member_id = c.member_id and e.place_name = c.place
        and e.created_at >= midnight
    ) then
      continue;
    end if;
    perform private.note(
      c.family_id, c.member_id, c.who,
      -- Not knowing is said as not knowing.
      case when c.lat is null or c.paused_until > run_checks.at
          or c.located_at < run_checks.at - interval '30 minutes'
        then 'late_unknown' else 'late' end,
      c.place || '|' || to_char(c.due, 'HH24:MI')
    );
  end loop;
end
$$;

-- Day route and driving -----------------------------------------------------

-- Off until the person turns it on for themselves.
alter table public.members
  add column share_route boolean not null default false;
-- In km/h. Null for no speed alerts.
alter table public.families
  add column speed_limit smallint check (speed_limit between 60 and 200);

-- Kept for 7 days. "until" is how long the person stayed at the point.
create table private.route_points (
  member_id uuid not null references public.members (id)
    on delete cascade on update cascade,
  at timestamptz not null default now(),
  until timestamptz not null default now(),
  lat double precision not null,
  lng double precision not null,
  speed smallint,
  primary key (member_id, at)
);
create table private.drives (
  member_id uuid primary key references public.members (id)
    on delete cascade on update cascade,
  last_speed smallint not null,
  last_at timestamptz not null,
  told_at timestamptz
);
alter table private.route_points enable row level security;
alter table private.drives enable row level security;

create function public.set_route_sharing(is_on boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.members set share_route = is_on where id = me.id;
  if not is_on then
    delete from private.route_points where member_id = me.id;
    delete from private.drives where member_id = me.id;
  end if;
end
$$;

create function public.set_speed_limit(km integer) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
begin
  update public.families set speed_limit = km where id = me.family_id;
end
$$;

-- One day of someone who shares it: [from, until, lat, lng, km/h], in order.
create function public.route_of(
  member uuid, day_start timestamptz, day_end timestamptz
) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if not exists (
    select 1 from public.members
    where id = member and family_id = me.family_id and share_route
  ) then
    raise exception 'not_shared';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_array(
      extract(epoch from r.at)::bigint, extract(epoch from r.until)::bigint,
      round(r.lat::numeric, 5), round(r.lng::numeric, 5), r.speed
    ) order by r.at)
    from (
      select * from private.route_points
      where member_id = member and at < day_end and until >= day_start
        and at > now() - interval '7 days'
      order by at limit 5000
    ) r
  ), '[]');
end
$$;

-- One fast reading may be a GPS slip. Two in a row are not. The family hears
-- it at most every half hour.
create function private.check_speed(me public.members, new_speed integer)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  top smallint;
  before private.drives;
begin
  if new_speed is null or new_speed not between 0 and 250 then
    return;
  end if;
  select speed_limit into top from public.families where id = me.family_id;
  select * into before from private.drives where member_id = me.id;
  insert into private.drives (member_id, last_speed, last_at)
  values (me.id, new_speed, now())
  on conflict (member_id) do update set
    last_speed = excluded.last_speed, last_at = excluded.last_at;
  if new_speed > top and before.last_speed > top
      and before.last_at > now() - interval '3 minutes'
      and coalesce(before.told_at < now() - interval '30 minutes', true) then
    update private.drives set told_at = now() where member_id = me.id;
    perform private.note(
      me.family_id, me.id, me.name, 'speed', new_speed::text
    );
  end if;
end
$$;

-- Location, with all of the above -------------------------------------------

drop function public.update_location(double precision, double precision, integer);
drop function public.device_sync(text, double precision, double precision, integer);
drop function private.record_location(public.members, double precision, double precision, integer);

create function private.record_location(
  me public.members,
  new_lat double precision,
  new_lng double precision,
  new_battery integer,
  new_speed integer
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  place public.places;
  was boolean;
  is_in boolean;
  change text;
  told boolean := false;
  trip public.trips;
  last private.route_points;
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

  if new_battery <= 15 and me.battery > 15 then
    perform private.note(
      me.family_id, me.id, me.name, 'battery', new_battery::text
    );
  end if;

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
      change := case when is_in then 'arrived' else 'left' end;
      insert into public.events
        (family_id, member_id, member_name, place_name, type, alert)
      values (
        me.family_id, me.id, me.name, place.name, change,
        place.alerts and place.alert_on in ('both', change)
      );
      told := told or (
        change = 'arrived' and place.alerts and place.alert_on <> 'left'
      );
      delete from public.events
      where family_id = me.family_id
        and created_at < now() - interval '30 days';
    end if;
  end loop;

  -- On my way: arriving ends it. The family hears of an arrival once.
  select * into trip from public.trips where member_id = me.id;
  if found and private.meters(new_lat, new_lng, trip.lat, trip.lng)
      <= trip.radius then
    delete from public.trips where member_id = me.id;
    if not told then
      perform private.note(
        me.family_id, me.id, me.name, 'got_there', trip.name
      );
    end if;
  end if;

  if me.share_route then
    select * into last from private.route_points
    where member_id = me.id order by at desc limit 1;
    if last.member_id is null
        or private.meters(new_lat, new_lng, last.lat, last.lng) >= 40 then
      insert into private.route_points (member_id, lat, lng, speed)
      values (me.id, new_lat, new_lng, case
        when new_speed between 0 and 250 then new_speed end)
      on conflict do nothing;
    elsif last.until < now() - interval '2 minutes' then
      update private.route_points set until = now()
      where member_id = me.id and at = last.at;
    end if;
    perform private.check_speed(me, new_speed);
  end if;
end
$$;

create function public.update_location(
  new_lat double precision,
  new_lng double precision,
  new_battery integer default null,
  new_speed integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.record_location(private.me(), new_lat, new_lng, new_battery, new_speed);
end
$$;

create function public.device_sync(
  device_key text,
  new_lat double precision default null,
  new_lng double precision default null,
  new_battery integer default null,
  new_speed integer default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  dev private.devices;
  me public.members;
  answer jsonb;
  top_message bigint;
  top_event bigint;
begin
  select * into dev from private.devices where key = device_key for update;
  if dev.topic is null then
    return null;
  end if;
  select * into me from public.members where id = dev.member_id;
  if new_lat is not null and new_lng is not null then
    perform private.record_location(me, new_lat, new_lng, new_battery, new_speed);
  end if;
  -- Read once, so that nothing slips in between telling and remembering.
  select coalesce(max(id), dev.last_message) into top_message
  from public.messages where family_id = me.family_id;
  select coalesce(max(id), dev.last_event) into top_event
  from public.events where family_id = me.family_id;
  answer := jsonb_build_object(
    'paused_until', me.paused_until,
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', m.id, 'kind', m.kind, 'name', m.member_name,
        'body', m.body, 'extra', m.extra
      ) order by m.id)
      from (
        select * from public.messages
        where family_id = me.family_id and id > dev.last_message
          and id <= top_message and member_id is distinct from me.id
          and deleted_at is null and created_at > now() - interval '1 hour'
          and not (kind = 'sos' and resolved_at is not null)
        order by id desc limit 20
      ) m
    ), '[]'),
    'events', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'name', e.member_name, 'place', e.place_name, 'type', e.type
      ) order by e.id)
      from public.events e
      where e.family_id = me.family_id and e.id > dev.last_event
        and e.id <= top_event and e.member_id <> me.id and e.alert
        and e.created_at > now() - interval '1 hour'
    ), '[]'),
    'open_sos', coalesce((
      select jsonb_agg(m.id) from public.messages m
      where m.family_id = me.family_id and m.kind = 'sos'
        and m.member_id is distinct from me.id and m.resolved_at is null
        and m.created_at > now() - interval '1 hour'
    ), '[]'),
    'call', (
      select jsonb_build_object('id', c.id, 'name', p.name)
      from public.calls c join public.members p on p.id = c.caller
      where c.callee = me.id and c.status = 'ringing'
        and c.created_at > now() - interval '40 seconds'
      order by c.created_at desc limit 1
    ),
    'missed', coalesce((
      select jsonb_agg(p.name order by c.created_at)
      from public.calls c join public.members p on p.id = c.caller
      where c.callee = me.id and c.status = 'missed'
        and c.ended_at > greatest(dev.synced_at, now() - interval '1 hour')
    ), '[]')
  );
  update private.devices
  set last_message = greatest(last_message, top_message),
      last_event = greatest(last_event, top_event),
      synced_at = now()
  where topic = dev.topic;
  return answer;
end
$$;

-- Photos and voice notes ----------------------------------------------------

-- An app that doesn't know them yet shows the message's body, an emoji.
alter table public.messages
  add column media text check (media in ('photo', 'voice')),
  add column seconds smallint check (seconds between 0 and 300);

-- In a table of their own, so that reading the chat doesn't read them.
create table private.media (
  message_id bigint primary key references public.messages (id)
    on delete cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  data text not null check (data ~ '^[A-Za-z0-9+/=]+$'),
  size integer not null check (size <= 700000),
  created_at timestamptz not null default now()
);
create index on private.media (family_id, message_id desc);
alter table private.media enable row level security;

-- 30 days, and 60 MB per family: the newest stay.
create function private.tidy_media(family uuid) returns void
language sql security definer set search_path = '' as $$
  delete from private.media where message_id in (
    select message_id from (
      select message_id, created_at,
        sum(size) over (order by message_id desc) as total
      from private.media where family_id = family
    ) m
    where m.total > 60000000 or m.created_at < now() - interval '30 days'
  )
$$;

create function public.send_media(
  kind text, data text, seconds integer default null,
  reply_to bigint default null
) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  new_id bigint;
begin
  if kind not in ('photo', 'voice') then
    raise exception 'empty';
  end if;
  if octet_length(data) > 700000 then
    raise exception 'too_big';
  end if;
  if (
    select count(*) from public.messages
    where member_id = me.id and created_at > now() - interval '1 minute'
  ) >= 20 then
    raise exception 'too_soon';
  end if;
  insert into public.messages
    (family_id, member_id, member_name, kind, body, reply_to, media, seconds)
  values (
    me.family_id, me.id, me.name, 'text',
    case send_media.kind when 'photo' then '📷' else '🎤' end,
    (select m.id from public.messages m
     where m.id = send_media.reply_to and m.family_id = me.family_id),
    send_media.kind, send_media.seconds
  ) returning id into new_id;
  insert into private.media (message_id, family_id, data, size)
  values (new_id, me.family_id, send_media.data, octet_length(send_media.data));
  update public.members set last_read = new_id where id = me.id;
  perform private.tidy_messages(me.family_id);
  perform private.tidy_media(me.family_id);
  return new_id;
end
$$;

-- Null when it is no longer kept.
create function public.get_media(message bigint) returns text
language sql stable security definer set search_path = '' as $$
  select data from private.media
  where message_id = message and family_id = private.my_family()
$$;

create function private.forget_media() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.media where message_id = new.id;
  return new;
end
$$;
create trigger message_deleted after update of deleted_at on public.messages
  for each row when (new.deleted_at is not null and new.media is not null)
  execute function private.forget_media();

-- All plans in one small answer.
create function public.plans() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'trips', coalesce((
      select jsonb_agg(to_jsonb(t) - 'family_id') from public.trips t
      where t.family_id = f.id and t.started_at > now() - interval '12 hours'
    ), '[]'),
    'meetup', (
      select to_jsonb(u) - 'family_id' from public.meetups u
      where u.family_id = f.id and u.expires_at > now()
    ),
    'answers', coalesce((
      select jsonb_object_agg(a.member_id, a.coming)
      from public.meet_answers a where a.family_id = f.id
    ), '{}'),
    'checks', coalesce((
      select jsonb_agg(to_jsonb(k) - 'family_id' order by k.due, k.id)
      from public.checks k where k.family_id = f.id
    ), '[]')
  )
  from (select private.my_family() as id) f where f.id is not null
$$;

-- Who may see and do what ---------------------------------------------------

alter table public.trips enable row level security;
alter table public.meetups enable row level security;
alter table public.meet_answers enable row level security;
alter table public.checks enable row level security;
revoke all on public.trips, public.meetups, public.meet_answers, public.checks
  from anon, authenticated;
grant select on public.trips, public.meetups, public.meet_answers, public.checks
  to authenticated;
create policy "see my family's trips" on public.trips for select
  to authenticated using (family_id = (select private.my_family()));
create policy "see my family's meeting point" on public.meetups for select
  to authenticated using (family_id = (select private.my_family()));
create policy "see who is coming" on public.meet_answers for select
  to authenticated using (family_id = (select private.my_family()));
create policy "see my family's checks" on public.checks for select
  to authenticated using (family_id = (select private.my_family()));

revoke all on function
  private.record_location(public.members, double precision, double precision, integer, integer),
  private.check_speed(public.members, integer),
  private.run_checks(timestamptz), private.tidy_media(uuid),
  private.forget_media()
  from public;
revoke all on function
  public.start_trip(text, double precision, double precision, integer), public.stop_trip(),
  public.set_meetup(text, double precision, double precision, timestamptz),
  public.answer_meetup(boolean), public.end_meetup(),
  public.save_check(uuid, uuid, text, integer[], text, uuid),
  public.delete_check(uuid), public.set_route_sharing(boolean),
  public.set_speed_limit(integer),
  public.route_of(uuid, timestamptz, timestamptz),
  public.send_media(text, text, integer, bigint), public.get_media(bigint),
  public.plans(),
  public.update_location(double precision, double precision, integer, integer)
  from public, anon;
grant execute on function
  public.start_trip(text, double precision, double precision, integer), public.stop_trip(),
  public.set_meetup(text, double precision, double precision, timestamptz),
  public.answer_meetup(boolean), public.end_meetup(),
  public.save_check(uuid, uuid, text, integer[], text, uuid),
  public.delete_check(uuid), public.set_route_sharing(boolean),
  public.set_speed_limit(integer),
  public.route_of(uuid, timestamptz, timestamptz),
  public.send_media(text, text, integer, bigint), public.get_media(bigint),
  public.plans(),
  public.update_location(double precision, double precision, integer, integer)
  to authenticated;
-- The key is the permission.
revoke all on function
  public.device_sync(text, double precision, double precision, integer, integer) from public;
grant execute on function
  public.device_sync(text, double precision, double precision, integer, integer) to anon, authenticated;

alter publication supabase_realtime
  add table public.trips, public.meetups, public.meet_answers, public.checks;

-- Alerts on iPhones and in browsers while closed ----------------------------

-- Where to send them, as the browser gave it. Only the known services.
create table private.push_subs (
  endpoint text primary key check (
    char_length(endpoint) <= 1000 and endpoint ~
    '^https://([a-z0-9-]+\.)*(push\.apple\.com|fcm\.googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)/'
  ),
  member_id uuid not null references public.members (id)
    on delete cascade on update cascade,
  p256dh text not null check (char_length(p256dh) <= 200),
  auth text not null check (char_length(auth) <= 100),
  english boolean not null,
  places boolean not null,
  chat boolean not null,
  created_at timestamptz not null default now()
);
create index on private.push_subs (member_id);
alter table private.push_subs enable row level security;

insert into private.settings values
  ('push_url', '"https://vgidhqgbqpwgbhyzcpnu.supabase.co/functions/v1/push"'),
  ('push_secret', to_jsonb(
    replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
  ));

create function public.push_key() returns text
language sql stable security definer set search_path = '' as $$
  select value ->> 'public' from private.settings
  where key = 'push_keys' and private.my_family() is not null
$$;

create function public.save_push(
  endpoint text, p256dh text, auth text,
  english boolean, places boolean, chat boolean
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  insert into private.push_subs as p
    (endpoint, member_id, p256dh, auth, english, places, chat)
  values (
    save_push.endpoint, me.id, save_push.p256dh, save_push.auth,
    save_push.english, save_push.places, save_push.chat
  )
  on conflict on constraint push_subs_pkey do update set
    member_id = excluded.member_id, p256dh = excluded.p256dh,
    auth = excluded.auth, english = excluded.english,
    places = excluded.places, chat = excluded.chat, created_at = now();
  delete from private.push_subs p where p.member_id = me.id and p.endpoint not in (
    select n.endpoint from private.push_subs n where n.member_id = me.id
    order by n.created_at desc limit 5
  );
end
$$;

-- For the function that sends them. It makes the keys on its first run.
create function public.push_setup(
  new_public text default null, new_private text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if new_public is not null and new_private is not null then
    insert into private.settings values ('push_keys', jsonb_build_object(
      'public', new_public, 'private', new_private
    )) on conflict (key) do nothing;
  end if;
  return jsonb_build_object(
    'secret', (select value #>> '{}' from private.settings where key = 'push_secret'),
    'public', (select value ->> 'public' from private.settings where key = 'push_keys'),
    'private', (select value ->> 'private' from private.settings where key = 'push_keys')
  );
end
$$;
create function public.push_gone(endpoints text[]) returns void
language sql security definer set search_path = '' as $$
  delete from private.push_subs where endpoint = any (endpoints)
$$;
revoke all on function
  public.push_setup(text, text), public.push_gone(text[])
  from public, anon, authenticated;
do $$
begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function
      public.push_setup(text, text), public.push_gone(text[]) to service_role;
  end if;
end
$$;
revoke all on function
  public.push_key(),
  public.save_push(text, text, text, boolean, boolean, boolean)
  from public, anon;
grant execute on function
  public.push_key(),
  public.save_push(text, text, text, boolean, boolean, boolean)
  to authenticated;

-- Never in the way of what it is about: a call for help is saved even when
-- telling about it fails.
create function private.push(
  family uuid, but uuid, only_for uuid, note jsonb
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  subs jsonb;
  must boolean := note ->> 'kind' in ('sos', 'ask', 'call', 'missed')
    or coalesce(note ->> 'body', '') in ('late', 'late_unknown', 'speed');
begin
  select jsonb_agg(jsonb_build_object(
    'endpoint', p.endpoint, 'p256dh', p.p256dh, 'auth', p.auth,
    'english', p.english
  )) into subs
  from private.push_subs p join public.members m on m.id = p.member_id
  where m.family_id = family and m.id is distinct from but
    and (only_for is null or m.id = only_for)
    and (must or case note ->> 'kind' when 'event' then p.places else p.chat end);
  if subs is null
      or to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null
  then
    return;
  end if;
  execute 'select net.http_post($1, $2, ''{}''::jsonb, $3, 10000)' using
    (select value #>> '{}' from private.settings where key = 'push_url'),
    jsonb_build_object('subs', subs, 'note', note),
    jsonb_build_object(
      'Content-Type', 'application/json',
      'x-push-secret',
      (select value #>> '{}' from private.settings where key = 'push_secret')
    );
exception when others then
  raise warning 'push: %', sqlerrm;
end
$$;
revoke all on function private.push(uuid, uuid, uuid, jsonb) from public;

create or replace function private.wake_for_message() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.wake(new.family_id, new.member_id);
  if tg_op = 'INSERT' then
    perform private.push(new.family_id, new.member_id, null, jsonb_build_object(
      'kind', new.kind, 'name', new.member_name, 'body', left(new.body, 300),
      'extra', new.extra
    ));
  end if;
  return new;
end
$$;
create or replace function private.wake_for_event() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.alert then
    perform private.wake(new.family_id, new.member_id);
    perform private.push(new.family_id, new.member_id, null, jsonb_build_object(
      'kind', 'event', 'name', new.member_name, 'place', new.place_name,
      'type', new.type
    ));
  end if;
  return new;
end
$$;
create or replace function private.wake_for_call() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.wake(new.family_id, null, new.callee);
  if new.status in ('ringing', 'missed') then
    perform private.push(new.family_id, null, new.callee, jsonb_build_object(
      'kind', case new.status when 'ringing' then 'call' else 'missed' end,
      'name', (select name from public.members where id = new.caller)
    ));
  end if;
  return new;
end
$$;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net;
  end if;
end
$$;

-- On time -------------------------------------------------------------------

create function private.tidy_plans() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.route_points where at < now() - interval '7 days';
  delete from public.trips where started_at < now() - interval '12 hours';
  delete from public.meetups where expires_at < now();
  delete from private.media where created_at < now() - interval '30 days';
end
$$;
revoke all on function private.tidy_plans() from public;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    perform cron.schedule(
      'late-checks', '*/5 * * * *', 'select private.run_checks()'
    );
    perform cron.schedule('tidy-plans', '23 * * * *',
      'select private.tidy_plans(); '
      'delete from cron.job_run_details where end_time < now() - ''2 days''::interval'
    );
  end if;
end
$$;
