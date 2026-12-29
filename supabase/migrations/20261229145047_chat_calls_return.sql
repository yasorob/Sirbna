-- Chat, voice calls, admins, a way back in after losing the app, and
-- people's and places' own colors and icons.

-- People --------------------------------------------------------------------

alter table public.members
  add column role text not null default 'member'
    check (role in ('admin', 'member')),
  add column color smallint check (color between 0 and 11),
  add column avatar text check (avatar ~ '^[a-z_]{1,20}$'),
  add column phone text check (phone ~ '^\+?[0-9]{6,15}$'),
  -- The last chat message this person has seen.
  add column last_read bigint not null default 0;

-- Whoever has been in a family the longest becomes its admin.
update public.members m set role = 'admin'
where m.id = (
  select o.id from public.members o where o.family_id = m.family_id
  order by o.joined_at, o.id limit 1
);

-- A person's id changes when they come back on a new phone (see
-- rejoin_family), and everything that is theirs follows.
alter table public.events
  drop constraint events_member_id_fkey,
  add constraint events_member_id_fkey foreign key (member_id)
    references public.members (id) on delete cascade on update cascade;
alter table private.presence
  drop constraint presence_member_id_fkey,
  add constraint presence_member_id_fkey foreign key (member_id)
    references public.members (id) on delete cascade on update cascade;

-- Places --------------------------------------------------------------------

alter table public.places
  add column icon text check (icon ~ '^[a-z_]{1,20}$'),
  add column color smallint check (color between 0 and 11),
  add column alert_on text not null default 'both'
    check (alert_on in ('both', 'arrived', 'left'));
grant insert (icon, color, alert_on) on public.places to authenticated;
grant update (icon, color, alert_on) on public.places to authenticated;

-- A moved place starts over, so moving it doesn't look like people moving.
create function private.forget_presence() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.presence where place_id = new.id;
  return new;
end
$$;
create trigger place_moved after update of lat, lng, radius on public.places
  for each row when (
    (old.lat, old.lng, old.radius) is distinct from (new.lat, new.lng, new.radius)
  ) execute function private.forget_presence();

-- Chat ----------------------------------------------------------------------

-- 'system' lines have a code in body, and the name or number it is about in
-- extra. The app words them in the reader's language. Quick replies are codes
-- that start with '#', for the same reason.
alter table public.messages
  drop constraint messages_kind_check,
  drop constraint messages_body_check,
  drop constraint messages_member_id_fkey,
  alter column member_id drop not null,
  add constraint messages_kind_check check (
    kind in ('ask', 'reply', 'sos', 'text', 'location', 'system')
  ),
  add constraint messages_body_check check (char_length(body) <= 1000),
  add constraint messages_member_id_fkey foreign key (member_id)
    references public.members (id) on delete cascade on update cascade,
  add column extra text check (char_length(extra) <= 80),
  add column reply_to bigint references public.messages (id) on delete set null,
  add column deleted_at timestamptz;

create table public.reactions (
  message_id bigint not null references public.messages (id) on delete cascade,
  member_id uuid not null references public.members (id)
    on delete cascade on update cascade,
  family_id uuid not null references public.families (id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 8),
  primary key (message_id, member_id)
);
create index on public.reactions (family_id);

-- Calls ---------------------------------------------------------------------

-- The sound goes straight from phone to phone. The server only introduces
-- them: offer and answer are the WebRTC descriptions of each side.
create table public.calls (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references public.families (id) on delete cascade,
  caller uuid not null references public.members (id)
    on delete cascade on update cascade,
  callee uuid not null references public.members (id)
    on delete cascade on update cascade,
  status text not null default 'ringing' check (
    status in ('ringing', 'active', 'ended', 'declined', 'missed')
  ),
  offer text check (char_length(offer) <= 20000),
  answer text check (char_length(answer) <= 20000),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  check (caller <> callee)
);
create index on public.calls (callee, created_at desc);
create index on public.calls (caller, created_at desc);

-- Settings the app asks for, so they can change without a new version.
create table private.settings (key text primary key, value jsonb not null);
insert into private.settings values (
  'ice_servers',
  '[{"urls": ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]}]'
);

-- Coming back ---------------------------------------------------------------

create table private.return_codes (
  code text primary key,
  member_id uuid not null references public.members (id)
    on delete cascade on update cascade,
  -- Null for the code people keep for themselves.
  expires_at timestamptz
);
create index on private.return_codes (member_id);

-- Helpers -------------------------------------------------------------------

create function private.long_code() returns text
language sql volatile set search_path = '' as $$
  select upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)
    || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
$$;

create function private.note(
  family uuid, member uuid, member_name text, code text, about text
) returns void
language sql security definer set search_path = '' as $$
  insert into public.messages (family_id, member_id, member_name, kind, body, extra)
  values (family, member, member_name, 'system', code, about)
$$;

