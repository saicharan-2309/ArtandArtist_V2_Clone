-- Build 40: "Kiran started following you" and "Kiran shared a new post",
-- each with its own switch in Settings > Notifications (on to start).
--
-- Backward compatible: older apps don't know the two switches (they stay
-- on) and open a post notification on the profile page; its push opens
-- the notifications list.

alter table public.person_settings
  add column if not exists notify_follows boolean not null default true,
  add column if not exists notify_posts boolean not null default true;

alter table public.notifications drop constraint notifications_target_type_check;
alter table public.notifications add constraint notifications_target_type_check
  check (target_type in ('profile', 'conversation', 'interest', 'project', 'person',
                         'house_project', 'event', 'role', 'house_invite', 'post'));

-- Either of two people blocked the other.
create or replace function private.blocked_between(a text, b text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.blocks
    where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a)
  )
$$;

revoke execute on function private.blocked_between(text, text) from public, anon, authenticated;

-- A new follower. Following, unfollowing and following again says so at
-- most once a week.
create or replace function private.notify_follow()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  who text;
  back boolean;
begin
  if new.person_id is null or new.person_id = new.follower_id then
    return null;
  end if;
  select name into who from public.people
  where id = new.follower_id and deactivated_at is null;
  if who is null
     or exists (select 1 from public.people where id = new.person_id and deactivated_at is not null)
     or not coalesce((select notify_follows from public.person_settings
                      where person_id = new.person_id), true)
     or private.blocked_between(new.follower_id, new.person_id)
     or exists (select 1 from public.notifications
                where person_id = new.person_id
                  and actor_person_id = new.follower_id
                  and target_type = 'person'
                  and target_id = new.follower_id
                  and created_at > now() - interval '7 days') then
    return null;
  end if;
  back := exists (select 1 from public.follows
                  where follower_id = new.person_id and person_id = new.follower_id);
  insert into public.notifications
    (person_id, actor_person_id, actor_label, body, target_type, target_id)
  values (new.person_id, new.follower_id, who,
          case when back then ' followed you back. You''re now connected.'
               else ' started following you.' end,
          'person', new.follower_id);
  return null;
end;
$$;

drop trigger if exists notify_follow on public.follows;
create trigger notify_follow after insert on public.follows
  for each row execute function private.notify_follow();

-- A new post, to everyone following its author (connections included).
-- Someone posting several times in an hour is said once until it's read.
create or replace function private.notify_post()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  who text;
  author text := coalesce(new.author_id, new.author_house_id);
  snippet text := nullif(left(regexp_replace(btrim(new.body), '\s+', ' ', 'g'), 120), '');
begin
  if new.author_id is not null then
    select name into who from public.people
    where id = new.author_id and deactivated_at is null;
  else
    select name into who from public.houses where id = new.author_house_id;
  end if;
  if who is null then
    return null;
  end if;
  insert into public.notifications
    (person_id, actor_person_id, actor_house_id, actor_label, body, detail,
     target_type, target_id)
  select f.follower_id, new.author_id, new.author_house_id, who,
         case
           when snippet is null and jsonb_array_length(new.media) > 0
                and new.media -> 0 ->> 'kind' = 'video' then ' shared a new video.'
           when snippet is null and jsonb_array_length(new.media) > 0 then ' shared a new photo.'
           else ' shared a new post.'
         end,
         snippet, 'post', new.id
  from public.follows f
  join public.people p on p.id = f.follower_id and p.deactivated_at is null
  left join public.person_settings s on s.person_id = f.follower_id
  where (case when new.author_id is not null then f.person_id = new.author_id
              else f.house_id = new.author_house_id end)
    and f.follower_id is distinct from new.author_id
    and coalesce(s.notify_posts, true)
    and not (new.author_id is not null
             and private.blocked_between(f.follower_id, new.author_id))
    and not exists (
      select 1 from public.notifications n
      where n.person_id = f.follower_id
        and n.target_type = 'post'
        and coalesce(n.actor_person_id, n.actor_house_id) = author
        and n.read_at is null
        and n.created_at > now() - interval '1 hour');
  return null;
end;
$$;

drop trigger if exists notify_post on public.posts;
create trigger notify_post after insert on public.posts
  for each row execute function private.notify_post();

-- A deleted post takes its notifications with it.
create or replace function private.forget_post_notifications()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  delete from public.notifications where target_type = 'post' and target_id = old.id;
  return null;
end;
$$;

drop trigger if exists forget_post_notifications on public.posts;
create trigger forget_post_notifications after delete on public.posts
  for each row execute function private.forget_post_notifications();

create index if not exists notifications_post_idx on public.notifications (target_id)
  where target_type = 'post';

revoke execute on function private.notify_follow() from public, anon, authenticated;
revoke execute on function private.notify_post() from public, anon, authenticated;
revoke execute on function private.forget_post_notifications() from public, anon, authenticated;
