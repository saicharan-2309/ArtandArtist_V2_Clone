-- Load check: fills the database with a realistic volume of data, times the
-- queries the app makes as a busy signed-in user, then rolls everything
-- back. Changes nothing.
--
--   npx supabase db query --linked -f supabase/tests/load_check.sql
--   npx supabase db query --linked "vacuum full"     (afterwards: gives back the space)
--
-- Keep it under the API's 100-second limit and the plan's disk size; a
-- rolled-back load leaves dead space until the vacuum.
--
-- The heavy user ('lp1') acts for a busy house ('lh1'), is in 2,000 chats
-- and has thousands of notifications, so the timings are a worst case.

begin;
set local statement_timeout = '170s';

create temp table t (n serial, query text, ms numeric, rows_out bigint) on commit drop;
grant all on t to authenticated;
grant all on sequence t_n_seq to authenticated;

create or replace function pg_temp.time_it(label text, sql text) returns void
language plpgsql as $f$
declare
  j json;
begin
  execute 'explain (analyze, format json) ' || sql into j;
  insert into t (query, ms, rows_out)
  values (label, round(((j -> 0 ->> 'Execution Time')::numeric), 1),
          ((j -> 0 -> 'Plan' ->> 'Actual Rows')::numeric)::bigint);
end;
$f$;
grant execute on function pg_temp.time_it(text, text) to authenticated;

