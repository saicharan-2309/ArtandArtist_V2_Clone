-- "Kiran is hosting an event" and "Kiran shared a new project", to everyone
-- following them (or the house hosting), each with its own switch in
-- Settings > Notifications (on to start). Same pattern as new posts.
--
-- Backward compatible: older apps don't know the two switches (they stay
-- on). Turning a switch off means no notification at all, so no push, no
-- sound and no pop-up for that kind.

alter table public.person_settings
  add column if not exists notify_events boolean not null default true,
  add column if not exists notify_projects boolean not null default true;

-- A new event, to everyone following its host. A host adding several events
-- within an hour is said once until it's read.
create or replace function private.notify_event()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  who text;
  host text := coalesce(new.host_person_id, new.host_house_id);
  snippet text := nullif(left(regexp_replace(btrim(new.title), '\s+', ' ', 'g'), 120), '');
begin
  if coalesce(new.cancelled, false) then
    return null;
  end if;
  if new.host_person_id is not null then
    select name into who from public.people
    where id = new.host_person_id and deactivated_at is null;
  else
    select name into who from public.houses where id = new.host_house_id;
  end if;
  if who is null then
    return null;
  end if;
  insert into public.notifications
    (person_id, actor_person_id, actor_house_id, actor_label, body, detail,
     target_type, target_id)
  select f.follower_id, new.host_person_id, new.host_house_id, who,
         ' is hosting an event.', snippet, 'event', new.id
  from public.follows f
  join public.people p on p.id = f.follower_id and p.deactivated_at is null
  left join public.person_settings s on s.person_id = f.follower_id
  where (case when new.host_person_id is not null then f.person_id = new.host_person_id
              else f.house_id = new.host_house_id end)
    and f.follower_id is distinct from new.host_person_id
    and coalesce(s.notify_events, true)
    and not (new.host_person_id is not null
             and private.blocked_between(f.follower_id, new.host_person_id))
    and not exists (
      select 1 from public.notifications n
      where n.person_id = f.follower_id
        and n.target_type = 'event'
        and coalesce(n.actor_person_id, n.actor_house_id) = host
        and n.read_at is null
        and n.created_at > now() - interval '1 hour');
  return null;
end;
$$;

drop trigger if exists notify_event on public.events;
create trigger notify_event after insert on public.events
  for each row execute function private.notify_event();

-- A project shared for the first time (published as shared, or switched to
-- shared later), to everyone following its owner. Sharing it again after
-- switching it off and on says nothing new.
create or replace function private.notify_project()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  who text;
  snippet text := nullif(left(regexp_replace(btrim(coalesce(new.public_title, new.title)), '\s+', ' ', 'g'), 120), '');
begin
  if not coalesce(new.shared, false)
     or new.owner_id is null
     or (tg_op = 'UPDATE' and coalesce(old.shared, false)) then
    return null;
  end if;
  select name into who from public.people
  where id = new.owner_id and deactivated_at is null;
  if who is null then
    return null;
  end if;
  insert into public.notifications
    (person_id, actor_person_id, actor_label, body, detail, target_type, target_id)
  select f.follower_id, new.owner_id, who,
         ' shared a new project.', snippet, 'project', new.id
  from public.follows f
  join public.people p on p.id = f.follower_id and p.deactivated_at is null
  left join public.person_settings s on s.person_id = f.follower_id
  where f.person_id = new.owner_id
    and f.follower_id is distinct from new.owner_id
    and coalesce(s.notify_projects, true)
    and not private.blocked_between(f.follower_id, new.owner_id)
    and not exists (
      select 1 from public.notifications n
      where n.person_id = f.follower_id
        and n.target_type = 'project'
        and n.target_id = new.id);
  return null;
end;
$$;

drop trigger if exists notify_project on public.projects;
create trigger notify_project after insert or update of shared on public.projects
  for each row execute function private.notify_project();

-- A deleted event or project takes its notifications with it.
create or replace function private.forget_event_notifications()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  delete from public.notifications where target_type = 'event' and target_id = old.id;
  return null;
end;
$$;

drop trigger if exists forget_event_notifications on public.events;
create trigger forget_event_notifications after delete on public.events
  for each row execute function private.forget_event_notifications();

create or replace function private.forget_project_notifications()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  delete from public.notifications where target_type = 'project' and target_id = old.id;
  return null;
end;
$$;

drop trigger if exists forget_project_notifications on public.projects;
create trigger forget_project_notifications after delete on public.projects
  for each row execute function private.forget_project_notifications();

revoke execute on function private.notify_event() from public, anon, authenticated;
revoke execute on function private.notify_project() from public, anon, authenticated;
revoke execute on function private.forget_event_notifications() from public, anon, authenticated;
revoke execute on function private.forget_project_notifications() from public, anon, authenticated;
