-- What the home screen widgets need while the app is closed. The phone's own
-- key is the permission, as for device_sync.

-- Who is where, in a few words, for the family widget.
create function public.device_family(device_key text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'name', f.name,
    'people', (
      select jsonb_agg(jsonb_build_object(
        'id', m.id, 'name', m.name, 'color', m.color, 'battery', m.battery,
        'me', m.id = me.id, 'at', m.located_at,
        'paused', coalesce(m.paused_until > now(), false),
        'way', (select t.name from public.trips t where t.member_id = m.id),
        'place', (
          select p.name from public.places p
          where p.family_id = f.id
            and private.meters(m.lat, m.lng, p.lat, p.lng) <= p.radius
          order by p.created_at limit 1
        )
      ) order by m.joined_at)
      from public.members m where m.family_id = f.id
    )
  )
  from private.devices d
  join public.members me on me.id = d.member_id
  join public.families f on f.id = me.family_id
  where d.key = device_key
$$;

-- "Where are you?" from the home screen. Null for a key that is no longer good.
create function public.device_ask(device_key text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members;
begin
  select m.* into me from public.members m
  join private.devices d on d.member_id = m.id
  where d.key = device_key;
  if me.id is null then
    return null;
  end if;
  if exists (
    select 1 from public.messages
    where member_id = me.id and kind = 'ask'
      and created_at > now() - interval '20 seconds'
  ) then
    return 'asked';
  end if;
  insert into public.messages (family_id, member_id, member_name, kind)
  values (me.family_id, me.id, me.name, 'ask');
  return 'asked';
end
$$;

revoke all on function
  public.device_family(text), public.device_ask(text) from public;
grant execute on function
  public.device_family(text), public.device_ask(text) to anon, authenticated;
