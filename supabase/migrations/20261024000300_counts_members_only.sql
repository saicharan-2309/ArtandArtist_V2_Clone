-- The two public counters ("12 people at this house", "8 interested")
-- were still callable by anyone through the PUBLIC grant. Members only.

revoke execute on function public.house_team_size(text) from public, anon;
revoke execute on function public.role_interest_count(text) from public, anon;
grant execute on function public.house_team_size(text) to authenticated;
grant execute on function public.role_interest_count(text) to authenticated;
