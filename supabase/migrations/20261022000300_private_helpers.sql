-- Brings a database built from the first versions of these migrations up
-- to date: helpers move to the `private` schema (same functions, so the
-- policies and triggers using them keep working), every function is
-- re-created with its current body, and pg_trgm moves to `extensions`.
-- On a database built from the current files it changes nothing.

create schema if not exists private;
grant usage on schema private to anon, authenticated, service_role;

do $$
declare
  f text;
begin
  foreach f in array array['requesting_user_id()', 'set_updated_at()', 'new_id()', 'current_person_id()', 'is_house_member(text)', 'can_edit_project(text)', 'project_is_public(text)', 'can_manage_role(text)', 'in_conversation(text)', 'can_manage_event(text)', 'can_issue_on(text)', 'may_message(text, text)', 'touch_conversation()', 'bump_count()', 'keep_credited_name()', 'guard_interest()'] loop
    if to_regprocedure('public.' || f) is not null then
      execute format('alter function public.%s set schema private', f);
    end if;
  end loop;
end;
$$;

do $$
begin
  if exists (select 1 from pg_extension e join pg_namespace n on n.oid = e.extnamespace
             where e.extname = 'pg_trgm' and n.nspname = 'public') then
    alter extension pg_trgm set schema extensions;
  end if;
end;
$$;

create or replace function private.requesting_user_id()
returns text
language sql
stable
set search_path = ''
as $$
  select nullif(auth.jwt() ->> 'sub', '')
$$;

create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function private.new_id()
returns text
language sql
volatile
set search_path = ''
as $$
  select replace(gen_random_uuid()::text, '-', '')
$$;

create or replace function private.current_person_id()
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select id from public.people where account_id = private.requesting_user_id()
$$;

create or replace function private.is_house_member(h text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.house_members
    where house_id = h and person_id = private.current_person_id()
  )
$$;

create or replace function private.can_edit_project(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.projects where id = p and owner_id = private.current_person_id()
  ) or exists (
    select 1 from public.project_houses ph
    join public.house_members m on m.house_id = ph.house_id
    where ph.project_id = p and m.person_id = private.current_person_id()
  )
$$;

create or replace function private.project_is_public(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select coalesce((select shared from public.projects where id = p), false)
$$;

create or replace function private.can_manage_role(r text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.roles
    where id = r
      and (author_id = private.current_person_id()
           or (house_id is not null and private.is_house_member(house_id)))
  )
$$;

create or replace function private.in_conversation(c text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.conversation_parties cp
    where cp.conversation_id = c
      and (cp.person_id = private.current_person_id()
           or (cp.house_id is not null and private.is_house_member(cp.house_id)))
  )
$$;

create or replace function private.touch_conversation()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  update public.conversations set updated_at = new.created_at where id = new.conversation_id;
  return new;
end;
$$;

create or replace function private.can_manage_event(e text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.events
    where id = e
      and (host_person_id = private.current_person_id()
           or (host_house_id is not null and private.is_house_member(host_house_id)))
  )
$$;

create or replace function public.start_conversation(
  with_person text,
  with_house text,
  as_house text,
  kind text,
  label text,
  detail text,
  ref_id text,
  media_path text
)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  existing text;
  cid text;
begin
  if me is null then
    raise exception 'Sign in first';
  end if;
  if (with_person is null) = (with_house is null) then
    raise exception 'Choose one person or house';
  end if;
  if as_house is not null and not private.is_house_member(as_house) then
    raise exception 'You do not act for this house';
  end if;
  if with_person is not null and exists (
    select 1 from public.blocks
    where (blocker_id = with_person and blocked_id = me)
       or (blocker_id = me and blocked_id = with_person)
  ) then
    raise exception 'Cannot message this person';
  end if;

  select c.id into existing
  from public.conversations c
  join public.conversation_parties a on a.conversation_id = c.id
  join public.conversation_parties b on b.conversation_id = c.id
  where coalesce(c.ref_id, '') = coalesce(start_conversation.ref_id, '')
    and (case when as_house is null then a.person_id = me else a.house_id = as_house end)
    and (case when with_person is null then b.house_id = with_house else b.person_id = with_person end)
  limit 1;
  if existing is not null then
    return existing;
  end if;

  -- A new thread with a person respects who they take messages from, unless
  -- it is about their interest in one of the caller's roles.
  if with_person is not null and not private.may_message(with_person, as_house)
     and not exists (
       select 1 from public.interests i
       where i.person_id = with_person and i.role_id = start_conversation.ref_id
         and private.can_manage_role(i.role_id)
     ) then
    raise exception 'This person only takes messages from some people';
  end if;

  insert into public.conversations (kind, label, detail, ref_id, media_path)
  values (coalesce(start_conversation.kind, 'direct'), coalesce(label, ''), coalesce(detail, ''),
          start_conversation.ref_id, start_conversation.media_path)
  returning id into cid;

  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, case when as_house is null then me end, as_house);
  insert into public.conversation_parties (conversation_id, person_id, house_id)
  values (cid, with_person, with_house);
  return cid;
