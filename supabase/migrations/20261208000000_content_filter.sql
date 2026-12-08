-- A filter for objectionable words in everything members write.
--
-- Apple (App Review Guideline 1.2) and Google Play (User Generated Content)
-- require "a method for filtering objectionable material from being
-- posted", alongside reporting and blocking (which the app has). This
-- refuses text with slurs or explicit sexual terms in posts, comments,
-- messages, reviews, roles, events, projects, profiles and house pages,
-- for every app version (it runs in the database). Whole words only, so
-- ordinary words that contain one aren't caught. Moderators can add terms:
--   insert into private.blocked_terms (term) values ('…');

create table if not exists private.blocked_terms (
  term text primary key check (term = lower(trim(term)) and term <> '')
);
revoke all on private.blocked_terms from public, anon, authenticated;

-- Slurs and explicit sexual terms (English, and Hindi and Telugu as people
-- type them in Latin letters). Kept to words with no innocent use in a film
-- crew network; film words like "nude", "kiss" or "violence" are allowed.
insert into private.blocked_terms (term) values
  ('nigger'), ('niggers'), ('nigga'), ('niggas'), ('faggot'), ('faggots'), ('fag'), ('fags'),
  ('retard'), ('retards'), ('kike'), ('kikes'), ('chink'), ('chinks'), ('spic'), ('spics'),
  ('tranny'), ('trannies'), ('cunt'), ('cunts'), ('whore'), ('whores'), ('slut'), ('sluts'),
  ('motherfucker'), ('motherfuckers'), ('blowjob'), ('handjob'), ('cumshot'), ('pussy'),
  ('dickpic'), ('dick pic'), ('send nudes'),
  ('madarchod'), ('maderchod'), ('behenchod'), ('bhenchod'), ('benchod'), ('chutiya'), ('chutiye'),
  ('bhosdike'), ('bhosdiwale'), ('bhosda'), ('randi'), ('randwa'), ('gandu'), ('lauda'), ('lavda'),
  ('lund'), ('chodu'),
  ('lanja'), ('lanjakoduku'), ('lanja koduku'), ('dengey'), ('dengu'), ('modda'), ('puku'),
  ('nee amma'), ('nee yamma')
on conflict do nothing;

-- Whether a text contains a blocked term (as a whole word or phrase).
create or replace function private.has_blocked_term(t text)
returns boolean
language sql
stable
security definer
set search_path = public, private
as $$
  select coalesce(t, '') <> '' and exists (
    select 1 from private.blocked_terms b
    where lower(t) ~ ('(^|[^a-z0-9])' || regexp_replace(b.term, '([.^$*+?()\[\]{}|\\])', '\\\1', 'g') || '($|[^a-z0-9])')
  )
$$;
revoke execute on function private.has_blocked_term(text) from public, anon, authenticated;

-- Before saving: refuses the row if any of the named columns has a blocked
-- term. Named "aa_…" so it runs before the other before-triggers (they run
-- in name order), so messages are checked before they're encrypted.
create or replace function private.filter_text()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  row jsonb := to_jsonb(new);
  col text;
begin
  if current_setting('role', true) = 'service_role' then
    return new;
  end if;
  foreach col in array tg_argv loop
    if private.has_blocked_term(row ->> col) then
      raise exception 'not_allowed: language that isn''t allowed on Art and Artist'
        using errcode = 'P0001';
    end if;
  end loop;
  return new;
end;
$$;
revoke execute on function private.filter_text() from public, anon, authenticated;

drop trigger if exists aa_content_filter on public.posts;
create trigger aa_content_filter before insert or update on public.posts
  for each row execute function private.filter_text('body');
drop trigger if exists aa_content_filter on public.post_comments;
create trigger aa_content_filter before insert or update on public.post_comments
  for each row execute function private.filter_text('body');
drop trigger if exists aa_content_filter on public.messages;
create trigger aa_content_filter before insert on public.messages
  for each row execute function private.filter_text('body');
drop trigger if exists aa_content_filter on public.reviews;
create trigger aa_content_filter before insert or update on public.reviews
  for each row execute function private.filter_text('body');
drop trigger if exists aa_content_filter on public.roles;
create trigger aa_content_filter before insert or update on public.roles
  for each row execute function private.filter_text('title', 'about', 'project_label');
drop trigger if exists aa_content_filter on public.events;
create trigger aa_content_filter before insert or update on public.events
  for each row execute function private.filter_text('title', 'summary');
drop trigger if exists aa_content_filter on public.projects;
create trigger aa_content_filter before insert or update on public.projects
  for each row execute function private.filter_text('title', 'public_title', 'logline');
drop trigger if exists aa_content_filter on public.people;
create trigger aa_content_filter before insert or update on public.people
  for each row execute function private.filter_text('name', 'headline', 'bio');
drop trigger if exists aa_content_filter on public.houses;
create trigger aa_content_filter before insert or update on public.houses
  for each row execute function private.filter_text('name', 'about');