create function private.require_admin() returns public.members
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  if me.role <> 'admin' then
    raise exception 'admin_only';
  end if;
  return me;
end
$$;

-- Where someone was is kept for 30 days, and plain chat for 180.
create function private.tidy_messages(family uuid) returns void
language sql security definer set search_path = '' as $$
  delete from public.messages
  where family_id = family and (
    created_at < now() - interval '180 days'
    or (kind in ('sos', 'location') and created_at < now() - interval '30 days')
  )
$$;

-- Never leaves a family without an admin.
create function private.keep_an_admin(family uuid) returns void
language sql security definer set search_path = '' as $$
  update public.members set role = 'admin'
  where id = (
    select id from public.members where family_id = family
    order by joined_at, id limit 1
  ) and not exists (
    select 1 from public.members where family_id = family and role = 'admin'
  )
$$;

-- Family --------------------------------------------------------------------

create or replace function public.create_family(family_name text, my_name text)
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
  insert into public.members (id, family_id, name, role)
  values (auth.uid(), new_id, trim(my_name), 'admin');
  return new_id;
end
$$;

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
  insert into public.members (id, family_id, name, last_read)
  values (
    auth.uid(), target, trim(my_name),
    (select coalesce(max(id), 0) from public.messages where family_id = target)
  );
  perform private.note(target, auth.uid(), trim(my_name), 'joined', null);
  return target;
end
$$;

create or replace function public.leave_family() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  perform 1 from public.families where id = me.family_id for update;
  delete from public.members where id = me.id;
  delete from public.families f
  where f.id = me.family_id
    and not exists (select 1 from public.members m where m.family_id = f.id);
  if exists (select 1 from public.families where id = me.family_id) then
    perform private.keep_an_admin(me.family_id);
    perform private.note(me.family_id, null, me.name, 'left', null);
  end if;
end
$$;

