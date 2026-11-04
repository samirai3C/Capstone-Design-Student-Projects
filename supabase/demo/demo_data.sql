-- ============================================================
-- BorrowSafe OPTIONAL DEMO DATA – local presentations and automated
-- end-to-end tests ONLY. Never load into staging or production.
--
-- Load it with:   tool/reset_demo.sh
-- (resets the LOCAL database, then runs this file with the
--  borrowsafe.allow_demo flag that the guard below requires).
--
-- Requires the bootstrap data from supabase/seed.sql (university and
-- categories), which `supabase db reset` loads first.
--
-- All demo accounts use the password:  BorrowSafe123!
--   Student A  minjun@borrowsafe.demo   verified
--   Student B  seoyeon@borrowsafe.demo  verified
--   Student C  jihoon@borrowsafe.demo   verification pending
--   Admin      admin@borrowsafe.demo    admin
-- Dates are relative to "today" so the demo never goes stale.
-- ============================================================

-- ---------- Safety guard: refuse to run anywhere unexpected ----------
do $$
begin
  if coalesce(current_setting('borrowsafe.allow_demo', true), '') <> 'on' then
    raise exception 'Refusing to load BorrowSafe demo data. Use tool/reset_demo.sh on the LOCAL database only.';
  end if;
  if exists (select 1 from auth.users where email not like '%@borrowsafe.demo') then
    raise exception 'Refusing to load demo data: this database contains real user accounts.';
  end if;
  if exists (select 1 from auth.users where email like '%@borrowsafe.demo') then
    raise exception 'Demo data is already loaded. Run tool/reset_demo.sh to start fresh.';
  end if;
  if not exists (select 1 from public.universities where id = '00000000-0000-4000-a000-000000000001') then
    raise exception 'Bootstrap data missing: run supabase db reset first.';
  end if;
end $$;

-- ---------- Demo accounts (auth.users + identities) ----------
-- The on_auth_user_created trigger creates each profile automatically.
do $$
declare
  u record;
begin
  for u in
    select * from (values
      ('00000000-0000-4000-b000-00000000000a'::uuid, 'minjun@borrowsafe.demo', 'Minjun Kim'),
      ('00000000-0000-4000-b000-00000000000b'::uuid, 'seoyeon@borrowsafe.demo', 'Seoyeon Park'),
      ('00000000-0000-4000-b000-00000000000c'::uuid, 'jihoon@borrowsafe.demo', 'Jihoon Lee'),
      ('00000000-0000-4000-b000-0000000000ad'::uuid, 'admin@borrowsafe.demo', 'BorrowSafe Admin')
    ) as t(id, email, full_name)
  loop
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new
    ) values (
      '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
      extensions.crypt('BorrowSafe123!', extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}',
      jsonb_build_object('full_name', u.full_name, 'university_id', '00000000-0000-4000-a000-000000000001'),
      now(), now(), '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (
      gen_random_uuid(), u.id, u.id::text,
      jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
      'email', now(), now(), now()
    );
  end loop;
end $$;

update public.profiles set verification_status = 'verified'
 where id in ('00000000-0000-4000-b000-00000000000a', '00000000-0000-4000-b000-00000000000b');
update public.profiles set verification_status = 'verified', role = 'admin'
 where id = '00000000-0000-4000-b000-0000000000ad';

-- Student C has submitted a verification that waits for the admin.
insert into public.student_verifications (user_id, university_id, student_number, document_path)
values ('00000000-0000-4000-b000-00000000000c', '00000000-0000-4000-a000-000000000001',
        '20231234', '00000000-0000-4000-b000-00000000000c/demo-student-card.jpg');

