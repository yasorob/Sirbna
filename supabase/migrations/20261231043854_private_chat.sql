-- Private chat between two people in the family.
--
-- In a table of its own, so that an app that doesn't know it yet can't show
-- these lines in the family's chat, or answer them there.

create table public.direct (
  -- Counted together with the family's messages, so that one number is never
  -- two different things.
  id bigint primary key
    default nextval(pg_get_serial_sequence('public.messages', 'id')),
  family_id uuid not null references public.families (id) on delete cascade,
  sender uuid not null references public.members (id)
    on delete cascade on update cascade,
  receiver uuid not null references public.members (id)
    on delete cascade on update cascade,
  kind text not null check (kind in ('text', 'location')),
  body text check (char_length(body) <= 1000),
  lat double precision,
  lng double precision,
  reply_to bigint references public.direct (id) on delete set null,
  media text check (media in ('photo', 'voice')),
  seconds smallint check (seconds between 0 and 300),
  sender_emoji text check (char_length(sender_emoji) between 1 and 8),
  receiver_emoji text check (char_length(receiver_emoji) between 1 and 8),
  created_at timestamptz not null default now(),
  read_at timestamptz,
  deleted_at timestamptz,
  check (sender <> receiver)
);
create index on public.direct (sender, id desc);
create index on public.direct (receiver, id desc);
create index on public.direct (family_id);
create index on public.direct (reply_to);

create table private.direct_media (
  message_id bigint primary key references public.direct (id)
    on delete cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  data text not null check (data ~ '^[A-Za-z0-9+/=]+$'),
  size integer not null check (size <= 700000),
  created_at timestamptz not null default now()
);
create index on private.direct_media (family_id, message_id desc);
alter table private.direct_media enable row level security;

-- Someone else in the family can make a return code for a person who lost
-- theirs, and whoever enters it becomes that person. So a return with such a
-- code doesn't open what was said in private before it. A person's own code
-- brings everything back.
create table private.private_from (
  member_id uuid primary key references public.members (id)
    on delete cascade on update cascade,
  since timestamptz not null
);
alter table private.private_from enable row level security;

create function private.my_private_from() returns timestamptz
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select since from private.private_from
     where member_id = (select auth.uid())),
    '-infinity'
  )
$$;

