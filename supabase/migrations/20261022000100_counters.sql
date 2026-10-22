-- Counts shown on cards ("140 interested", likes, comments, "helpful"),
-- kept on the row and moved by triggers so lists don't count rows.
-- Seeded rows start from the sample numbers.

alter table public.posts
  add column like_count integer not null default 0 check (like_count >= 0),
  add column comment_count integer not null default 0 check (comment_count >= 0);

alter table public.events
  add column interested_count integer not null default 0 check (interested_count >= 0);

alter table public.reviews
  add column helpful_count integer not null default 0 check (helpful_count >= 0);

grant select (interested_count) on public.events to anon, authenticated;

create or replace function private.bump_count()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  step int := case when tg_op = 'INSERT' then 1 else -1 end;
  row_ record := case when tg_op = 'INSERT' then new else old end;
begin
  case tg_table_name
    when 'post_likes' then
      update public.posts set like_count = greatest(like_count + step, 0) where id = row_.post_id;
    when 'post_comments' then
      update public.posts set comment_count = greatest(comment_count + step, 0) where id = row_.post_id;
    when 'event_interest' then
      update public.events set interested_count = greatest(interested_count + step, 0) where id = row_.event_id;
    when 'review_helpful' then
      update public.reviews set helpful_count = greatest(helpful_count + step, 0) where id = row_.review_id;
  end case;
  return null;
end;
$$;

create trigger post_likes_count after insert or delete on public.post_likes
  for each row execute function private.bump_count();
create trigger post_comments_count after insert or delete on public.post_comments
  for each row execute function private.bump_count();
create trigger event_interest_count after insert or delete on public.event_interest
  for each row execute function private.bump_count();
create trigger review_helpful_count after insert or delete on public.review_helpful
  for each row execute function private.bump_count();

-- The app can't set the counters itself.
revoke insert, update on public.posts from anon, authenticated;
grant insert (id, author_id, author_house_id, body, project_id, project_label, media, aspect, video_duration)
  on public.posts to authenticated;
revoke update on public.reviews from anon, authenticated;
grant update (stars, body, spoiler) on public.reviews to authenticated;
revoke insert on public.reviews from anon, authenticated;
grant insert (id, project_id, person_id, stars, body, spoiler) on public.reviews to authenticated;
revoke insert, update on public.events from anon, authenticated;
grant insert (id, type, title, host_person_id, host_house_id, city, venue, online, joining_url, link,
              starts_at, ends_at, summary, cover_path, project_id, speaker_ids, audience, capacity,
              by_request)
  on public.events to authenticated;
grant update (type, title, city, venue, online, joining_url, link, starts_at, ends_at, summary,
              cover_path, speaker_ids, audience, capacity, by_request, closed, cancelled, changed)
  on public.events to authenticated;

-- A house can speak for itself in a thread (a house the sample has no
-- members for); people always send as themselves.
alter table public.messages alter column sender_id drop not null;
alter table public.messages
  add constraint messages_sender check (sender_id is not null or as_house_id is not null);
