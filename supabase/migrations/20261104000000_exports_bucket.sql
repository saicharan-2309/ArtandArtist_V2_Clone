-- "Download your data" saves the file here (the account function), reached
-- only through a signed link that lasts an hour. Private: no policies, so
-- only the service role reads or writes it. Deleting an account empties
-- its folder (purge-accounts).

insert into storage.buckets (id, name, public)
values ('exports', 'exports', false)
on conflict (id) do nothing;
