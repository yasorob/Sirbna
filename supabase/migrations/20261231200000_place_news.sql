-- The family hears when someone adds, changes or deletes a saved place. It is
-- a line in the chat like the others, so it comes with an alert.
create function private.tell_place() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  me public.members;
  place public.places := case when tg_op = 'DELETE' then old else new end;
begin
  -- Nobody, when the server itself tidies up or a whole family goes.
  select * into me from public.members
  where id = (select auth.uid()) and family_id = place.family_id;
  if me.id is null or not exists (
    select 1 from public.families where id = place.family_id
  ) then
    return null;
  end if;
  perform private.note(
    me.family_id, me.id, me.name,
    case tg_op
      when 'INSERT' then 'place_new'
      when 'DELETE' then 'place_gone'
      else 'place_changed'
    end,
    place.name
  );
  return null;
end
$$;

revoke all on function private.tell_place() from public;

create trigger place_told after insert or delete on public.places
  for each row execute function private.tell_place();
-- A new icon, color or alert setting is nobody's news.
create trigger place_change_told after update on public.places
  for each row when (
    (old.name, old.lat, old.lng) is distinct from (new.name, new.lat, new.lng)
  ) execute function private.tell_place();
