-- Lets the person who called for help say that they are fine. The call then
-- stops showing on the family's phones.

alter table public.messages add column resolved_at timestamptz;

create function public.cancel_sos() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me public.members := private.me();
begin
  update public.messages set resolved_at = now()
  where member_id = me.id and kind = 'sos' and resolved_at is null;
  if found then
    insert into public.messages (family_id, member_id, member_name, kind, body)
    values (me.family_id, me.id, me.name, 'reply', 'أنا بخير، لغيت نداء النجدة');
  end if;
end
$$;

revoke all on function public.cancel_sos() from public, anon;
grant execute on function public.cancel_sos() to authenticated;