-- ---------- Items ----------
-- Owner A = Minjun, owner B = Seoyeon.
insert into public.items (
  id, owner_id, university_id, category_id, title, description, condition,
  price_per_day, deposit_amount, pickup_area, available_from, available_until, max_days,
  clothing_size, clothing_brand, clothing_material, clothing_fit, clothing_cleaning_status, created_at
)
select v.id::uuid, v.owner::uuid, '00000000-0000-4000-a000-000000000001',
       (select id from public.item_categories where slug = v.cat),
       v.title, v.descr, v.cond::public.item_condition, v.price, v.deposit, v.area,
       public.kst_today() - 30, public.kst_today() + 120, v.max_days,
       v.size, v.brand, v.material, v.fit, v.cleaning,
       now() - (v.age_hours || ' hours')::interval
from (values
  ('00000000-0000-4000-c000-000000000001', '00000000-0000-4000-b000-00000000000a', 'study_equipment',
   'Casio fx-991EX Scientific Calculator',
   'Works perfectly, allowed in most engineering exams. Fresh battery. Please return without stickers.',
   'good', 0, 0, 'Engineering Building', 7, null, null, null, null, null, 2),
  ('00000000-0000-4000-c000-000000000002', '00000000-0000-4000-b000-00000000000a', 'photography',
   'Canon EOS 200D Camera',
   'Camera in good condition. Includes 18-55mm lens, battery, charger and carrying case. Great for club events and assignments.',
   'good', 5000, 20000, 'Central Library', 7, null, null, null, null, null, 5),
  ('00000000-0000-4000-c000-000000000003', '00000000-0000-4000-b000-00000000000b', 'clothes_fashion',
   'Black Padded Winter Jacket',
   'Warm long padding, perfect for winter field trips. Dry-cleaned after every borrow.',
   'like_new', 3000, 10000, 'Student Center', 14, 'M (95)', 'The North Face', 'Nylon / duck down', 'Regular', 'Dry-cleaned', 8),
  ('00000000-0000-4000-c000-000000000004', '00000000-0000-4000-b000-00000000000a', 'study_equipment',
   'Mini Portable Projector',
   'HDMI + USB-C, 1080p input. Good for team presentation practice and movie nights. Comes with a small tripod.',
   'like_new', 7000, 30000, 'Engineering Building', 5, null, null, null, null, null, 20),
  ('00000000-0000-4000-c000-000000000005', '00000000-0000-4000-b000-00000000000b', 'outdoor_camping',
   '3-Person Camping Tent',
   'Easy pop-up tent, used twice. Includes pegs and rain cover. Please dry it before returning.',
   'good', 6000, 20000, 'Main Gate', 5, null, null, null, null, null, 30),
  ('00000000-0000-4000-c000-000000000006', '00000000-0000-4000-b000-00000000000b', 'gaming',
   'PS5 DualSense Controller',
   'White controller with USB-C cable. No stick drift.',
   'good', 2000, 10000, 'Dormitory Lobby', 7, null, null, null, null, null, 44),
  ('00000000-0000-4000-c000-000000000007', '00000000-0000-4000-b000-00000000000a', 'books',
   'Introduction to Algorithms (CLRS, 4th ed.)',
   'Some highlighting in chapters 1–10. Useful for the Algorithms course. Free to borrow for the semester.',
   'fair', 0, 0, 'Central Library', 30, null, null, null, null, null, 60),
  ('00000000-0000-4000-c000-000000000008', '00000000-0000-4000-b000-00000000000b', 'electronics',
   'JBL Flip 6 Bluetooth Speaker',
   'Loud and waterproof, battery lasts about 10 hours. Charging cable included.',
   'like_new', 3000, 0, 'Student Center', 3, null, null, null, null, null, 72),
  ('00000000-0000-4000-c000-000000000009', '00000000-0000-4000-b000-00000000000a', 'sports',
   'Yonex Badminton Racket (2 rackets)',
   'Two rackets plus 3 shuttlecocks. Free for anyone who wants to play at the gym.',
   'used', 0, 0, 'Gymnasium', 3, null, null, null, null, null, 96)
) as v(id, owner, cat, title, descr, cond, price, deposit, area, max_days, size, brand, material, fit, cleaning, age_hours);

-- ---------- Borrowings in different stages ----------
-- 1) Camera reserved by Seoyeon (approved) – shows blocked dates in the calendar.
insert into public.borrowings (id, item_id, borrower_id, lender_id, start_date, end_date,
  price_per_day, deposit_amount, payment_method, message, status, approved_at, created_at)
