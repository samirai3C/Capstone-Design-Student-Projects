-- ============================================================
-- BorrowSafe bootstrap data (safe for every environment).
-- Loaded automatically by `supabase db reset`.
--
-- Contains ONLY reference data: the supported university and the
-- item categories. No user accounts, listings or other demo data.
-- Optional presentation data lives in supabase/demo/demo_data.sql and
-- is loaded only by tool/reset_demo.sh.
-- ============================================================

-- ---------- University & categories ----------
insert into public.universities (id, name, email_domain) values
  ('00000000-0000-4000-a000-000000000001', 'Kyungsung University', null);

insert into public.item_categories (slug, name, icon, sort_order) values
  ('electronics', 'Electronics', 'devices', 1),
  ('study_equipment', 'Study Equipment', 'calculate', 2),
  ('books', 'Books', 'menu_book', 3),
  ('photography', 'Photography', 'photo_camera', 4),
  ('clothes_fashion', 'Clothes & Fashion', 'checkroom', 5),
  ('sports', 'Sports', 'sports_tennis', 6),
  ('tools', 'Tools', 'handyman', 7),
  ('gaming', 'Gaming', 'sports_esports', 8),
  ('musical_instruments', 'Musical Instruments', 'music_note', 9),
  ('kitchen', 'Kitchen', 'kitchen', 10),
  ('outdoor_camping', 'Outdoor & Camping', 'forest', 11),
  ('travel', 'Travel', 'luggage', 12),
  ('home_living', 'Home & Living', 'chair', 13),
  ('other', 'Other', 'category', 14);