end;
$$;

create or replace function public.event_joining_url(e text)
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select ev.joining_url from public.events ev
  where ev.id = e
    and (private.can_manage_event(e) or exists (
      select 1 from public.event_requests r
      where r.event_id = e and r.person_id = private.current_person_id() and r.status = 'confirmed'
    ))
$$;

create or replace function public.house_team_size(h text)
returns integer
language sql
stable
security definer
set search_path = public, private
as $$
  select count(*)::int from public.house_members where house_id = h
$$;

create or replace function public.role_interest_count(r text)
returns integer
language sql
stable
security definer
set search_path = public, private
as $$
  select count(*)::int from public.interests where role_id = r and not withdrawn
$$;

create or replace function public.search_people(q text, max_results int default 20, skip int default 0)
returns setof public.people
language sql
stable
set search_path = public, private, extensions
as $$
  select p.* from public.people p
  left join public.person_settings s on s.person_id = p.id
  where not p.is_private
    and p.deactivated_at is null
    and coalesce(s.show_in_search, true)
    and (coalesce(q, '') = ''
         or p.search_vector @@ websearch_to_tsquery('simple', q)
         or p.name % q)
  order by
    case when coalesce(q, '') = '' then 0
         else ts_rank(p.search_vector, websearch_to_tsquery('simple', q)) + similarity(p.name, q)
    end desc,
    p.name
  limit least(max_results, 50)
  offset skip
$$;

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

create or replace function private.keep_credited_name()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.credit_state = 'accepted' and new.credited_name is null then
    new.credited_name := coalesce(
      (select name from public.people where id = new.person_id), new.name);
  end if;
  return new;
end;
$$;

create or replace function private.can_issue_on(p text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.project_houses ph
    join public.house_members m on m.house_id = ph.house_id
    join public.houses h on h.id = ph.house_id
    where ph.project_id = p
      and m.person_id = private.current_person_id()
      and m.can_issue_credits
      and h.verification = 'verified'
  ) or exists (
    select 1 from public.projects where id = p and owner_id = private.current_person_id()
  )
$$;

