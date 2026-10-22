-- Supabase's `rls_auto_enable` (it turns on row-level security for new
-- tables) runs as an event trigger; nobody needs to call it over the API.
do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end;
$$;
