-- Local development seed data (applied by `supabase db reset`).
insert into public.profiles (id, email, full_name, role) values
  ('user_seed_meera', 'meera@example.com', 'Meera Iyer', 'artist'),
  ('user_seed_kabir', 'kabir@example.com', 'Kabir Shah', 'artist'),
  ('user_seed_patron', 'patron@example.com', 'Asha Rao', 'patron');

insert into public.artists (profile_id, display_name, bio, city, disciplines, hourly_rate_inr) values
  ('user_seed_meera', 'Meera Iyer', 'Tanjore and Mysore style paintings with gold leaf.', 'Chennai', '{painting,traditional}', 1500),
  ('user_seed_kabir', 'Kabir Shah', 'Street photographer and muralist documenting Mumbai.', 'Mumbai', '{photography,murals}', 2500);
