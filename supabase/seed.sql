-- ============================================================
-- BorrowSafe demo data. Run once AFTER the migrations.
-- All demo accounts use the password:  BorrowSafe123!
--
--   Student A  minjun@borrowsafe.demo   verified
--   Student B  seoyeon@borrowsafe.demo  verified
--   Student C  jihoon@borrowsafe.demo   verification pending
--   Admin      admin@borrowsafe.demo    admin
--
-- Dates are relative to "today" so the demo never goes stale.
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
  price_per_day, deposit_amount, payment_method, message, status, approved_at)
values ('00000000-0000-4000-d000-000000000001', '00000000-0000-4000-c000-000000000002',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a',
  public.kst_today() + 3, public.kst_today() + 6, 5000, 20000, 'pay_at_handover',
  'Hi! I need the camera for our club photo event.', 'approved', now() - interval '1 day');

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
  lender_handover_at, borrower_handover_at, borrower_paid_at, lender_payment_received_at)
values ('00000000-0000-4000-d000-000000000003', '00000000-0000-4000-c000-000000000008',
  '00000000-0000-4000-b000-00000000000a', '00000000-0000-4000-b000-00000000000b',
  public.kst_today() - 1, public.kst_today() + 1, 3000, 0, 'cash', 'borrowed',
  now() - interval '3 days', now() - interval '1 day', now() - interval '1 day',
  now() - interval '1 day', now() - interval '1 day');

-- 4) A completed free borrowing of the calculator, with reviews.
insert into public.borrowings (id, item_id, borrower_id, lender_id, start_date, end_date,
  price_per_day, deposit_amount, payment_method, status, approved_at,
  lender_handover_at, borrower_handover_at, borrower_return_at, lender_return_at, completed_at)
values ('00000000-0000-4000-d000-000000000004', '00000000-0000-4000-c000-000000000001',
  '00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-b000-00000000000a',
  public.kst_today() - 14, public.kst_today() - 12, 0, 0, 'free', 'completed',
  now() - interval '15 days', now() - interval '14 days', now() - interval '14 days',
  now() - interval '12 days', now() - interval '12 days', now() - interval '12 days');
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
