-- Scale. Measured with supabase/tests/load_check.sql (900k rows, a busy
-- user): row-level security was evaluated per row with a lookup each time,
-- so the inbox took 8 s and notifications half a second. Now:
--
-- 1. "Who am I" is computed once per query: `(select private.current_person_id())`.
-- 2. Membership checks compare against a set computed once per query
--    (my houses, chats, projects, roles, events) instead of a lookup per row.
-- 3. Indexes match how the app filters and sorts, and every foreign key is
--    indexed so deleting an account doesn't scan whole tables.
-- 4. The inbox sorts from the caller's own list of chats.
-- 5. Old read notifications are cleaned up nightly.

-- Sets of what the caller belongs to ---------------------------------------------------

create or replace function private.my_house_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select house_id from public.house_members where person_id = private.current_person_id()
$$;

create or replace function private.my_conversation_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select conversation_id from public.conversation_parties
  where person_id = private.current_person_id()
  union
  select conversation_id from public.conversation_parties
  where house_id in (select private.my_house_ids())
$$;

create or replace function private.my_role_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select id from public.roles where author_id = private.current_person_id()
  union
  select id from public.roles where house_id in (select private.my_house_ids())
$$;

create or replace function private.my_project_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select id from public.projects where owner_id = private.current_person_id()
  union
  select project_id from public.project_houses where house_id in (select private.my_house_ids())
$$;

create or replace function private.my_event_ids()
returns setof text
language sql
stable
security definer
set search_path = public, private
as $$
  select id from public.events where host_person_id = private.current_person_id()
  union
  select id from public.events where host_house_id in (select private.my_house_ids())
$$;

revoke all on function private.my_house_ids(), private.my_conversation_ids(), private.my_role_ids(),
  private.my_project_ids(), private.my_event_ids() from public;
grant execute on function private.my_house_ids(), private.my_conversation_ids(), private.my_role_ids(),
  private.my_project_ids(), private.my_event_ids() to anon, authenticated, service_role;

-- Policies -----------------------------------------------------------------------------------

alter policy "blocks: own" on public.blocks
  using ((blocker_id = (select private.current_person_id())))
  with check ((blocker_id = (select private.current_person_id())));

alter policy "consents: own" on public.consents
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "conversation_parties: own state" on public.conversation_parties
  using (((person_id = (select private.current_person_id())) OR ((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids())))))
  with check (((person_id = (select private.current_person_id())) OR ((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids())))));

alter policy "conversation_parties: read" on public.conversation_parties
  using (((conversation_id) in (select private.my_conversation_ids())));

alter policy "conversations: read" on public.conversations
  using (((id) in (select private.my_conversation_ids())));

alter policy "credit_requests: read" on public.credit_requests
  using (((person_id = (select private.current_person_id())) OR ((( SELECT project_people.project_id
   FROM project_people
  WHERE (project_people.id = credit_requests.project_person_id))) in (select private.my_project_ids()))));

alter policy "data_requests: ask" on public.data_requests
  with check (((profile_id = (select private.requesting_user_id())) AND (status = 'pending'::text)));

alter policy "data_requests: read own" on public.data_requests
  using ((profile_id = (select private.requesting_user_id())));

alter policy "event_interest: own" on public.event_interest
  with check ((person_id = (select private.current_person_id())));

alter policy "event_interest: remove own" on public.event_interest
  using ((person_id = (select private.current_person_id())));

alter policy "event_requests: ask" on public.event_requests
  with check (((person_id = (select private.current_person_id())) AND (status = 'pending'::text)));

alter policy "event_requests: read" on public.event_requests
  using (((person_id = (select private.current_person_id())) OR ((event_id) in (select private.my_event_ids()))));

alter policy "event_requests: update" on public.event_requests
  using (((person_id = (select private.current_person_id())) OR ((event_id) in (select private.my_event_ids()))))
  with check ((((event_id) in (select private.my_event_ids())) OR ((person_id = (select private.current_person_id())) AND (status = 'withdrawn'::text))));