create or replace function public.rejoin_family(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  old_id uuid;
  made_by_other boolean;
  back public.members;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if private.my_family() is not null then
    raise exception 'already_in_family';
  end if;
  perform private.erase_closed();
  select c.member_id, c.expires_at is not null into old_id, made_by_other
  from private.return_codes c
  where c.code = upper(regexp_replace(rejoin_family.code, '[^0-9A-Za-z]', '', 'g'))
    and (c.expires_at is null or c.expires_at > now())
  for update;
  if old_id is null then
    raise exception 'bad_code';
  end if;
  update public.members set id = auth.uid(), lat = null, lng = null,
    located_at = null
  where id = old_id returning * into back;
  if made_by_other then
    insert into private.private_from values (back.id, now())
    on conflict (member_id) do update set since = excluded.since;
  end if;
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

-- 30 days for photos, voice notes and places, 180 for words. And 30 MB of
-- photos and voice notes per family: the newest stay.
create function private.tidy_direct(family uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.direct
  where family_id = family and (
    created_at < now() - interval '180 days'
    or (kind = 'location' and created_at < now() - interval '30 days')
  );
  delete from private.direct_media where message_id in (
    select message_id from (
      select message_id, created_at,
        sum(size) over (order by message_id desc) as total
      from private.direct_media where family_id = family
    ) m
    where m.total > 30000000 or m.created_at < now() - interval '30 days'
  );
$$;

create or replace function private.tidy_plans() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.route_points where at < now() - interval '7 days';
  delete from public.trips where started_at < now() - interval '12 hours';
  delete from public.meetups where expires_at < now();
  delete from private.media where created_at < now() - interval '30 days';
  delete from private.direct_media where created_at < now() - interval '30 days';
  delete from public.direct
  where created_at < now() - interval '180 days'
    or (kind = 'location' and created_at < now() - interval '30 days');
end
$$;

-- Words, a place, or with [media] and [data] a photo or a voice note.
create function public.send_direct(
  other uuid,
  body text default null,
  reply_to bigint default null,
  at_lat double precision default null,
  at_lng double precision default null,
  media text default null,
  data text default null,
  seconds integer default null
) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  new_id bigint;
begin
  if not exists (
    select 1 from public.members
    where id = other and family_id = me.family_id and id <> me.id
  ) then
    raise exception 'not_in_family';
  end if;
  if send_direct.media is not null then
    if send_direct.media not in ('photo', 'voice')
        or coalesce(send_direct.data, '') = '' then
      raise exception 'empty';
    end if;
    if octet_length(send_direct.data) > 700000 then
      raise exception 'too_big';
    end if;
  elsif (at_lat is null or at_lng is null)
      and coalesce(trim(send_direct.body), '') = '' then
    raise exception 'empty';
  end if;
  if (
    select count(*) from public.direct d
    where d.sender = me.id and d.created_at > now() - interval '1 minute'
  ) >= (case when send_direct.media is null then 40 else 20 end) then
    raise exception 'too_soon';
  end if;
  insert into public.direct
    (family_id, sender, receiver, kind, body, lat, lng, reply_to, media, seconds)
  values (
    me.family_id, me.id, other,
    case when send_direct.media is null and at_lat is not null
      and at_lng is not null then 'location' else 'text' end,
    case send_direct.media when 'photo' then '📷' when 'voice' then '🎤'
      else nullif(trim(send_direct.body), '') end,
    case when send_direct.media is null then at_lat end,
    case when send_direct.media is null then at_lng end,
    (select d.id from public.direct d
     where d.id = send_direct.reply_to
       and (d.sender, d.receiver) in ((me.id, other), (other, me.id))),
    send_direct.media,
    case when send_direct.media = 'voice' then send_direct.seconds end
  ) returning id into new_id;
  if send_direct.media is not null then
    insert into private.direct_media (message_id, family_id, data, size)
    values (new_id, me.family_id, send_direct.data,
      octet_length(send_direct.data));
  end if;
  perform private.tidy_direct(me.family_id);
  return new_id;
end
$$;

create function public.mark_direct_read(other uuid, up_to bigint) returns void
language sql security definer set search_path = '' as $$
  update public.direct set read_at = now()
  where receiver = (select auth.uid()) and sender = other
    and id <= up_to and read_at is null
$$;

-- What works on a message works on both kinds ------------------------------

-- Only its writer deletes a private line. No admin can.
create or replace function public.delete_message(message bigint) returns void
language plpgsql security definer set search_path = '' as $$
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
    and (member_id = me.id or me.role = 'admin');
  if not found then
    raise exception 'not_yours';
  end if;
  delete from public.reactions where message_id = message;
end
$$;

create or replace function public.react(message bigint, emoji text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.direct d
  set sender_emoji = case when d.sender = me.id
        then react.emoji else d.sender_emoji end,
      receiver_emoji = case when d.receiver = me.id
        then react.emoji else d.receiver_emoji end
  where d.id = message and me.id in (d.sender, d.receiver)
    and d.deleted_at is null and d.created_at > private.my_private_from();
  if found then
    return;
  end if;
  if react.emoji is null then
    delete from public.reactions
    where message_id = message and member_id = me.id;
    return;
  end if;
  insert into public.reactions (message_id, member_id, family_id, emoji)
  select m.id, me.id, me.family_id, react.emoji from public.messages m
  where m.id = message and m.family_id = me.family_id and m.deleted_at is null
  on conflict (message_id, member_id) do update set emoji = excluded.emoji;
end
$$;

create or replace function public.get_media(message bigint) returns text
language sql stable security definer set search_path = '' as $$
  select data from private.media
  where message_id = message and family_id = private.my_family()
  union all
  select m.data from private.direct_media m
  join public.direct d on d.id = m.message_id
  where m.message_id = message
    and (select auth.uid()) in (d.sender, d.receiver)
    and d.created_at > private.my_private_from()
  limit 1
$$;

-- Alerts --------------------------------------------------------------------

create function private.wake_for_direct() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.wake(new.family_id, null, new.receiver);
  perform private.push(new.family_id, null, new.receiver, jsonb_build_object(
    'kind', new.kind, 'private', true, 'body', left(new.body, 300),
    'name', (select name from public.members where id = new.sender)
  ));
  return new;
end
$$;
create trigger direct_added after insert on public.direct
  for each row execute function private.wake_for_direct();

alter table private.devices add column last_direct bigint not null default 0;

create or replace function public.register_device() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  mine private.devices;
begin
  insert into private.devices (member_id, last_message, last_event, last_direct)
  values (
    me.id,
    (select coalesce(max(id), 0) from public.messages),
    (select coalesce(max(id), 0) from public.events),
    (select coalesce(max(id), 0) from public.direct)
  )
  on conflict (member_id) do update set synced_at = private.devices.synced_at
  returning * into mine;
  return jsonb_build_object('topic', mine.topic, 'key', mine.key);
end
$$;

-- What a closed phone hears, as before, and now also what was written to it in
-- private. An older app doesn't look at 'direct'.
alter function public.device_sync(
  text, double precision, double precision, integer, integer
) set schema private;
revoke all on function private.device_sync(
  text, double precision, double precision, integer, integer
) from public, anon, authenticated;

create function public.device_sync(
  device_key text,
  new_lat double precision default null,
  new_lng double precision default null,
  new_battery integer default null,
  new_speed integer default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  answer jsonb := private.device_sync(
    device_key, new_lat, new_lng, new_battery, new_speed
  );
  dev private.devices;
  top bigint;
begin
  if answer is null then
    return null;
  end if;
  select * into dev from private.devices where key = device_key for update;
  select max(id) into top from public.direct where receiver = dev.member_id;
  if top is null or top <= dev.last_direct then
    return answer || '{"direct": []}';
  end if;
  answer := answer || jsonb_build_object('direct', coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', d.id, 'kind', d.kind, 'name', d.name, 'body', d.body
    ) order by d.id)
    from (
      select d.id, d.kind, d.body, m.name
      from public.direct d join public.members m on m.id = d.sender
      where d.receiver = dev.member_id and d.id > dev.last_direct
        and d.id <= top and d.deleted_at is null and d.read_at is null
        and d.created_at > now() - interval '1 hour'
      order by d.id desc limit 20
    ) d
  ), '[]'));
  update private.devices set last_direct = top where topic = dev.topic;
  return answer;
