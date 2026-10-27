-- Clears the sample and test content before friends join. Keeps only
-- Akshay's account (bdb1f8b70a154f418790234598e43ec8). The sample data
-- can be restored from supabase/seed.sql.
begin;

create temporary table gone_accounts on commit drop as
  select account_id from public.people
  where id <> 'bdb1f8b70a154f418790234598e43ec8' and account_id is not null;

-- Content first (some of it only loses its owner when people go).
delete from public.conversations;
delete from public.notifications;
delete from public.reports;
delete from public.event_requests;
delete from public.events;
delete from public.interests;
delete from public.roles;
delete from public.post_likes;
delete from public.post_comments;
delete from public.posts;
delete from public.reviews;
delete from public.project_people;
delete from public.project_houses;
delete from public.projects;
delete from public.house_verifications;
delete from public.house_members;
delete from public.houses;
delete from public.follows;
delete from public.saved_items;
delete from public.blocks;

delete from public.people where id <> 'bdb1f8b70a154f418790234598e43ec8';
delete from public.push_tokens where profile_id in (select account_id from gone_accounts);
delete from public.data_requests where profile_id in (select account_id from gone_accounts);
delete from public.profiles where id in (select account_id from gone_accounts);
delete from private.rate_counts;

select
  (select count(*) from public.people) people,
  (select count(*) from public.profiles) accounts,
  (select count(*) from public.houses) houses,
  (select count(*) from public.projects) projects,
  (select count(*) from public.roles) roles,
  (select count(*) from public.posts) posts,
  (select count(*) from public.events) events,
  (select count(*) from public.conversations) chats;

commit;