create or replace function public.issue_credit(record_id text, line text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pp public.project_people;
begin
  select * into pp from public.project_people where id = record_id for update;
  if pp.id is null then raise exception 'Not found'; end if;
  if not private.can_issue_on(pp.project_id) then
    raise exception 'You cannot issue credits on this project';
  end if;
  if pp.credit_state = 'accepted' then raise exception 'Already accepted'; end if;
  if coalesce(trim(line), '') = '' then raise exception 'Write the credit line'; end if;
  update public.project_people
    set credit_state = 'proposed', credit_line = trim(line), correction = null,
        issued_by = private.current_person_id(), issued_at = now()
    where id = record_id;
  if pp.person_id is not null then
    insert into public.notifications (person_id, actor_house_id, actor_label, body, target_type, target_id, to_review)
    select pp.person_id, ph.house_id, h.name,
           ' issued you a credit on ' || coalesce(p.public_title, p.title) || '.', 'profile', record_id, true
    from public.projects p
    left join public.project_houses ph on ph.project_id = p.id and ph.is_lead
    left join public.houses h on h.id = ph.house_id
    where p.id = pp.project_id;
  end if;
end;
$$;

create or replace function public.accept_credit(record_id text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  update public.project_people
    set credit_state = 'accepted', accepted_at = now(), correction = null
    where id = record_id and person_id = private.current_person_id() and credit_state = 'proposed';
  if not found then raise exception 'No credit waiting for you here'; end if;
end;
$$;

create or replace function public.ask_credit_change(record_id text, request_kind text, why text)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pp public.project_people;
  rid text;
begin
  select * into pp from public.project_people where id = record_id for update;
  if pp.id is null or pp.person_id is distinct from private.current_person_id() then
    raise exception 'Not your record';
  end if;
  if request_kind = 'correction' and pp.credit_state not in ('proposed', 'correction') then
    raise exception 'Only a pending credit can be corrected';
  end if;
  if request_kind = 'amendment' and pp.credit_state <> 'accepted' then
    raise exception 'Only an accepted credit can be amended';
  end if;
  insert into public.credit_requests (project_person_id, person_id, kind, reason)
  values (record_id, pp.person_id, request_kind, coalesce(why, ''))
  returning id into rid;
  if request_kind = 'correction' then
    update public.project_people set credit_state = 'correction', correction = why where id = record_id;
  elsif request_kind = 'not_me' then
    update public.project_people
      set not_me = true, person_id = null, credit_state = 'none',
          name = coalesce(name, (select name from public.people where id = pp.person_id))
      where id = record_id;
  end if;
  return rid;
end;
$$;

create or replace function public.answer_credit_request(request_id text, decision text, new_line text default null)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  r public.credit_requests;
  pp public.project_people;
begin
  select * into r from public.credit_requests where id = request_id for update;
  select * into pp from public.project_people where id = r.project_person_id for update;
  if r.id is null or not private.can_issue_on(pp.project_id) then
    raise exception 'You cannot answer this';
  end if;
  if r.status <> 'open' then raise exception 'Already answered'; end if;
  if decision not in ('revised', 'kept', 'declined') then raise exception 'Unknown decision'; end if;
  update public.credit_requests
    set status = decision, response = new_line, resolved_by = private.current_person_id(), resolved_at = now()
    where id = request_id;
  if decision = 'revised' then
    -- A revision goes back to the person to accept.
    update public.project_people
      set credit_state = 'proposed', credit_line = coalesce(nullif(trim(new_line), ''), credit_line),
          correction = null, issued_at = now(), credited_name = null
      where id = pp.id;
  elsif pp.credit_state = 'correction' then
    update public.project_people set credit_state = 'proposed', correction = null where id = pp.id;
  end if;
end;
$$;

create or replace function public.create_house(
  house_name text, house_city text, house_about text, house_makes text[],
  house_website text, my_title text
)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
  hid text;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if coalesce(trim(house_name), '') = '' then raise exception 'Name the house'; end if;
  insert into public.houses (name, city, about, makes, website, created_by)
  values (trim(house_name), coalesce(house_city, ''), coalesce(house_about, ''),
          coalesce(house_makes, '{}'), nullif(trim(house_website), ''), me)
  returning id into hid;
  insert into public.house_members (house_id, person_id, role, title, can_issue_credits)
  values (hid, me, 'owner', coalesce(nullif(trim(my_title), ''), 'Owner'), true);
  return hid;
end;
$$;

create or replace function private.guard_interest()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if current_setting('role', true) = 'service_role' then
    return new;
  end if;
  if not private.can_manage_role(old.role_id) then
    new.review := old.review;
  end if;
  if old.person_id is distinct from private.current_person_id() then
    new.note := old.note;
    new.answers := old.answers;
    new.withdrawn := old.withdrawn;
  end if;
  new.role_id := old.role_id;
  new.person_id := old.person_id;
  return new;
end;
$$;

create or replace function private.may_message(target text, as_house text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select case coalesce((select who_can_message from public.person_settings where person_id = target), 'everyone')
    when 'everyone' then true
    when 'productions' then as_house is not null
    when 'following' then exists (
      select 1 from public.follows
      where follower_id = target
        and (person_id = private.current_person_id() or (as_house is not null and house_id = as_house))
    )
  end
$$;


-- One update rule for event requests.
drop policy if exists "event_requests: update" on public.event_requests;
drop policy if exists "event_requests: host decides" on public.event_requests;
drop policy if exists "event_requests: withdraw own" on public.event_requests;
create policy "event_requests: update" on public.event_requests
  for update using (
    person_id = private.current_person_id() or private.can_manage_event(event_id)
  ) with check (
    private.can_manage_event(event_id)
    or (person_id = private.current_person_id() and status = 'withdrawn')
  );


-- Function access ----------------------------------------------------------------------------
-- Helpers: callable by the roles whose queries the policies check, never
-- over the API (the private schema isn't exposed). Trigger functions: nobody.
revoke all on all functions in schema private from public;
grant execute on function
  private.requesting_user_id(), private.new_id(), private.current_person_id(),
  private.is_house_member(text), private.can_edit_project(text), private.project_is_public(text),
  private.can_manage_role(text), private.in_conversation(text), private.can_manage_event(text),
  private.can_issue_on(text), private.may_message(text, text)
  to anon, authenticated, service_role;

-- Actions the app calls: signed-in users only.
revoke execute on function
  public.issue_credit(text, text), public.accept_credit(text),
  public.ask_credit_change(text, text, text), public.answer_credit_request(text, text, text),
  public.create_house(text, text, text, text[], text, text),
  public.start_conversation(text, text, text, text, text, text, text, text),
  public.event_joining_url(text)
  from public, anon;
grant execute on function
  public.issue_credit(text, text), public.accept_credit(text),
  public.ask_credit_change(text, text, text), public.answer_credit_request(text, text, text),
  public.create_house(text, text, text, text[], text, text),
  public.start_conversation(text, text, text, text, text, text, text, text),
  public.event_joining_url(text)
  to authenticated;
