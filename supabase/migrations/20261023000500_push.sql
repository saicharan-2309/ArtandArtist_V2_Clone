-- Phone notifications. When a message or a notification arrives for
-- someone, the database asks the `push` function to send it to their
-- phones, through pg_net so the insert never waits on it. People's
-- settings decide what they get: messages, credits and interest can each
-- be turned off, muted chats stay quiet, and the gentler "from your
-- network" notices aren't pushed.
--
-- The function's address and the secret it checks live in Vault as
-- `push_url` and `push_secret`; they're set outside migrations.

create extension if not exists pg_net with schema extensions;

-- Sends [title] and [body] to every phone of [people].
create or replace function private.push(people text[], title text, body text, data jsonb)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  pushes jsonb;
  url text := (select decrypted_secret from vault.decrypted_secrets where name = 'push_url');
  secret text := (select decrypted_secret from vault.decrypted_secrets where name = 'push_secret');
begin
  if url is null or secret is null then
    return;
  end if;
  select jsonb_agg(jsonb_build_object(
           'token', t.token,
           'title', title,
           'body', left(body, 180),
           'data', data))
  into pushes
  from public.people p
  join public.push_tokens t on t.profile_id = p.account_id
  where p.id = any(people)
    and p.deactivated_at is null;
  if pushes is null then
    return;
  end if;
  perform net.http_post(
    url := url,
    body := jsonb_build_object('pushes', pushes),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    timeout_milliseconds := 10000
  );
end;
$$;

-- A message: everyone on the other side who wants messages and hasn't
-- muted the chat.
create or replace function private.push_message()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
declare
  sender text := coalesce(
    (select name from public.houses where id = new.as_house_id),
    (select name from public.people where id = new.sender_id),
    'Art and Artist');
begin
  perform private.push(
    array(
      select pp
      from public.conversation_parties cp,
           lateral private.party_people(cp.person_id, cp.house_id) pp
      where cp.conversation_id = new.conversation_id
        and not cp.muted
        -- Not the side that sent it.
        and not (new.as_house_id is null and cp.person_id = new.sender_id)
        and not (new.as_house_id is not null and cp.house_id = new.as_house_id)
        and pp <> new.sender_id
        and coalesce((select s.notify_messages from public.person_settings s where s.person_id = pp), true)
    ),
    sender,
    new.body,
    jsonb_build_object('type', 'conversation', 'id', new.conversation_id)
  );
  return null;
end;
$$;

-- A notification: "Konark Pictures issued you a credit on Neela Akasham."
create or replace function private.push_notification()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.network then
    return null;
  end if;
  perform private.push(
    array(
      select pp
      from private.party_people(new.person_id, new.house_id) pp
      left join public.person_settings s on s.person_id = pp
      where case
        when new.target_type = 'interest' then coalesce(s.notify_interest, true)
        when new.to_review or new.body ilike '%credit%' then coalesce(s.notify_credits, true)
        when new.target_type = 'conversation' then coalesce(s.notify_messages, true)
        else true
      end
    ),
    'Art and Artist',
    trim(new.actor_label || new.body),
    jsonb_build_object('type', new.target_type, 'id', coalesce(new.target_id, ''))
  );
  return null;
end;
$$;

create trigger push_message after insert on public.messages
  for each row execute function private.push_message();
create trigger push_notification after insert on public.notifications
  for each row execute function private.push_notification();

revoke execute on function private.push(text[], text, text, jsonb) from public, anon, authenticated;
revoke execute on function private.push_message() from public, anon, authenticated;
revoke execute on function private.push_notification() from public, anon, authenticated;