create function public.rename_family(new_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
begin
  update public.families set name = trim(new_name) where id = me.family_id;
  perform private.note(me.family_id, me.id, me.name, 'renamed', trim(new_name));
end
$$;

-- Also makes a new invite code, so the person can't walk back in with the old.
create function public.remove_member(member uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
  gone text;
begin
  if member = me.id then
    raise exception 'not_yourself';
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

create function public.set_admin(member uuid, is_admin boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.require_admin();
begin
  update public.members
  set role = case when is_admin then 'admin' else 'member' end
  where id = member and family_id = me.family_id;
  perform private.keep_an_admin(me.family_id);
end
$$;

create function public.update_profile(
  new_name text, new_color integer, new_avatar text, new_phone text
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.members
  set name = trim(new_name), color = new_color, avatar = new_avatar,
      phone = nullif(trim(new_phone), '')
  where id = me.id;
end
$$;

-- The code to keep somewhere safe. It brings back this same person, with their
-- history, after the app was deleted or on a new phone.
create function public.my_return_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  mine text;
begin
  select c.code into mine from private.return_codes c
  where c.member_id = me.id and c.expires_at is null;
  if mine is null then
    insert into private.return_codes (code, member_id)
    values (private.long_code(), me.id) returning code into mine;
  end if;
  return mine;
end
$$;

-- For someone who didn't keep their code: anyone in the family can make one for
-- them. It works once, for a day, and the family is told.
create function public.make_return_code(member uuid) returns text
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
  delete from private.return_codes
  where member_id = target.id and expires_at is not null;
  insert into private.return_codes (code, member_id, expires_at)
  values (private.long_code(), target.id, now() + interval '1 day')
  returning code into made;
  perform private.note(me.family_id, me.id, me.name, 'return_code', target.name);
  return made;
end
$$;

create function public.rejoin_family(code text) returns uuid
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
  -- Used once: the old phone is out, and the next code is a new one.
  delete from private.return_codes where member_id = back.id;
  delete from private.presence where member_id = back.id;
  perform private.note(back.family_id, back.id, back.name, 'returned', null);
  return back.family_id;
end
$$;

-- Location ------------------------------------------------------------------

create or replace function public.update_location(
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

-- Chat ----------------------------------------------------------------------

create or replace function public.ask_where() returns void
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
  perform private.tidy_messages(me.family_id);
end
$$;

create or replace function public.cancel_sos() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.messages set resolved_at = now()
  where member_id = me.id and kind = 'sos' and resolved_at is null;
  if found then
    insert into public.messages (family_id, member_id, member_name, kind, body)
    values (me.family_id, me.id, me.name, 'reply', '#ok');
  end if;
end
$$;

create function public.send_message(
  body text,
  reply_to bigint default null,
  at_lat double precision default null,
  at_lng double precision default null
) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  new_id bigint;
begin
  if at_lat is null and coalesce(trim(send_message.body), '') = '' then
    raise exception 'empty';
  end if;
  if (
    select count(*) from public.messages
    where member_id = me.id and created_at > now() - interval '1 minute'
  ) >= 40 then
    raise exception 'too_soon';
  end if;
  insert into public.messages
    (family_id, member_id, member_name, kind, body, reply_to, lat, lng)
  values (
    me.family_id, me.id, me.name,
    case when at_lat is null then 'text' else 'location' end,
    nullif(trim(send_message.body), ''),
    (select m.id from public.messages m
     where m.id = send_message.reply_to and m.family_id = me.family_id),
    at_lat, at_lng
  ) returning id into new_id;
  update public.members set last_read = new_id where id = me.id;
  perform private.tidy_messages(me.family_id);
  return new_id;
end
$$;

-- What was said is erased. The line stays, marked as deleted.
create function public.delete_message(message bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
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

-- Pass null to take a reaction back.
create function public.react(message bigint, emoji text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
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

create function public.mark_read(up_to bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.members set last_read = up_to
  where id = me.id and last_read < up_to;
end
$$;

-- Calls ---------------------------------------------------------------------

create function public.start_call(member uuid, offer text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
  new_id uuid;
begin
  if not exists (
    select 1 from public.members
    where id = member and family_id = me.family_id and id <> me.id
  ) then
    raise exception 'not_in_family';
  end if;
  update public.calls set status = 'ended', ended_at = now(),
    offer = null, answer = null
  where me.id in (caller, callee) and status in ('ringing', 'active');
  if exists (
    select 1 from public.calls
    where member in (caller, callee) and (
      (status = 'ringing' and created_at > now() - interval '45 seconds')
      or (status = 'active' and answered_at > now() - interval '2 hours')
    )
  ) then
    raise exception 'busy';
  end if;
  delete from public.calls
  where family_id = me.family_id and created_at < now() - interval '30 days';
  insert into public.calls (family_id, caller, callee, offer)
  values (me.family_id, me.id, member, start_call.offer)
  returning id into new_id;
  return new_id;
end
$$;

create function public.answer_call(call uuid, answer text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.calls
  set status = 'active', answer = answer_call.answer, answered_at = now()
  where id = call and callee = me.id and status = 'ringing';
  if not found then
    raise exception 'call_over';
  end if;
end
$$;

-- Hanging up, declining, or giving up on a call nobody picked up.
create function public.end_call(call uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.calls
  set status = case
        when status = 'active' then 'ended'
        when callee = me.id then 'declined'
        else 'missed'
      end,
      ended_at = now(), offer = null, answer = null
  where id = call and me.id in (caller, callee)
    and status in ('ringing', 'active');
end
$$;

create function public.ice_servers() returns jsonb
language sql stable security definer set search_path = '' as $$
  select value from private.settings
  where key = 'ice_servers' and private.my_family() is not null
$$;

-- Who may see and do what ---------------------------------------------------

alter table public.reactions enable row level security;
alter table public.calls enable row level security;
alter table private.settings enable row level security;
alter table private.return_codes enable row level security;

revoke all on public.reactions, public.calls from anon, authenticated;
grant select on public.reactions, public.calls to authenticated;

create policy "see my family's reactions" on public.reactions for select
  to authenticated using (family_id = (select private.my_family()));
create policy "see my own calls" on public.calls for select
  to authenticated using ((select auth.uid()) in (caller, callee));

drop policy "see my family's messages" on public.messages;
create policy "see my family's messages" on public.messages for select
  to authenticated using (
    family_id = (select private.my_family())
    and created_at > now() - interval '180 days'
    and (
      kind not in ('sos', 'location')
      or created_at > now() - interval '30 days'
    )
  );

revoke all on function
  private.forget_presence(), private.long_code(),
  private.note(uuid, uuid, text, text, text), private.require_admin(),
  private.tidy_messages(uuid), private.keep_an_admin(uuid)
  from public;

revoke all on function
  public.rename_family(text), public.remove_member(uuid),
  public.set_admin(uuid, boolean),
  public.update_profile(text, integer, text, text),
  public.my_return_code(), public.make_return_code(uuid),
  public.rejoin_family(text),
  public.send_message(text, bigint, double precision, double precision),
  public.delete_message(bigint), public.react(bigint, text),
  public.mark_read(bigint), public.start_call(uuid, text),
  public.answer_call(uuid, text), public.end_call(uuid), public.ice_servers()
  from public, anon;
grant execute on function
  public.rename_family(text), public.remove_member(uuid),
  public.set_admin(uuid, boolean),
  public.update_profile(text, integer, text, text),
  public.my_return_code(), public.make_return_code(uuid),
  public.rejoin_family(text),
  public.send_message(text, bigint, double precision, double precision),
  public.delete_message(bigint), public.react(bigint, text),
  public.mark_read(bigint), public.start_call(uuid, text),
  public.answer_call(uuid, text), public.end_call(uuid), public.ice_servers()
  to authenticated;

alter publication supabase_realtime
  add table public.families, public.reactions, public.calls;