-- Data (triggers off while loading; counters and inbox order aren't measured) -----
set local session_replication_role = replica;

insert into profiles (id) select 'acct_lp' || g from generate_series(1, 20000) g;
insert into people (id, account_id, name, headline, craft, city)
select 'lp' || g, 'acct_lp' || g,
       (array['Kiran','Aditi','Tara','Ravi','Meera','Arjun','Rhea','Vikram','Devika','Sameer','Ishaan',
              'Nandini','Anvi','Raghu','Dev','Sana','Lakshmi','Farhan','Zoya','Kabir','Priya','Nikhil',
              'Omar','Teja','Harini','Suresh','Divya','Manoj','Pooja','Rahul','Sneha','Varun','Keerthi',
              'Gautam','Anjali','Rohit','Swathi','Naveen','Bhavya','Charan'])[1 + g % 40] || ' ' ||
       (array['Varma','Ghosh','Menon','Kumar','Krishnan','Rao','Sen','Ali','Bose','Pillai','Reddy',
              'Iyer','Nair','Shah','Das','Gupta','Mehta','Joshi','Patel','Naidu','Shetty','Kapoor',
              'Chopra','Mishra','Bhat','Hegde','Kulkarni','Desai','Thomas','George','Mathew','Paul',
              'Fernandes','Khan','Siddiqui','Sharma','Verma','Singh','Chauhan','Yadav'])[1 + (g / 40) % 40],
       (array['Director of Photography','Editor','Actor','Gaffer','Producer'])[1 + g % 5],
       (array['cinematographer','editor','actor','lighting','production'])[1 + g % 5],
       (array['Hyderabad','Mumbai','Chennai','Kochi','Bengaluru'])[1 + g % 5]
from generate_series(1, 20000) g;

insert into houses (id, name, city, verification)
select 'lh' || g, 'House ' || g, 'Hyderabad', 'verified' from generate_series(1, 500) g;
insert into house_members (house_id, person_id, role, can_issue_credits)
select 'lh' || h, 'lp' || ((h - 1) * 3 + k), case k when 1 then 'owner' else 'member' end, true
from generate_series(1, 500) h, generate_series(1, 3) k;

-- 10,000 projects; the busy house has 400 of them.
insert into projects (id, title, format, stage, shared, updated_at)
select 'lpr' || g, 'Project ' || g, 'Feature film · Telugu', 'Development', g % 10 <> 0,
       now() - (g || ' minutes')::interval
from generate_series(1, 10000) g;
insert into project_houses (project_id, house_id)
select 'lpr' || g, case when g <= 400 then 'lh1' else 'lh' || (1 + g % 500) end
from generate_series(1, 10000) g;

insert into project_people (project_id, person_id, working_role, credit_state, credit_line)
select 'lpr' || (1 + g % 10000), 'lp' || (1 + (g * 7) % 20000), 'Crew',
       (array['none','proposed','accepted','accepted','accepted'])[1 + g % 5], 'Crew'
from generate_series(1, 50000) g;

-- 8,000 roles; the busy house has 300.
insert into roles (id, kind, title, house_id, author_id, visibility, status, closes_on, created_at)
select 'lro' || g, 'crew', 'Role ' || g,
       case when g <= 300 then 'lh1' when g % 3 = 0 then null else 'lh' || (1 + g % 500) end,
       case when g > 300 and g % 3 = 0 then 'lp' || (1 + g % 20000) end,
       case when g % 10 = 0 then 'private' else 'open' end, 'open',
       current_date + (g % 30), now() - (g || ' minutes')::interval
from generate_series(1, 8000) g;

insert into interests (role_id, person_id, note, created_at)
select 'lro' || (1 + g % 8000), 'lp' || (1 + (g * 13) % 20000), 'Interested',
       now() - (g || ' seconds')::interval
from generate_series(1, 60000) g
on conflict do nothing;

-- 30,000 chats; lp1 is in 2,000 of them.
insert into conversations (id, kind, updated_at)
select 'lc' || g, 'direct', now() - (g || ' seconds')::interval from generate_series(1, 30000) g;
insert into conversation_parties (conversation_id, person_id)
select 'lc' || g, case when g <= 2000 then 'lp1' else 'lp' || (2 + g % 19999) end
from generate_series(1, 30000) g;
insert into conversation_parties (conversation_id, person_id)
select 'lc' || g, 'lp' || (2 + (g * 31) % 19999) from generate_series(1, 30000) g
on conflict do nothing;
insert into messages (conversation_id, sender_id, body, created_at)
select 'lc' || (1 + g % 30000), 'lp' || (2 + (g * 31) % 19999), 'Message ' || g,
       now() - (g || ' seconds')::interval
from generate_series(1, 120000) g;
update conversation_parties set updated_at = now() - ((substr(conversation_id, 3))::int || ' seconds')::interval
where conversation_id like 'lc%';

-- 90,000 notifications; lp1 has 2,250, the busy house 1,500.
insert into notifications (person_id, house_id, actor_label, body, target_type, created_at)
select case when g % 40 = 1 then 'lp1' when g % 60 = 2 then null else 'lp' || (2 + g % 19999) end,
       case when g % 60 = 2 then 'lh1' end, 'Someone', ' did something.', 'profile',
       now() - (g || ' seconds')::interval
from generate_series(1, 90000) g;

insert into follows (follower_id, person_id)
select 'lp' || (1 + g % 20000), 'lp' || (1 + (g * 17 + g / 20000) % 20000)
from generate_series(1, 80000) g
where (1 + g % 20000) <> (1 + (g * 17 + g / 20000) % 20000)
on conflict do nothing;
insert into follows (follower_id, person_id)
select 'lp1', 'lp' || g from generate_series(2, 301) g on conflict do nothing;

insert into posts (author_id, body, created_at)
select 'lp' || (1 + g % 20000), 'Post ' || g, now() - (g || ' seconds')::interval
from generate_series(1, 25000) g;
insert into post_likes (post_id, person_id)
select p.id, 'lp' || (1 + (row_number() over () * 7) % 20000)
from posts p, generate_series(1, 3) k
where p.body like 'Post %'
on conflict do nothing;

set local session_replication_role = origin;
analyze;

-- Queries, as the busy user -------------------------------------------------------------

set local role authenticated;
set local request.jwt.claims to '{"sub":"acct_lp1","role":"authenticated"}';

-- A signed-in user writing: a message (moves both sides of the chat up the inbox).
select pg_temp.time_it('Send a message',
  $$insert into messages (conversation_id, sender_id, body) values ('lc1', 'lp1', 'Hello')$$);

select pg_temp.time_it('Discover: newest open roles',
  $$select id, title from roles where status = 'open' and visibility = 'open' order by created_at desc limit 20$$);
select pg_temp.time_it('Discover: people search',
  $$select id, name from search_people('Kiran Reddy', 20, 0)$$);
select pg_temp.time_it('Discover: people search with a typo',
  $$select id, name from search_people('Kiran Redy', 20, 0)$$);
select pg_temp.time_it('Discover: people search by craft and city',
  $$select id, name from search_people('editor kochi', 20, 0)$$);
select pg_temp.time_it('Discover: role search',
  $$select id from search_roles('Role 123', 20, 0)$$);
select pg_temp.time_it('Discover: project search',
  $$select id from search_projects('Project 77', 20, 0)$$);
select pg_temp.time_it('Discover: house search',
  $$select id from search_houses('House 12', 20, 0)$$);
select pg_temp.time_it('Home feed: posts by people I follow',
  $$select p.id from posts p where p.author_id in (select person_id from follows where follower_id = 'lp1') order by p.created_at desc limit 20$$);
select pg_temp.time_it('Inbox: my latest chats',
  $$select c.id from conversations c order by c.updated_at desc limit 30$$);
select pg_temp.time_it('Inbox (as the app asks): my latest chats',
  $$select cp.conversation_id, c.kind from conversation_parties cp join conversations c on c.id = cp.conversation_id where cp.person_id = 'lp1' order by cp.updated_at desc limit 30$$);
select pg_temp.time_it('Inbox (as the app asks): the house''s latest chats',
  $$select cp.conversation_id from conversation_parties cp where cp.house_id = 'lh1' order by cp.updated_at desc limit 30$$);
select pg_temp.time_it('Chat: latest 50 messages',
  $$select id, body from messages where conversation_id = 'lc1' order by created_at desc limit 50$$);
select pg_temp.time_it('Notifications: latest 30',
  $$select id from notifications order by created_at desc limit 30$$);
select pg_temp.time_it('Notifications (as the app asks): mine, latest 30',
  $$select id from notifications where person_id = 'lp1' order by created_at desc limit 30$$);
select pg_temp.time_it('Notifications (as the app asks): my unread count',
  $$select count(*) from notifications where person_id = 'lp1' and read_at is null$$);
select pg_temp.time_it('Notifications: unread count',
  $$select count(*) from notifications where read_at is null$$);
select pg_temp.time_it('House home: newest interest in our roles',
  $$select i.id from interests i join roles r on r.id = i.role_id where r.house_id = 'lh1' and not i.withdrawn order by i.created_at desc limit 50$$);
select pg_temp.time_it('House: our projects',
  $$select p.id from projects p join project_houses ph on ph.project_id = p.id where ph.house_id = 'lh1' order by p.updated_at desc limit 30$$);
select pg_temp.time_it('Project page: people and credits',
  $$select id from project_people where project_id = 'lpr7'$$);
select pg_temp.time_it('Profile: someone''s accepted credits',
  $$select id from project_people where person_id = 'lp5' and credit_state = 'accepted'$$);
select pg_temp.time_it('Discover: newest shared projects',
  $$select id from projects order by updated_at desc limit 20$$);

reset role;
select n, query, ms, rows_out,
  (select pg_size_pretty(pg_database_size(current_database()))) as db_size_during
from t order by n;
rollback;