values ('00000000-0000-4000-d000-000000000001', '00000000-0000-4000-c000-000000000002',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a',
  public.kst_today() + 3, public.kst_today() + 6, 5000, 20000, 'pay_at_handover',
  'Hi! I need the camera for our club photo event.', 'approved', now() - interval '1 day',
  now() - interval '2 days');

-- 2) Pending request for the projector – Minjun can accept/decline it.
insert into public.borrowings (id, item_id, borrower_id, lender_id, start_date, end_date,
  price_per_day, deposit_amount, payment_method, message, status)
values ('00000000-0000-4000-d000-000000000002', '00000000-0000-4000-c000-000000000004',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a',
  public.kst_today() + 1, public.kst_today() + 2, 7000, 30000, 'bank_transfer',
  'Could I borrow it for our team presentation rehearsal?', 'pending');

-- 3) Minjun is currently borrowing Seoyeon's speaker, due tomorrow.
insert into public.borrowings (id, item_id, borrower_id, lender_id, start_date, end_date,
  price_per_day, deposit_amount, payment_method, status, approved_at,
  lender_handover_at, borrower_handover_at, borrower_paid_at, lender_payment_received_at,
  created_at)
values ('00000000-0000-4000-d000-000000000003', '00000000-0000-4000-c000-000000000008',
  '00000000-0000-4000-b000-00000000000a', '00000000-0000-4000-b000-00000000000b',
  public.kst_today() - 1, public.kst_today() + 1, 3000, 0, 'cash', 'borrowed',
  now() - interval '3 days', now() - interval '1 day', now() - interval '1 day',
  now() - interval '1 day', now() - interval '1 day', now() - interval '4 days');

-- 4) A completed free borrowing of the calculator, with reviews.
insert into public.borrowings (id, item_id, borrower_id, lender_id, start_date, end_date,
  price_per_day, deposit_amount, payment_method, status, approved_at,
  lender_handover_at, borrower_handover_at, borrower_return_at, lender_return_at, completed_at,
  created_at)
values ('00000000-0000-4000-d000-000000000004', '00000000-0000-4000-c000-000000000001',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a',
  public.kst_today() - 14, public.kst_today() - 12, 0, 0, 'free', 'completed',
  now() - interval '15 days', now() - interval '14 days', now() - interval '14 days',
  now() - interval '12 days', now() - interval '12 days', now() - interval '12 days',
  now() - interval '16 days');
update public.profiles set completed_count = 1
 where id in ('00000000-0000-4000-b000-00000000000a', '00000000-0000-4000-b000-00000000000b');

insert into public.reviews (borrowing_id, reviewer_id, reviewee_id, rating, comment) values
  ('00000000-0000-4000-d000-000000000004', '00000000-0000-4000-b000-00000000000b',
   '00000000-0000-4000-b000-00000000000a', 5, 'Very friendly and the calculator worked perfectly.'),
  ('00000000-0000-4000-d000-000000000004', '00000000-0000-4000-b000-00000000000a',
   '00000000-0000-4000-b000-00000000000b', 5, 'Returned it on time. Thank you!');

