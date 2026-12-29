-- Alerts for a phone where the app is closed.
--
-- The app leaves a small service running on the phone. It has no account of
-- its own: it holds a key that can do one thing, device_sync. When there is
-- news, the server wakes it over a Realtime topic that nobody else can guess.
-- The wake carries nothing. What happened is only told to the key.

create table private.devices (
  topic uuid primary key default gen_random_uuid(),
  key text not null unique
    default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  member_id uuid not null unique references public.members (id) on delete cascade,
  last_message bigint not null,
  last_event bigint not null,
  synced_at timestamptz not null default now()
);
alter table private.devices enable row level security;

-- Someone who comes back on another phone takes their place with them.
create function private.forget_device() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.devices where member_id = old.id;
  return new;
end
$$;
create trigger member_moved before update of id on public.members
  for each row when (old.id is distinct from new.id)
  execute function private.forget_device();

create function public.register_device() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  mine private.devices;
begin
  insert into private.devices (member_id, last_message, last_event)
  values (
    me.id,
    (select coalesce(max(id), 0) from public.messages),
    (select coalesce(max(id), 0) from public.events)
  )
  on conflict (member_id) do update set synced_at = private.devices.synced_at
  returning * into mine;
  return jsonb_build_object('topic', mine.topic, 'key', mine.key);
end
$$;

-- Turning the alerts off, or leaving.
create function public.forget_my_device() returns void
language sql security definer set search_path = '' as $$
  delete from private.devices where member_id = (select auth.uid())
$$;

-- Location ------------------------------------------------------------------

-- What update_location did, for a member who is already known.
create function private.record_location(
  me public.members,
  new_lat double precision,
  new_lng double precision,
  new_battery integer
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  place public.places;
  was boolean;
  is_in boolean;
  change text;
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
      delete from public.events
      where family_id = me.family_id
        and created_at < now() - interval '30 days';
    end if;
  end loop;
end
$$;
revoke all on function
  private.record_location(public.members, double precision, double precision, integer)
  from public;

create or replace function public.update_location(
  new_lat double precision,
  new_lng double precision,
  new_battery integer default null
) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.record_location(private.me(), new_lat, new_lng, new_battery);
end
$$;

-- What happened since the last time, and where this phone is. Returns null for
-- a key that is no longer good, and the phone's service then stops.
create function public.device_sync(
  device_key text,
  new_lat double precision default null,
  new_lng double precision default null,
  new_battery integer default null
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
    perform private.record_location(me, new_lat, new_lng, new_battery);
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

-- Waking --------------------------------------------------------------------

create function private.wake(family uuid, but uuid, only_for uuid default null)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  dev record;
begin
  if to_regprocedure('realtime.send(jsonb,text,text,boolean)') is null then
    return;
  end if;
  for dev in
    select d.topic from private.devices d
    join public.members m on m.id = d.member_id
    where m.family_id = family and m.id is distinct from but
      and (only_for is null or m.id = only_for)
  loop
    execute 'select realtime.send($1, $2, $3, false)'
      using '{}'::jsonb, 'wake', 'device:' || dev.topic;
  end loop;
end
$$;
revoke all on function private.wake(uuid, uuid, uuid) from public;

create function private.wake_for_message() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.wake(new.family_id, new.member_id);
  return new;
end
$$;
create trigger message_added after insert on public.messages
  for each row execute function private.wake_for_message();
create trigger sos_ended after update of resolved_at on public.messages
  for each row when (old.resolved_at is distinct from new.resolved_at)
  execute function private.wake_for_message();

create function private.wake_for_event() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.alert then
    perform private.wake(new.family_id, new.member_id);
  end if;
  return new;
end
$$;
create trigger event_added after insert on public.events
  for each row execute function private.wake_for_event();

create function private.wake_for_call() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.wake(new.family_id, null, new.callee);
  return new;
end
$$;
create trigger call_changed after insert or update of status on public.calls
  for each row execute function private.wake_for_call();

revoke all on function
  public.register_device(), public.forget_my_device() from public, anon;
grant execute on function
  public.register_device(), public.forget_my_device() to authenticated;
-- The key is the permission.
revoke all on function
  public.device_sync(text, double precision, double precision, integer)
  from public;
grant execute on function
  public.device_sync(text, double precision, double precision, integer)
  to anon, authenticated;