alter policy "events: create" on public.events
  with check (((host_person_id = (select private.current_person_id())) OR ((host_house_id IS NOT NULL) AND ((host_house_id) in (select private.my_house_ids())))));

alter policy "events: manage" on public.events
  using (((id) in (select private.my_event_ids())))
  with check (((id) in (select private.my_event_ids())));

alter policy "follows: own" on public.follows
  with check ((follower_id = (select private.current_person_id())));

alter policy "follows: remove own" on public.follows
  using ((follower_id = (select private.current_person_id())));

alter policy "house_member_settings: own" on public.house_member_settings
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "house_members: leave" on public.house_members
  using (((person_id = (select private.current_person_id())) AND (role <> 'owner'::text)));

alter policy "house_members: read own houses" on public.house_members
  using (((house_id) in (select private.my_house_ids())));

alter policy "house_verifications: members read" on public.house_verifications
  using (((house_id) in (select private.my_house_ids())));

alter policy "house_verifications: members send" on public.house_verifications
  with check ((((house_id) in (select private.my_house_ids())) AND (submitted_by = (select private.current_person_id())) AND (status = 'pending'::text)));

alter policy "houses: members edit" on public.houses
  using (((id) in (select private.my_house_ids())))
  with check (((id) in (select private.my_house_ids())));

alter policy "interests: read" on public.interests
  using (((person_id = (select private.current_person_id())) OR ((role_id) in (select private.my_role_ids()))));

alter policy "interests: send own" on public.interests
  with check (((person_id = (select private.current_person_id())) AND (review IS NULL)));

alter policy "interests: update" on public.interests
  using (((person_id = (select private.current_person_id())) OR ((role_id) in (select private.my_role_ids()))))
  with check (((person_id = (select private.current_person_id())) OR ((role_id) in (select private.my_role_ids()))));

alter policy "messages: read" on public.messages
  using (((conversation_id) in (select private.my_conversation_ids())));

alter policy "messages: send" on public.messages
  with check (((sender_id = (select private.current_person_id())) AND ((conversation_id) in (select private.my_conversation_ids())) AND ((as_house_id IS NULL) OR ((as_house_id) in (select private.my_house_ids())))));

alter policy "notifications: mark read" on public.notifications
  using (((person_id = (select private.current_person_id())) OR ((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids())))))
  with check (((person_id = (select private.current_person_id())) OR ((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids())))));

alter policy "notifications: read" on public.notifications
  using (((person_id = (select private.current_person_id())) OR ((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids())))));

alter policy "media: delete own folder" on storage.objects
  using (((bucket_id = 'media'::text) AND ((storage.foldername(name))[1] = (select private.requesting_user_id()))));

alter policy "media: modify own folder" on storage.objects
  using (((bucket_id = 'media'::text) AND ((storage.foldername(name))[1] = (select private.requesting_user_id()))));

alter policy "media: upload own folder" on storage.objects
  with check (((bucket_id = 'media'::text) AND ((storage.foldername(name))[1] = (select private.requesting_user_id()))));

alter policy "payments: read own" on public.payments
  using ((profile_id = (select private.requesting_user_id())));

alter policy "people: create own" on public.people
  with check ((account_id = (select private.requesting_user_id())));

alter policy "people: read" on public.people
  using ((((NOT is_private) AND (deactivated_at IS NULL)) OR (id = (select private.current_person_id()))));

alter policy "people: update own" on public.people
  using ((id = (select private.current_person_id())))
  with check ((id = (select private.current_person_id())));

alter policy "people_private: own" on public.people_private
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "person_settings: own" on public.person_settings
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "post_comments: delete own" on public.post_comments
  using ((person_id = (select private.current_person_id())));

alter policy "post_comments: own" on public.post_comments
  with check ((person_id = (select private.current_person_id())));

alter policy "post_likes: own" on public.post_likes
  with check ((person_id = (select private.current_person_id())));

alter policy "post_likes: remove own" on public.post_likes
  using ((person_id = (select private.current_person_id())));