-- ---------- A chat about the camera ----------
insert into public.conversations (id, item_id, borrower_id, lender_id)
values ('00000000-0000-4000-e000-000000000001', '00000000-0000-4000-c000-000000000002',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a');

insert into public.messages (conversation_id, sender_id, body, created_at, read_at) values
  ('00000000-0000-4000-e000-000000000001', '00000000-0000-4000-b000-00000000000b',
   'Hi, is the camera available this weekend?', now() - interval '26 hours', now()),
  ('00000000-0000-4000-e000-000000000001', '00000000-0000-4000-b000-00000000000a',
   'Yes, it is available. I accepted your request!', now() - interval '25 hours', now()),
  ('00000000-0000-4000-e000-000000000001', '00000000-0000-4000-b000-00000000000b',
   'Great! Can we meet near the library?', now() - interval '2 hours', null);

-- ---------- Lost & Found (migration 011) ----------
insert into public.lost_found_posts
  (id, author_id, university_id, kind, category, title, description, location, happened_on, status, closed_at, created_at)
values
  ('00000000-0000-4000-f000-000000000001', '00000000-0000-4000-b000-00000000000b',
   '00000000-0000-4000-a000-000000000001', 'found', 'electronics', 'Black AirPods Pro case',
   'Found on a desk on the 3rd floor. I still have it, message me.',
   'Central Library, 3rd floor', kst_today() - 1, 'open', null, now() - interval '20 hours'),
  ('00000000-0000-4000-f000-000000000002', '00000000-0000-4000-b000-00000000000a',
   '00000000-0000-4000-a000-000000000001', 'lost', 'id_card', 'Student ID card (Minjun Kim)',
   'Blue lanyard attached. Probably dropped it after basketball.',
   'Gymnasium', kst_today(), 'open', null, now() - interval '3 hours'),
  ('00000000-0000-4000-f000-000000000003', '00000000-0000-4000-b000-00000000000b',
   '00000000-0000-4000-a000-000000000001', 'lost', 'clothing', 'Grey Nike hoodie',
   'Size M, small paint stain on the left sleeve.',
   'Student Center', kst_today() - 2, 'open', null, now() - interval '2 days'),
  ('00000000-0000-4000-f000-000000000004', '00000000-0000-4000-b000-00000000000a',
   '00000000-0000-4000-a000-000000000001', 'found', 'keys', 'Keys with a cartoon keyring',
   'Two keys on a ring, found on the bench by the bus stop.',
   'Main Gate', kst_today() - 3, 'open', null, now() - interval '3 days'),
  ('00000000-0000-4000-f000-000000000005', '00000000-0000-4000-b000-00000000000b',
   '00000000-0000-4000-a000-000000000001', 'found', 'books', 'Calculus notebook',
   'Green spiral notebook.', 'Engineering Building', kst_today() - 9, 'resolved',
   now() - interval '7 days', now() - interval '9 days');

insert into public.lost_found_secrets (post_id, detail) values
  ('00000000-0000-4000-f000-000000000001', 'Small X-shaped scratch on the lid'),
  ('00000000-0000-4000-f000-000000000004', 'The keyring has a little bell');

-- Minjun claims the AirPods; Seoyeon (the finder) can accept or reject.
insert into public.lost_found_claims (post_id, claimant_id, message, created_at) values
  ('00000000-0000-4000-f000-000000000001', '00000000-0000-4000-b000-00000000000a',
   'I think these are mine! There is a small X-shaped scratch on the lid.', now() - interval '1 hour');

-- Start everyone with a clean notification list except a few useful ones.
delete from public.notifications;
insert into public.notifications (user_id, type, title, body, borrowing_id, item_id) values
  ('00000000-0000-4000-b000-00000000000a', 'borrow_request', 'New borrow request',
   'Seoyeon Park wants to borrow Mini Portable Projector.',
   '00000000-0000-4000-d000-000000000002', '00000000-0000-4000-c000-000000000004'),
  ('00000000-0000-4000-b000-00000000000a', 'return_due_tomorrow', 'Return reminder',
   'Your JBL Flip 6 Bluetooth Speaker is due tomorrow.',
   '00000000-0000-4000-d000-000000000003', '00000000-0000-4000-c000-000000000008'),
  ('00000000-0000-4000-b000-00000000000b', 'request_accepted', 'Request accepted!',
   'Your request for Canon EOS 200D Camera was accepted. Arrange pickup in chat.',
   '00000000-0000-4000-d000-000000000001', '00000000-0000-4000-c000-000000000002');

insert into public.notifications (user_id, type, title, body, lost_found_post_id) values
  ('00000000-0000-4000-b000-00000000000b', 'lost_found_claim', 'New claim',
   'Minjun Kim says "Black AirPods Pro case" is theirs. Check their description.',
   '00000000-0000-4000-f000-000000000001');
