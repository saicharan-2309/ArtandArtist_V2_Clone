-- Moderation in the app: moderators read reports and act on them.
--
-- Until now reports could only be read in the Supabase dashboard, and a
-- reported post was saved as its author only (not which post). Reports now
-- also keep the exact item (item_type/item_id), and moderators (see
-- private.moderators) get:
--   am_moderator()                 whether to show the Reports screen
--   moderation_reports(open_only)  reports with names and the reported text
--   resolve_report(report, action, note)
--      'dismissed' (no action), 'removed' (the post, review, role, event or
--      project is taken down) or 'warned' (the person or house is told why);
--      the reporter is thanked either way.

alter table public.reports
  add column if not exists item_type   text,
  add column if not exists item_id     text,
  add column if not exists action      text check (action in ('dismissed', 'removed', 'warned')),
  add column if not exists resolved_by text references public.people (id) on delete set null,
  add column if not exists resolved_at timestamptz,
  add column if not exists note        text;

grant insert (item_type, item_id) on public.reports to authenticated;

create or replace function private.is_moderator()
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select exists (select 1 from private.moderators where person_id = private.current_person_id())
$$;
revoke execute on function private.is_moderator() from public, anon, authenticated;

create or replace function public.am_moderator()
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select private.is_moderator()
$$;

-- What a report is about, in words, for the moderator.
create or replace function private.report_item_text(kind text, ref text, author text)
returns text
language sql
stable
security definer
set search_path = public, private
as $$
  select case kind
    when 'post' then (select left(coalesce(body, '(a photo or video post)'), 400) from public.posts where id = ref)
    when 'role' then (select title || coalesce(' · ' || nullif(project_label, ''), '') || E'\n' || left(about, 300) from public.roles where id = ref)
    when 'event' then (select title || E'\n' || left(summary, 300) from public.events where id = ref)
    when 'project' then (select coalesce(public_title, title) || E'\n' || left(logline, 300) from public.projects where id = ref)
    when 'review' then (select left(body, 400) from public.reviews where project_id = ref and person_id = author)
  end
$$;
revoke execute on function private.report_item_text(text, text, text) from public, anon, authenticated;

create or replace function public.moderation_reports(open_only boolean default true)
returns table (
  id text, sent timestamptz, reason text, details text, subject text, status text, action text,
  reporter_id text, reporter_name text,
  target_type text, target_id text, target_name text,
  item_type text, item_id text, item_text text,
  resolved_at timestamptz, resolved_by_name text, note text
)
language plpgsql
stable
security definer
set search_path = public, private
as $$
begin
  if not private.is_moderator() then
    raise exception 'Only moderators can see reports';
  end if;
  return query
    select r.id, r.created_at, r.reason, r.details, r.subject, r.status, r.action,
           r.reporter_id, rp.name,
           r.target_type, r.target_id, coalesce(tp.name, th.name),
           r.item_type, r.item_id, private.report_item_text(r.item_type, r.item_id, r.target_id),
           r.resolved_at, mp.name, r.note
    from public.reports r
    left join public.people rp on rp.id = r.reporter_id
    left join public.people tp on tp.id = r.target_id
    left join public.houses th on th.id = r.target_id
    left join public.people mp on mp.id = r.resolved_by
    where not open_only or r.status <> 'closed'
    order by r.created_at desc
    limit 200;
end;
$$;

create or replace function public.resolve_report(report text, decision text, moderator_note text default null)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  r public.reports;
  me text := private.current_person_id();
  what text;
begin
  if not private.is_moderator() then
    raise exception 'Only moderators can act on reports';
  end if;
  if decision not in ('dismissed', 'removed', 'warned') then
    raise exception 'Unknown decision';
  end if;
  select * into r from public.reports where id = report for update;
  if r.id is null then raise exception 'No such report'; end if;

  if decision = 'removed' then
    case r.item_type
      when 'post' then delete from public.posts where id = r.item_id;
      when 'review' then delete from public.reviews where project_id = r.item_id and person_id = r.target_id;
      when 'role' then update public.roles
        set visibility = 'private', status = 'closed', closed_reason = 'Removed by Art and Artist moderators'
        where id = r.item_id;
      when 'event' then update public.events set cancelled = true where id = r.item_id;
      when 'project' then update public.projects set shared = false where id = r.item_id;
      else raise exception 'Nothing to remove for this report: warn the person instead';
    end case;
  end if;

  if decision in ('removed', 'warned') and r.target_id is not null then
    what := case r.item_type
      when 'post' then 'your post' when 'review' then 'your review' when 'role' then 'your role'
      when 'event' then 'your event' when 'project' then 'your project' else 'your account' end;
    insert into public.notifications (person_id, house_id, actor_label, body, target_type)
    select case when exists (select 1 from public.people where id = r.target_id) then r.target_id end,
           case when exists (select 1 from public.houses where id = r.target_id) then r.target_id end,
           'Art and Artist',
           case decision
             when 'removed' then ': we removed ' || what || ' after a report ("' || r.reason || '"). Please follow the Community guidelines; repeated problems can lead to suspension.'
             else ': ' || what || ' was reported ("' || r.reason || '"). Please follow the Community guidelines; repeated problems can lead to suspension.'
           end,
           'profile'
    where exists (select 1 from public.people where id = r.target_id)
       or exists (select 1 from public.houses where id = r.target_id);
  end if;

  if r.reporter_id is not null then
    insert into public.notifications (person_id, actor_label, body, target_type)
    values (r.reporter_id, 'Art and Artist', ': thanks for your report about ' || r.subject || '. We''ve reviewed it'
            || case when decision = 'dismissed' then ' and found it within our guidelines.' else ' and taken action.' end,
            'profile');
  end if;

  update public.reports
    set status = 'closed', action = decision, resolved_by = me, resolved_at = now(),
        note = nullif(trim(moderator_note), '')
    where id = report;
end;
$$;

revoke execute on function public.am_moderator() from public, anon;
revoke execute on function public.moderation_reports(boolean) from public, anon;
revoke execute on function public.resolve_report(text, text, text) from public, anon;
grant execute on function public.am_moderator() to authenticated;
grant execute on function public.moderation_reports(boolean) to authenticated;
grant execute on function public.resolve_report(text, text, text) to authenticated;