alter policy "posts: delete own" on public.posts
  using (((author_id = (select private.current_person_id())) OR ((author_house_id IS NOT NULL) AND ((author_house_id) in (select private.my_house_ids())))));

alter policy "posts: write own" on public.posts
  with check (((author_id = (select private.current_person_id())) OR ((author_house_id IS NOT NULL) AND ((author_house_id) in (select private.my_house_ids())))));

alter policy "profiles: read own" on public.profiles
  using ((id = (select private.requesting_user_id())));

alter policy "profiles: update own" on public.profiles
  using ((id = (select private.requesting_user_id())))
  with check ((id = (select private.requesting_user_id())));

alter policy "project_houses: members add" on public.project_houses
  with check (((house_id) in (select private.my_house_ids())));

alter policy "project_houses: read" on public.project_houses
  using ((private.project_is_public(project_id) OR ((project_id) in (select private.my_project_ids()))));

alter policy "project_people: read" on public.project_people
  using ((((credit_state = 'accepted'::text) AND private.project_is_public(project_id)) OR (person_id = (select private.current_person_id())) OR ((project_id) in (select private.my_project_ids()))));

alter policy "project_people: team adds" on public.project_people
  with check ((((project_id) in (select private.my_project_ids())) AND (credit_state = 'none'::text)));

alter policy "project_people: team edits" on public.project_people
  using (((project_id) in (select private.my_project_ids())))
  with check (((project_id) in (select private.my_project_ids())));

alter policy "project_people: team removes" on public.project_people
  using ((((project_id) in (select private.my_project_ids())) AND (credit_state = ANY (ARRAY['none'::text, 'proposed'::text]))));

alter policy "projects: create own" on public.projects
  with check ((owner_id = (select private.current_person_id())));

alter policy "projects: delete" on public.projects
  using (((id) in (select private.my_project_ids())));

alter policy "projects: edit" on public.projects
  using (((id) in (select private.my_project_ids())))
  with check (((id) in (select private.my_project_ids())));

alter policy "projects: read" on public.projects
  using ((shared OR ((id) in (select private.my_project_ids()))));

alter policy "push_tokens: own" on public.push_tokens
  using ((profile_id = (select private.requesting_user_id())))
  with check ((profile_id = (select private.requesting_user_id())));

alter policy "reports: send" on public.reports
  with check ((reporter_id = (select private.current_person_id())));

alter policy "review_helpful: own" on public.review_helpful
  with check ((person_id = (select private.current_person_id())));

alter policy "review_helpful: remove own" on public.review_helpful
  using ((person_id = (select private.current_person_id())));

alter policy "reviews: delete own" on public.reviews
  using ((person_id = (select private.current_person_id())));

alter policy "reviews: edit own" on public.reviews
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "reviews: write own" on public.reviews
  with check (((person_id = (select private.current_person_id())) AND (EXISTS ( SELECT 1
   FROM projects p
  WHERE ((p.id = reviews.project_id) AND p.shared AND (p.stage = 'Released'::text))))));

alter policy "roles: create" on public.roles
  with check ((((house_id IS NOT NULL) AND ((house_id) in (select private.my_house_ids()))) OR ((house_id IS NULL) AND (author_id = (select private.current_person_id())))));

alter policy "roles: manage" on public.roles
  using (((id) in (select private.my_role_ids())))
  with check (((id) in (select private.my_role_ids())));

alter policy "roles: read" on public.roles
  using (((visibility = 'open'::text) OR ((id) in (select private.my_role_ids()))));

alter policy "saved_items: own" on public.saved_items
  using ((person_id = (select private.current_person_id())))
  with check ((person_id = (select private.current_person_id())));

alter policy "verifications: read own" on public.verifications
  using ((profile_id = (select private.requesting_user_id())));

-- Inbox: each side keeps the thread's last activity, so "my latest chats"
-- reads one index.
alter table public.conversation_parties
  add column id bigint generated always as identity primary key,
  add column updated_at timestamptz not null default now();

update public.conversation_parties cp
  set updated_at = c.updated_at from public.conversations c where c.id = cp.conversation_id;

