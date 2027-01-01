-- An admin can say that someone may not leave by themselves, and the day route
-- is kept as long as the history of places.

-- Until now everyone but a child could always leave. Nothing changes for those
-- whose rights were set before.
update public.members set rights = array_append(rights, 'leave')
where rights is not null and role <> 'child' and not 'leave' = any (rights);

create or replace function private.role_rights(role text) returns text[]
language sql immutable set search_path = '' as $$
  select case role
    when 'deputy' then array['places', 'invite', 'checks', 'meet', 'messages', 'people', 'family', 'leave']
    when 'child' then array['meet']
    else array['places', 'invite', 'checks', 'meet', 'leave']
  end
$$;

create or replace function private.can(who public.members, wanted text) returns boolean
language sql immutable set search_path = '' as $$
  select who.role = 'admin'
    or wanted = any (coalesce(who.rights, private.role_rights(who.role)))
$$;

create or replace function public.route_of(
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
        and at > now() - interval '30 days'
      order by at limit 5000
    ) r
  ), '[]');
end
$$;

create or replace function private.tidy_plans() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.route_points where at < now() - interval '30 days';
  delete from public.trips where started_at < now() - interval '12 hours';
  delete from public.meetups where expires_at < now();
  delete from private.media where created_at < now() - interval '30 days';
  delete from private.direct_media where created_at < now() - interval '30 days';
  delete from public.direct
  where created_at < now() - interval '180 days'
    or (kind = 'location' and created_at < now() - interval '30 days');
end
$$;
