-- Second lock on the four tables in the private schema.
--
-- Their grants to anon and authenticated are already revoked (lockdown,
-- moderation, content filter and emails migrations), and the schema is not
-- served by the API. Row level security with no policy makes them closed
-- even if a grant is added again by mistake. The service role and the
-- functions that own these tables (security definer) are not affected.
--
-- Test on a branch or a copy of the database first, never on production.

alter table private.blocked_terms enable row level security;
alter table private.email_outbox enable row level security;
alter table private.moderators enable row level security;
alter table private.rate_counts enable row level security;
