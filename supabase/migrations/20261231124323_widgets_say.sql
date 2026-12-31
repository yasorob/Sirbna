-- Two more home screen widgets: a ready answer with one tap, and the last
-- lines of the family chat. The phone's own key is the permission, as before.

-- A ready answer from the home screen. Null for a key that is no longer good.
create function public.device_say(device_key text, word text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me public.members;
begin
  if word is null or word not in ('#fine', '#home', '#arrived') then
    raise exception 'unknown_word';
  end if;
  select m.* into me from public.members m
  join private.devices d on d.member_id = m.id
  where d.key = device_key;
  if me.id is null then
    return null;
  end if;
  if exists (
    select 1 from public.messages
    where member_id = me.id and kind = 'reply'
      and created_at > now() - interval '5 seconds'
  ) then
    return 'said';
  end if;
  insert into public.messages (family_id, member_id, member_name, kind, body)
  values (me.family_id, me.id, me.name, 'reply', word);
  return 'said';
end
$$;

revoke all on function public.device_say(text, text) from public;
grant execute on function public.device_say(text, text) to anon, authenticated;

-- As before, with the last lines of the family chat. Nothing private.
create or replace function public.device_family(device_key text) returns jsonb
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
    ),
    'lines', coalesce((
      select jsonb_agg(to_jsonb(l) order by l.id)
      from (
        select g.id, g.kind, g.member_name as name, g.extra,
          g.created_at as at, g.member_id = me.id as mine,
          case g.media when 'photo' then '📷' when 'voice' then '🎤'
            else left(g.body, 120) end as body
        from public.messages g
        where g.family_id = f.id and g.deleted_at is null
          and g.created_at > now() - interval '7 days'
        order by g.id desc limit 4
      ) l
    ), '[]')
  )
  from private.devices d
  join public.members me on me.id = d.member_id
  join public.families f on f.id = me.family_id
  where d.key = device_key
$$;
