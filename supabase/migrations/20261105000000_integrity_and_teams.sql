-- Records can't be faked, and houses run their own teams.
--
-- 1. Credits come from verified houses only, and never to the person
--    issuing them: no one credits themselves.
-- 2. A role keeps the house and author it was posted with.
-- 3. A house post or event names no person; a personal one names its author.
-- 4. A private, deactivated or blocking profile's details stay hidden.
-- 5. House owners add and remove members; people are told when a house or
--    a project adds them.

-- 1. Credits -------------------------------------------------------------------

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
  )
$$;

create or replace function private.no_self_credit()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.credit_state = 'proposed'
     and new.person_id is not null
     and new.person_id = new.issued_by then
    raise exception 'You cannot issue a credit to yourself';
  end if;
  return new;
end;
$$;

drop trigger if exists project_people_no_self_credit on public.project_people;
create trigger project_people_no_self_credit
  before insert or update on public.project_people
  for each row execute function private.no_self_credit();

-- 2. Roles ---------------------------------------------------------------------

alter policy "roles: create" on public.roles
  with check (
    author_id = (select private.current_person_id())
    and (house_id is null or house_id in (select private.my_house_ids()))
  );

create or replace function private.keep_role_owner()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if current_setting('role', true) = 'service_role' then
    return new;
  end if;
  new.house_id := old.house_id;
  new.author_id := old.author_id;
  new.id := old.id;
  return new;
end;
$$;

drop trigger if exists roles_keep_owner on public.roles;
create trigger roles_keep_owner
  before update on public.roles
  for each row execute function private.keep_role_owner();

-- 3. Posts and events ----------------------------------------------------------

alter policy "posts: write own" on public.posts
  with check (
    (author_house_id is null and author_id = (select private.current_person_id()))
    or (author_house_id in (select private.my_house_ids()) and author_id is null)
  );

alter policy "events: create" on public.events
  with check (
    (host_house_id is null and host_person_id = (select private.current_person_id()))
    or (host_house_id in (select private.my_house_ids()) and host_person_id is null)
  );

-- 4. Profile details -----------------------------------------------------------

create or replace function public.profile_details(person text)
returns jsonb
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform private.hit('profile views', 60, 3000);
  return (
    select case
      when p.id = private.current_person_id() then p.details
      else coalesce((
        select jsonb_object_agg(d.key, d.value)
        from jsonb_each(p.details) d
        where (p.detail_visibility ->> d.key) = 'public'
           or ((p.detail_visibility ->> d.key) = 'productions' and exists (
                select 1
                from public.house_members m
                join public.houses h on h.id = m.house_id
                where m.person_id = private.current_person_id()
                  and h.verification = 'verified'))
      ), '{}'::jsonb)
    end
    from public.people p
    where p.id = person
      and (
        p.id = private.current_person_id()
        or (not p.is_private
            and p.deactivated_at is null
            and p.id not in (select private.blocked_me_ids()))
      )
  );
end;
$$;

-- 5. Teams ---------------------------------------------------------------------

create or replace function private.is_house_owner(h text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (
    select 1 from public.house_members
    where house_id = h and person_id = private.current_person_id() and role = 'owner'
  )
$$;

-- The owner adds someone on Art and Artist to the team; they're told.
create or replace function public.add_house_member(
  house text,
  person text,
  member_title text,
  can_issue boolean
)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  h public.houses;
begin
  if not private.is_house_owner(house) then
    raise exception 'Only the owner can add people to the team';
  end if;
  if not exists (
    select 1 from public.people
    where id = person and deactivated_at is null
  ) then
    raise exception 'No such person';
  end if;
  select * into h from public.houses where id = house;
  insert into public.house_members (house_id, person_id, role, title, can_issue_credits)
  values (house, person, 'member', coalesce(trim(member_title), ''), coalesce(can_issue, false))
  on conflict (house_id, person_id) do nothing;
  if found then
    insert into public.notifications
      (person_id, actor_house_id, actor_label, body, target_type, target_id)
    values
      (person, house, h.name, ' added you to its team. You can now act for it.',
       'profile', null);
  end if;
end;
$$;

-- The owner takes someone off the team; the owner stays.
create or replace function public.remove_house_member(house text, person text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if not private.is_house_owner(house) then
    raise exception 'Only the owner can change the team';
  end if;
  delete from public.house_members
  where house_id = house and person_id = person and role <> 'owner';
end;
$$;

-- Everyone at the house sees who is on the team (names and titles).
create or replace function public.house_team(house text)
returns table (person_id text, role text, title text, can_issue_credits boolean)
language sql
stable
security definer
set search_path = public, private
as $$
  select m.person_id, m.role, m.title, m.can_issue_credits
  from public.house_members m
  where m.house_id = house and private.is_house_member(house)
  order by (m.role = 'owner') desc, m.joined_at
$$;

revoke all on function public.add_house_member(text, text, text, boolean) from public, anon;
revoke all on function public.remove_house_member(text, text) from public, anon;
revoke all on function public.house_team(text) from public, anon;
grant execute on function public.add_house_member(text, text, text, boolean) to authenticated;
grant execute on function public.remove_house_member(text, text) to authenticated;
grant execute on function public.house_team(text) to authenticated;

-- Someone added to a project is told privately.
create or replace function private.tell_added()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pr public.projects;
  by_house text;
  label text;
begin
  if new.person_id is null or new.person_id = private.current_person_id() then
    return new;
  end if;
  select * into pr from public.projects where id = new.project_id;
  select ph.house_id into by_house
  from public.project_houses ph where ph.project_id = new.project_id and ph.is_lead;
  label := coalesce(
    (select name from public.houses where id = by_house),
    (select name from public.people where id = pr.owner_id),
    'Someone'
  );
  insert into public.notifications
    (person_id, actor_person_id, actor_house_id, actor_label, body, target_type, target_id)
  values
    (new.person_id, case when by_house is null then pr.owner_id end, by_house, label,
     ' added you to ' || pr.title || ' as ' || new.working_role ||
       '. Only you and the production see this.',
     'profile', null);
  return new;
end;
$$;

drop trigger if exists project_people_tell_added on public.project_people;
create trigger project_people_tell_added
  after insert on public.project_people
  for each row execute function private.tell_added();
