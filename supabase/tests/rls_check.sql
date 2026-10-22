-- Access rules, checked as Aditi, Kiran, Tara, Sameer, Vikram and a signed-out user.
-- Everything runs in one transaction that is rolled back, so it changes nothing.
--   npx supabase db query --linked -f supabase/tests/rls_check.sql
-- Every row of the result should have ok = true.

begin;

create temp table r (n serial, who text, check_name text, ok boolean) on commit drop;
grant all on r to authenticated, anon;
grant all on sequence r_n_seq to authenticated, anon;

insert into profiles (id) values ('test_aditi'), ('test_kiran'), ('test_sameer'), ('test_tara'), ('test_vikram');
update people set account_id = 'test_' || id where id in ('aditi', 'kiran', 'sameer', 'tara', 'vikram');

create or replace function pg_temp.expect_error(who text, label text, stmt text) returns void
language plpgsql as $f$
begin
  begin
    execute stmt;
    insert into r (who, check_name, ok) values (who, label, false);
  exception when others then
    insert into r (who, check_name, ok) values (who, label, true);
  end;
end;
$f$;
grant execute on function pg_temp.expect_error(text, text, text) to authenticated, anon;

set local role authenticated;

-- Aditi: member of Konark (can issue) and Tidewater (cannot) ------------------
set local request.jwt.claims to '{"sub":"test_aditi","role":"authenticated"}';
insert into r (who, check_name, ok) values
  ('aditi', 'sees Kaal (private Konark project)', exists (select 1 from projects where id = 'kaal')),
  ('aditi', 'sees both house-only roles', (select count(*) from roles where visibility = 'private') = 2),
  ('aditi', 'sees interest in Konark roles', (select count(*) from interests i join roles ro on ro.id = i.role_id where ro.house_id = 'konark') >= 4),
  ('aditi', 'does not see interest in Kiran''s own roles', not exists (select 1 from interests i join roles ro on ro.id = i.role_id where ro.author_id = 'kiran')),
  ('aditi', 'sees Konark notifications', exists (select 1 from notifications where house_id = 'konark')),
  ('aditi', 'does not see Kiran''s notifications', not exists (select 1 from notifications where person_id = 'kiran')),
  ('aditi', 'sees the house''s chats', exists (select 1 from conversation_parties where house_id = 'konark')),
  ('aditi', 'sees Konark''s team', (select count(*) from house_members where house_id = 'konark') = 2),
  ('aditi', 'can issue credits on Neela Akasham', private.can_issue_on('neela')),
  ('aditi', 'cannot issue credits for Tidewater', not private.can_issue_on('backwaters')),
  ('aditi', 'sees Sameer''s correction request', exists (select 1 from credit_requests));
select pg_temp.expect_error('aditi', 'cannot mark herself verified', $$update people set verified = true where id = 'aditi'$$);
select pg_temp.expect_error('aditi', 'cannot set a credit as accepted directly', $$update project_people set credit_state = 'accepted' where id = 'a-neela-pending-ravi'$$);
select pg_temp.expect_error('aditi', 'cannot create a house row directly', $$insert into houses (name) values ('Fake House')$$);
select pg_temp.expect_error('aditi', 'cannot add herself to a house', $$insert into house_members (house_id, person_id) values ('saffron', 'aditi')$$);
select public.issue_credit('a-neela-pending-ravi', 'Assistant Director');
insert into r (who, check_name, ok) values
  ('aditi', 'issue_credit works for Konark', (select credit_state from project_people where id = 'a-neela-pending-ravi') = 'proposed');
update interests set review = 'messaged' where id = 'k1';
insert into r (who, check_name, ok) values
  ('aditi', 'can mark interest "Messaged"', (select review from interests where id = 'k1') = 'messaged');
select public.create_house('Test Pictures', 'Chennai', 'Tamil features.', array['Features'], null, 'Producer');
insert into r (who, check_name, ok) values
  ('aditi', 'create_house makes her owner, pending', exists (
     select 1 from houses h join house_members m on m.house_id = h.id
     where h.name = 'Test Pictures' and m.person_id = 'aditi' and m.role = 'owner' and h.verification = 'pending'));

-- Kiran -------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"test_kiran","role":"authenticated"}';
insert into r (who, check_name, ok) values
  ('kiran', 'does not see Kaal', not exists (select 1 from projects where id = 'kaal')),
  ('kiran', 'does not see house-only roles', not exists (select 1 from roles where visibility = 'private')),
  ('kiran', 'sees interest in his own roles', (select count(*) from interests i join roles ro on ro.id = i.role_id where ro.author_id = 'kiran') = 3),
  ('kiran', 'does not see interest in Konark roles', not exists (select 1 from interests i join roles ro on ro.id = i.role_id where ro.house_id = 'konark')),
  ('kiran', 'sees his chats', exists (select 1 from conversations)),
  ('kiran', 'does not see Konark team', not exists (select 1 from house_members)),
  ('kiran', 'sees his own private email', exists (select 1 from people_private where person_id = 'kiran')),
  ('kiran', 'cannot see Tara''s private email', not exists (select 1 from people_private where person_id = 'tara'));
