-- private.hit's `kind` argument clashed with the rate_counts column of
-- the same name, so every limited insert failed. Same function, with the
-- clash resolved in favour of the column.

create or replace function private.hit(kind text, per_minute int, per_day int)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
#variable_conflict use_column
declare
  me text := private.current_person_id();
  action text := kind;
  minute_n int;
  day_n int;
begin
  if me is null then
    return;
  end if;
  insert into private.rate_counts as r (person_id, kind, window_start, n)
  values (me, action, date_trunc('minute', now()), 1)
  on conflict (person_id, kind, window_start) do update set n = r.n + 1
  returning r.n into minute_n;
  insert into private.rate_counts as r (person_id, kind, window_start, n)
  values (me, action || ':day', date_trunc('day', now()), 1)
  on conflict (person_id, kind, window_start) do update set n = r.n + 1
  returning r.n into day_n;
  if minute_n > per_minute or day_n > per_day then
    raise exception 'rate_limited: too many %', action using errcode = 'P0429';
  end if;
end;
$$;

revoke execute on function private.hit(text, int, int) from public, anon, authenticated;