create index conversation_parties_person_recent_idx
  on public.conversation_parties (person_id, updated_at desc) where person_id is not null;
create index conversation_parties_house_recent_idx
  on public.conversation_parties (house_id, updated_at desc) where house_id is not null;
create index conversation_parties_conversation_idx on public.conversation_parties (conversation_id);

create or replace function private.touch_conversation()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  update public.conversations set updated_at = new.created_at where id = new.conversation_id;
  update public.conversation_parties set updated_at = new.created_at where conversation_id = new.conversation_id;
  return new;
end;
$$;

create index conversations_updated_idx on public.conversations (updated_at desc);

alter table public.follows add column id bigint generated always as identity primary key;

-- Lists the app shows --------------------------------------------------------------------------

create index roles_discover_idx on public.roles (created_at desc)
  where status = 'open' and visibility = 'open';
create index projects_discover_idx on public.projects (updated_at desc) where shared;
create index interests_role_recent_idx on public.interests (role_id, created_at desc);
create index notifications_person_unread_idx on public.notifications (person_id) where read_at is null;
create index notifications_house_unread_idx on public.notifications (house_id) where read_at is null;
create index events_upcoming_idx on public.events (starts_at) where not cancelled;
create index reviews_person_idx on public.reviews (person_id);

-- Every foreign key indexed ----------------------------------------------------------------------

create index blocks_blocked_idx on public.blocks (blocked_id);
create index credit_requests_person_idx on public.credit_requests (person_id);
create index credit_requests_resolved_by_idx on public.credit_requests (resolved_by);
create index data_requests_profile_idx on public.data_requests (profile_id);
create index event_interest_person_idx on public.event_interest (person_id);
create index event_requests_person_idx on public.event_requests (person_id);
create index events_host_house_idx on public.events (host_house_id);
create index events_host_person_idx on public.events (host_person_id);
create index events_project_idx on public.events (project_id);
create index house_verifications_house_idx on public.house_verifications (house_id);
create index house_verifications_submitted_by_idx on public.house_verifications (submitted_by);
create index houses_created_by_idx on public.houses (created_by);
create index messages_as_house_idx on public.messages (as_house_id);
create index messages_sender_idx on public.messages (sender_id);
create index notifications_actor_house_idx on public.notifications (actor_house_id);
create index notifications_actor_person_idx on public.notifications (actor_person_id);
create index post_comments_person_idx on public.post_comments (person_id);
create index post_likes_person_idx on public.post_likes (person_id);
create index posts_author_house_idx on public.posts (author_house_id);
create index posts_project_idx on public.posts (project_id);
create index project_people_issued_by_idx on public.project_people (issued_by);
create index reports_reporter_idx on public.reports (reporter_id);
create index review_helpful_person_idx on public.review_helpful (person_id);
create index roles_author_idx on public.roles (author_id);
create index roles_filled_by_idx on public.roles (filled_by);

-- Search: word matches and near-matches each use their own index ---------------------------------

create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns setof public.people
language sql
stable
set search_path = public, private, extensions
as $$
  with hits as (
    select p.id, ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) as score
    from public.people p
    where coalesce(q, '') <> '' and p.search_vector @@ websearch_to_tsquery('simple', q)
    union all
    select p.id, similarity(p.name, q)
    from public.people p
    where length(coalesce(q, '')) >= 3 and p.name % q
  ),
  best as (
    select id, max(score) as score from hits group by id
  )
  select p.* from best b
  join public.people p on p.id = b.id
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private and p.deactivated_at is null and coalesce(s.show_in_search, true)
  order by b.score desc, p.name
  limit least(max_results, 50)
  offset skip
$$;

-- Housekeeping -------------------------------------------------------------------------------------
-- Read notifications older than six months go; unread ones stay.

create extension if not exists pg_cron;

select cron.schedule(
  'prune-read-notifications',
  '30 3 * * *',
  $$delete from public.notifications where read_at is not null and created_at < now() - interval '180 days'$$
);