end
$$;

-- Who may see and do what ---------------------------------------------------

alter table public.direct enable row level security;
revoke all on public.direct from anon, authenticated;
grant select on public.direct to authenticated;
create policy "see what is between me and someone" on public.direct for select
  to authenticated using (
    (select auth.uid()) in (sender, receiver)
    and family_id = (select private.my_family())
    and created_at > (select private.my_private_from())
    and created_at > now() - interval '180 days'
    and (kind <> 'location' or created_at > now() - interval '30 days')
  );

revoke all on function
  private.my_private_from(), private.tidy_direct(uuid), private.wake_for_direct()
  from public;
grant execute on function private.my_private_from() to authenticated;
revoke all on function
  public.send_direct(uuid, text, bigint, double precision, double precision,
    text, text, integer),
  public.mark_direct_read(uuid, bigint)
  from public, anon;
grant execute on function
  public.send_direct(uuid, text, bigint, double precision, double precision,
    text, text, integer),
  public.mark_direct_read(uuid, bigint)
  to authenticated;
-- The key is the permission.
revoke all on function public.device_sync(
  text, double precision, double precision, integer, integer) from public;
grant execute on function public.device_sync(
  text, double precision, double precision, integer, integer)
  to anon, authenticated;

alter publication supabase_realtime add table public.direct;
