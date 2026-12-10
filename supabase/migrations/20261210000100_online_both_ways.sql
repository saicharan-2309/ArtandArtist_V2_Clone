-- "Show when I'm online" works both ways: with it off, a person isn't seen
-- online and can't see whether others are (their own channel aside).
drop policy if exists "live: watch online" on realtime.messages;
create policy "live: watch online" on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension = 'presence'
    and (
      (select private.topic_online_id()) = (select private.current_person_id())
      or (
        (select private.shares_chat_with(private.topic_online_id()))
        and (select private.shows_online(private.topic_online_id()))
        and (select private.shows_online(private.current_person_id()))
      )
    )
  );
