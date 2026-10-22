-- People search: only close spellings count as near-matches ("Kiran Redy"
-- finds Kiran Reddy; it no longer pulls in every Kiran and every Reddy).
-- Loading pg_trgm first makes its setting known to this session.
select extensions.similarity('a', 'a');
alter function public.search_people(text, integer, integer)
  set pg_trgm.similarity_threshold = 0.5;