select public.accept_credit((select id from project_people where project_id = 'faultlines' and person_id = 'kiran' and credit_state = 'proposed'));
insert into r (who, check_name, ok) values
  ('kiran', 'accept_credit works and keeps his name', exists (
     select 1 from project_people where project_id = 'faultlines' and person_id = 'kiran'
       and credit_state = 'accepted' and credited_name = 'Kiran Varma' and credit_line like 'DoP, Episode 6%'));
select pg_temp.expect_error('kiran', 'cannot accept someone else''s credit', $$select public.accept_credit((select id from project_people where person_id = 'sameer' and project_id = 'neeliraat' and credit_state = 'correction'))$$);
insert into person_settings (person_id, who_can_message) values ('kiran', 'productions')
  on conflict (person_id) do update set who_can_message = 'productions';

-- Tara ---------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"test_tara","role":"authenticated"}';
insert into r (who, check_name, ok) values
  ('tara', 'sees only her own notifications', not exists (select 1 from notifications where person_id <> 'tara' or house_id is not null)),
  ('tara', 'cannot see Kiran''s chats', not exists (select 1 from conversation_parties where person_id = 'kiran'));
select pg_temp.expect_error('tara', 'cannot message Kiran (productions only)', $$select public.start_conversation('kiran', null, null, 'direct', '', '', null, null)$$);

-- Sameer ---------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"test_sameer","role":"authenticated"}';
insert into r (who, check_name, ok) values
  ('sameer', 'sees his own correction request', exists (select 1 from credit_requests)),
  ('sameer', 'sees his event request', exists (select 1 from event_requests where id = 'er-sameer')),
  ('sameer', 'does not see Sana''s event request', not exists (select 1 from event_requests where id = 'er-sana'));
select pg_temp.expect_error('sameer', 'cannot confirm his own event request', $$update event_requests set status = 'confirmed' where id = 'er-sameer'$$);
update event_requests set status = 'withdrawn' where id = 'er-sameer';
insert into r (who, check_name, ok) values
  ('sameer', 'can withdraw his event request', (select status from event_requests where id = 'er-sameer') = 'withdrawn');
update interests set review = 'messaged' where person_id = 'sameer';

-- Aditi again, as Konark: Kiran takes messages from productions.
set local request.jwt.claims to '{"sub":"test_aditi","role":"authenticated"}';
insert into r (who, check_name, ok) values
  ('aditi', 'can message Kiran as Konark', public.start_conversation('kiran', null, 'konark', 'direct', '', '', 'x-test', null) is not null);

-- Vikram sent interest in Konark's DoP role (Aditi marked it "Messaged").
set local request.jwt.claims to '{"sub":"test_vikram","role":"authenticated"}';
update interests set review = 'not_now', note = 'Updated note' where id = 'k1';
insert into r (who, check_name, ok) values
  ('vikram', 'can edit his own interest note', (select note from interests where id = 'k1') = 'Updated note'),
  ('vikram', 'cannot change Konark''s decision on it', (select review from interests where id = 'k1') = 'messaged'),
  ('vikram', 'does not see others'' interest', (select count(*) from interests) = 1);

-- Signing in (ensure_account) -------------------------------------------------------
reset role;
insert into people_private (person_id, email) values ('rhea', 'rhea+clerk_test@example.com')
  on conflict (person_id) do update set email = excluded.email;
set local role authenticated;

set local request.jwt.claims to '{"sub":"test_someone_else","role":"authenticated","email":"stranger@example.com"}';
insert into r (who, check_name, ok)
  select 'new', 'a new sign-in gets a fresh, not-yet-onboarded person',
         e.person_id <> 'rhea' and not e.onboarded and not e.linked
  from public.ensure_account('Stranger') e;

set local request.jwt.claims to '{"sub":"test_rhea","role":"authenticated","email":"RHEA+clerk_test@example.com"}';
insert into r (who, check_name, ok)
  select 'rhea', 'her verified email claims the waiting profile', e.person_id = 'rhea' and e.linked and e.onboarded
  from public.ensure_account() e;
insert into r (who, check_name, ok)
  select 'rhea', 'signing in again returns the same person', e.person_id = 'rhea' and not e.linked
  from public.ensure_account() e;

set local request.jwt.claims to '{"sub":"test_copycat","role":"authenticated","email":"rhea@example.com"}';
insert into r (who, check_name, ok)
  select 'copycat', 'a different email cannot claim her', e.person_id <> 'rhea'
  from public.ensure_account() e;

set local request.jwt.claims to '{"sub":"test_noemail","role":"authenticated"}';
insert into r (who, check_name, ok)
  select 'noemail', 'no email in the token still signs in, as a new person', e.person_id is not null and not e.linked
  from public.ensure_account() e;

-- Signed out ---------------------------------------------------------------------------
reset role;
set local role anon;
set local request.jwt.claims to '{"role":"anon"}';
select pg_temp.expect_error('anon', 'cannot call issue_credit', $$select public.issue_credit('a-neela-pending-ravi', 'x')$$);
select pg_temp.expect_error('anon', 'cannot call create_house', $$select public.create_house('x', '', '', null, null, '')$$);
select pg_temp.expect_error('anon', 'cannot call ensure_account', $$select public.ensure_account()$$);

reset role;
select who, check_name, ok from r order by n;
rollback;
