-- Joining a house's team is an invitation the person accepts.
--
-- Until now the owner's "Add to team" put the person straight on the team:
-- they could act for the house (and appeared on its team) before they'd
-- agreed. Now add_house_member sends an invitation; the person joins only
-- when they accept it (or declines it), and the owner can withdraw it.
-- add_house_member keeps its name and arguments, so older apps still work
-- (their "added" now means "invited").

alter table public.notifications drop constraint notifications_target_type_check;
alter table public.notifications add constraint notifications_target_type_check
  check (target_type in ('profile', 'conversation', 'interest', 'project', 'person',
                         'house_project', 'event', 'role', 'house_invite'));

create table public.house_invites (
  id                text primary key default private.new_id(),
  house_id          text not null references public.houses (id) on delete cascade,
  person_id         text not null references public.people (id) on delete cascade,
  title             text not null default '',
  can_issue_credits boolean not null default false,
  invited_by        text references public.people (id) on delete set null,
  status            text not null default 'pending'
                    check (status in ('pending', 'accepted', 'declined', 'withdrawn')),
  created_at        timestamptz not null default now(),
  answered_at       timestamptz
);

-- One open invitation per person per house.
create unique index house_invites_open_idx on public.house_invites (house_id, person_id)
  where status = 'pending';
create index house_invites_person_idx on public.house_invites (person_id);

alter table public.house_invites enable row level security;
-- The person invited and the house's team can see it; nobody writes it
-- directly (the functions below do).
create policy "house_invites: invitee or team" on public.house_invites
  for select using (
    person_id = (select private.current_person_id())
    or house_id in (select private.my_house_ids())
  );
revoke all on public.house_invites from anon;
revoke insert, update, delete on public.house_invites from authenticated;
grant select on public.house_invites to authenticated;

-- The owner invites someone (the old name, so older apps keep working).
create or replace function public.add_house_member(house text, person text, member_title text, can_issue boolean)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  h public.houses;
  inv text;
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
  if exists (select 1 from public.house_members where house_id = house and person_id = person) then
    return;
  end if;
  if private.blocked_with(person) then
    raise exception 'Cannot invite this person';
  end if;
  perform private.hit('house invites', 10, 50);
  select * into h from public.houses where id = house;

  -- Already invited: the invitation is updated, not sent again.
  update public.house_invites
    set title = coalesce(trim(member_title), ''), can_issue_credits = coalesce(can_issue, false)
    where house_id = house and person_id = person and status = 'pending'
    returning id into inv;
  if inv is not null then
    return;
  end if;

  insert into public.house_invites (house_id, person_id, title, can_issue_credits, invited_by)
  values (house, person, coalesce(trim(member_title), ''), coalesce(can_issue, false),
          private.current_person_id())
  returning id into inv;
  insert into public.notifications
    (person_id, actor_house_id, actor_label, body, target_type, target_id, to_review)
  values
    (person, house, h.name, ' invited you to join its team.', 'house_invite', inv, true);
end;
$$;

-- The person invited joins.
create or replace function public.accept_house_invite(invite text)
returns text
language plpgsql
security definer
set search_path = public, private
as $$
declare
  i public.house_invites;
  me text := private.current_person_id();
begin
  select * into i from public.house_invites where id = invite for update;
  if i.id is null or i.person_id is distinct from me then
    raise exception 'No invitation for you here';
  end if;
  if i.status <> 'pending' then
    raise exception 'This invitation is no longer open';
  end if;
  update public.house_invites set status = 'accepted', answered_at = now() where id = invite;
  insert into public.house_members (house_id, person_id, role, title, can_issue_credits)
  values (i.house_id, me, 'member', i.title, i.can_issue_credits)
  on conflict (house_id, person_id) do nothing;
  -- The house's team hears about it (a house notification).
  insert into public.notifications (house_id, actor_person_id, actor_label, body, target_type, target_id)
  select i.house_id, me, p.name, ' joined the team.', 'person', me
  from public.people p where p.id = me;
  update public.notifications set read_at = coalesce(read_at, now())
    where person_id = me and target_type = 'house_invite' and target_id = invite;
  return i.house_id;
end;
$$;

-- The person invited says no.
create or replace function public.decline_house_invite(invite text)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  me text := private.current_person_id();
begin
  update public.house_invites set status = 'declined', answered_at = now()
    where id = invite and person_id = me and status = 'pending';
  if not found then
    raise exception 'No invitation for you here';
  end if;
  update public.notifications set read_at = coalesce(read_at, now())
    where person_id = me and target_type = 'house_invite' and target_id = invite;
end;
$$;

-- The owner removes someone, or withdraws their invitation.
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
  update public.house_invites set status = 'withdrawn', answered_at = now()
    where house_id = house and person_id = person and status = 'pending';
end;
$$;

-- A house's open invitations, for its team.
create or replace function public.house_team_invites(house text)
returns table (id text, person_id text, title text, can_issue_credits boolean, created_at timestamptz)
language sql
stable
security definer
set search_path = public, private
as $$
  select i.id, i.person_id, i.title, i.can_issue_credits, i.created_at
  from public.house_invites i
  where i.house_id = house and i.status = 'pending' and private.is_house_member(house)
  order by i.created_at
$$;

revoke execute on function public.accept_house_invite(text) from public, anon;
revoke execute on function public.decline_house_invite(text) from public, anon;
revoke execute on function public.house_team_invites(text) from public, anon;
grant execute on function public.accept_house_invite(text) to authenticated;
grant execute on function public.decline_house_invite(text) to authenticated;
grant execute on function public.house_team_invites(text) to authenticated;
