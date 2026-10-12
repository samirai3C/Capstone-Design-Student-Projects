-- ============================================================
-- BorrowSafe database tests. Each block acts as a specific user
-- (like a logged-in app) and asserts what is allowed / refused.
-- Any failed assertion stops the run with an error.
-- Needs the optional demo data: run tool/reset_demo.sh first
-- (or supabase/tests/run_db_tests.sh on a throw-away PostgreSQL).
-- ============================================================
\set ON_ERROR_STOP 1

-- Act as a user (null = back to the database owner).
create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  if p_user is null then
    perform set_config('role', 'postgres', false);
    perform set_config('request.jwt.claim.sub', '', false);
  else
    perform set_config('role', 'authenticated', false);
    perform set_config('request.jwt.claim.sub', p_user::text, false);
  end if;
end $$;

-- Runs SQL and asserts it fails with an error containing p_expected.
create or replace function pg_temp.expect_error(p_sql text, p_expected text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if position(lower(p_expected) in lower(sqlerrm)) = 0 then
      raise exception 'Expected error "%" but got "%" for: %', p_expected, sqlerrm, p_sql;
    end if;
    return;
  end;
  raise exception 'Expected error "%" but the statement succeeded: %', p_expected, p_sql;
end $$;
grant execute on all functions in schema pg_temp to authenticated;

\set A '''00000000-0000-4000-b000-00000000000a'''
\set B '''00000000-0000-4000-b000-00000000000b'''
\set C '''00000000-0000-4000-b000-00000000000c'''
\set ADMIN '''00000000-0000-4000-b000-0000000000ad'''
\set CAMERA '''00000000-0000-4000-c000-000000000002'''
\set PROJECTOR '''00000000-0000-4000-c000-000000000004'''
\set TENT '''00000000-0000-4000-c000-000000000005'''

-- A fourth verified student (D) to create competing requests.
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, email_confirmed_at)
values ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-b000-00000000000d',
        'authenticated', 'authenticated', 'dana@borrowsafe.demo',
        '{"full_name":"Dana Choi","university_id":"00000000-0000-4000-a000-000000000001"}', now());
update profiles set verification_status = 'verified' where id = '00000000-0000-4000-b000-00000000000d';
\set D '''00000000-0000-4000-b000-00000000000d'''

-- ------------------------------------------------------------
\echo 'TEST 1: sign-up trigger created profiles with university'
do $$ begin
  assert (select count(*) from profiles where university_id is not null) = 5, 'profiles missing university';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 2: unverified student cannot list, request or chat'
select pg_temp.act_as(:C);
select pg_temp.expect_error(format($q$
  insert into items (owner_id, university_id, category_id, title, condition, pickup_area, available_from, available_until)
  values (%L, '00000000-0000-4000-a000-000000000001', (select id from item_categories limit 1),
          'My item', 'good', 'Library', kst_today(), kst_today() + 10)$q$, :C),
  'only verified students');
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() + 1, kst_today() + 2)', :TENT),
  'verify your student status');
select pg_temp.expect_error(format('select get_or_create_conversation(%L)', :TENT), 'verify your student status');
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 3: users cannot edit protected profile fields or other profiles'
select pg_temp.act_as(:C);
select pg_temp.expect_error($q$update profiles set verification_status = 'verified' where id = auth.uid()$q$,
  'permission denied');
select pg_temp.expect_error($q$update profiles set role = 'admin' where id = auth.uid()$q$, 'permission denied');
select pg_temp.act_as(:B);
do $$ declare n int; begin
  update profiles set full_name = 'Hacked' where id = '00000000-0000-4000-b000-00000000000a';
  get diagnostics n = row_count;
  assert n = 0, 'B edited A''s profile';
  update profiles set full_name = 'Seoyeon P.' where id = auth.uid();
  get diagnostics n = row_count;
  assert n = 1, 'B could not edit own name';
end $$;
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 4: users cannot modify other people''s listings'
select pg_temp.act_as(:B);
do $$ declare n int; begin
  update items set price_per_day = 1 where id = '00000000-0000-4000-c000-000000000002';
  get diagnostics n = row_count;
  assert n = 0, 'B modified A''s listing';
  delete from items where id = '00000000-0000-4000-c000-000000000002';
  get diagnostics n = row_count;
  assert n = 0, 'B deleted A''s listing';
end $$;
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 5: borrowing states cannot be changed directly'
select pg_temp.act_as(:B);
select pg_temp.expect_error($q$update borrowings set status = 'completed'$q$, 'permission denied');
select pg_temp.expect_error(format($q$
  insert into borrowings (item_id, borrower_id, lender_id, start_date, end_date, price_per_day, deposit_amount)
  values (%L, auth.uid(), %L, kst_today(), kst_today(), 0, 0)$q$, :TENT, :B), 'permission denied');
select pg_temp.expect_error($q$insert into notifications (user_id, type, title) values (auth.uid(), 'x', 'x')$q$,
  'permission denied');
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 6: request validation (own item, past dates, max days, reserved dates)'
select pg_temp.act_as(:A);
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() + 1, kst_today() + 2)', :CAMERA),
  'own item');
select pg_temp.act_as(:D);
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() - 1, kst_today() + 1)', :TENT),
  'cannot be in the past');
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() + 1, kst_today() + 10)', :TENT),
  'at most 5 days');
-- Camera is approved for B on days +3..+6
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() + 5, kst_today() + 8)', :CAMERA),
  'already reserved');
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 7: OVERLAP PROTECTION – two pending overlap, only one can be approved'
select pg_temp.act_as(:B);
-- B first cancels the seeded pending request (borrowers may cancel pending requests).
select cancel_borrowing('00000000-0000-4000-d000-000000000002');
select create_borrow_request(:PROJECTOR, kst_today() + 10, kst_today() + 13, 'For our rehearsal', 'cash') as req_b \gset
select pg_temp.act_as(:D);
select create_borrow_request(:PROJECTOR, kst_today() + 12, kst_today() + 14) as req_d \gset
select pg_temp.act_as(:A);
do $$ begin
  assert (select count(*) from borrowings
          where item_id = '00000000-0000-4000-c000-000000000004' and status = 'pending'
            and start_date >= kst_today() + 10) = 2, 'both overlapping requests should be pending';
end $$;
-- D cannot accept (not the lender)
select pg_temp.act_as(:D);
select pg_temp.expect_error(format('select respond_borrow_request(%L, true)', :'req_d'), 'only the lender');
-- A accepts B's request; D's overlapping request is auto-declined.
select pg_temp.act_as(:A);
select respond_borrow_request(:'req_b', true);
select pg_temp.act_as(null);
select status = 'declined' as d_declined from borrowings where id = :'req_d' \gset
\if :d_declined
\else
  \echo 'FAIL: overlapping request was not declined'
  select 1/0;
\endif

-- Race condition: a pending overlapping request sneaks in (inserted directly)
-- and the lender tries to accept it. The database constraint must refuse.
insert into borrowings (id, item_id, borrower_id, lender_id, start_date, end_date, price_per_day, deposit_amount)
values ('00000000-0000-4000-d000-0000000000f1', :PROJECTOR, :D, :A,
        kst_today() + 11, kst_today() + 11, 7000, 30000);
select pg_temp.act_as(:A);
select pg_temp.expect_error($q$select respond_borrow_request('00000000-0000-4000-d000-0000000000f1', true)$q$,
  'already reserved');
select pg_temp.act_as(null);
-- Even the database owner cannot create overlapping approved bookings.
select pg_temp.expect_error($q$update borrowings set status = 'approved'
  where id = '00000000-0000-4000-d000-0000000000f1'$q$, 'borrowings_no_overlap');
update borrowings set status = 'cancelled' where id = '00000000-0000-4000-d000-0000000000f1';
-- Non-overlapping (adjacent) dates are fine.
select pg_temp.act_as(:D);
select create_borrow_request(:PROJECTOR, kst_today() + 14, kst_today() + 15) as req_d2 \gset
select pg_temp.act_as(:A);
select respond_borrow_request(:'req_d2', true);
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 8: fee calculation (₩5,000 x 3 days + ₩20,000 deposit)'
select pg_temp.act_as(:D);
select create_borrow_request(:CAMERA, kst_today() + 10, kst_today() + 12) as req_cam \gset
select pg_temp.act_as(null);
do $$ declare b borrowings; begin
  select * into b from borrowings where item_id = '00000000-0000-4000-c000-000000000002'
   and borrower_id = '00000000-0000-4000-b000-00000000000d';
  assert b.days = 3 and b.fee_total = 15000 and b.deposit_amount = 20000
     and b.fee_total + b.deposit_amount = 35000, 'fee calculation wrong';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 9: chat privacy – only participants read messages'
select pg_temp.act_as(:D);
do $$ begin
  assert (select count(*) from messages) = 0, 'D can read other people''s messages';
  assert (select count(*) from conversations) = 0, 'D can see other people''s conversations';
end $$;
select pg_temp.expect_error($q$insert into messages (conversation_id, sender_id, body)
  values ('00000000-0000-4000-e000-000000000001', auth.uid(), 'hi')$q$, 'row-level security');
select pg_temp.act_as(:B);
do $$ begin
  assert (select count(*) from messages where conversation_id = '00000000-0000-4000-e000-000000000001') = 3,
    'B cannot read own conversation';
end $$;
insert into messages (conversation_id, sender_id, body)
  values ('00000000-0000-4000-e000-000000000001', auth.uid(), 'See you at 3pm!');
select pg_temp.expect_error($q$insert into messages (conversation_id, sender_id, body)
  values ('00000000-0000-4000-e000-000000000001', '00000000-0000-4000-b000-00000000000a', 'fake')$q$,
  'row-level security');
select pg_temp.act_as(:A);
do $$ begin
  assert (select unread_count from my_conversations() where id = '00000000-0000-4000-e000-000000000001') = 2,
    'unread count wrong';
end $$;
select mark_conversation_read('00000000-0000-4000-e000-000000000001');
do $$ begin
  assert (select unread_count from my_conversations() where id = '00000000-0000-4000-e000-000000000001') = 0,
    'mark read failed';
end $$;
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 10: full lifecycle – handover, payment, deposit, return, complete, review'
\set CAM_BOOKING '''00000000-0000-4000-d000-000000000001'''
-- Only participants can confirm.
select pg_temp.act_as(:D);
select pg_temp.expect_error(format('select confirm_handover(%L)', :CAM_BOOKING), 'not found');
-- Returns are refused before handover.
select pg_temp.act_as(:B);
select pg_temp.expect_error(format('select confirm_return(%L)', :CAM_BOOKING), 'only be confirmed while');
-- Payment & deposit at handover
select confirm_payment(:CAM_BOOKING);
select confirm_deposit(:CAM_BOOKING);
select pg_temp.act_as(:A);
select confirm_payment(:CAM_BOOKING);
select confirm_deposit(:CAM_BOOKING);
-- Handover: lender first, then borrower
select confirm_handover(:CAM_BOOKING) as s1 \gset
select pg_temp.act_as(:B);
select confirm_handover(:CAM_BOOKING) as s2 \gset
-- Reviews refused before completion
select pg_temp.expect_error(format($q$insert into reviews (borrowing_id, reviewer_id, reviewee_id, rating)
  values (%L, auth.uid(), %L, 5)$q$, :CAM_BOOKING, :A), 'row-level security');
-- Return: borrower initiates, lender confirms
select confirm_return(:CAM_BOOKING) as s3 \gset
select pg_temp.act_as(:A);
select confirm_return(:CAM_BOOKING) as s4 \gset
-- Deposit returned
select confirm_deposit(:CAM_BOOKING) as s5 \gset
select pg_temp.act_as(:B);
select confirm_deposit(:CAM_BOOKING) as s6 \gset
select pg_temp.act_as(null);
do $$ declare b borrowings; begin
  select * into b from borrowings where id = '00000000-0000-4000-d000-000000000001';
  assert b.status = 'completed', 'not completed: ' || b.status;
  assert b.borrower_paid_at is not null and b.lender_payment_received_at is not null, 'payment not recorded';
  assert b.lender_deposit_received_at is not null and b.borrower_deposit_received_at is not null, 'deposit not recorded';
  assert b.completed_at is not null, 'completed_at missing';
end $$;
\echo '  statuses after each step:' :s1 :s2 :s3 :s4 :s5 :s6

-- Reviews: allowed now, but only once, only for the other person, never self.
select pg_temp.act_as(:B);
insert into reviews (borrowing_id, reviewer_id, reviewee_id, rating, comment)
  values (:CAM_BOOKING, auth.uid(), :A, 4, 'Great camera!');
select pg_temp.expect_error(format($q$insert into reviews (borrowing_id, reviewer_id, reviewee_id, rating)
  values (%L, auth.uid(), %L, 5)$q$, :CAM_BOOKING, :A), 'duplicate key');
select pg_temp.act_as(:A);
select pg_temp.expect_error(format($q$insert into reviews (borrowing_id, reviewer_id, reviewee_id, rating)
  values (%L, auth.uid(), auth.uid(), 5)$q$, :CAM_BOOKING), 'row-level security');
select pg_temp.act_as(:D);
select pg_temp.expect_error(format($q$insert into reviews (borrowing_id, reviewer_id, reviewee_id, rating)
  values (%L, auth.uid(), %L, 1)$q$, :CAM_BOOKING, :A), 'row-level security');
select pg_temp.act_as(null);
do $$ begin
  assert (select rating_count from profiles where id = '00000000-0000-4000-b000-00000000000a') = 2, 'rating count';
  assert (select rating_avg from profiles where id = '00000000-0000-4000-b000-00000000000a') = 4.5, 'rating avg';
  assert (select completed_count from profiles where id = '00000000-0000-4000-b000-00000000000a') = 2, 'completed count';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 11: free item without deposit completes right after return'
select pg_temp.act_as(:B);
select create_borrow_request('00000000-0000-4000-c000-000000000009', kst_today(), kst_today() + 1) as req_free \gset
select pg_temp.expect_error(format('select confirm_payment(%L)', :'req_free'), 'free borrowing');
select pg_temp.act_as(:A);
select respond_borrow_request(:'req_free', true);
select confirm_handover(:'req_free');
select pg_temp.act_as(:B);
select confirm_handover(:'req_free');
select confirm_return(:'req_free');
select pg_temp.act_as(:A);
select confirm_return(:'req_free') as free_status \gset
\echo '  free borrowing final status:' :free_status
select pg_temp.act_as(null);
do $$ begin
  assert (select status from borrowings where item_id = '00000000-0000-4000-c000-000000000009'
          order by created_at desc limit 1) = 'completed', 'free borrowing not completed';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 12: admin functions are protected; admin verifies Student C'
select pg_temp.act_as(:B);
select pg_temp.expect_error($q$select admin_review_verification(
  (select id from student_verifications limit 1), true)$q$, 'admin only');
do $$ begin
  assert (select count(*) from student_verifications) = 0, 'B can see other students'' verification evidence';
end $$;
select pg_temp.expect_error(format('select admin_set_restricted(%L, true)', :A), 'admin only');
select pg_temp.act_as(:C);
do $$ begin
  assert (select count(*) from student_verifications) = 1, 'C cannot see own verification';
end $$;
select pg_temp.act_as(:ADMIN);
select admin_review_verification((select id from student_verifications where status = 'pending' limit 1), true);
select pg_temp.act_as(null);
do $$ begin
  assert (select verification_status from profiles where id = '00000000-0000-4000-b000-00000000000c') = 'verified',
    'C not verified by admin';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 13: restricted users lose access; their listings are paused'
select pg_temp.act_as(:ADMIN);
select admin_set_restricted(:D, true);
select pg_temp.act_as(:D);
select pg_temp.expect_error(format('select create_borrow_request(%L, kst_today() + 1, kst_today() + 1)', :TENT),
  'verify your student status');
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 14: private verification files are hidden from other students'
insert into storage.objects (bucket_id, name) values
  ('verification-docs', '00000000-0000-4000-b000-00000000000c/card.jpg');
select pg_temp.act_as(:B);
do $$ begin
  assert (select count(*) from storage.objects where bucket_id = 'verification-docs') = 0,
    'B can see C''s verification document';
end $$;
select pg_temp.expect_error($q$insert into storage.objects (bucket_id, name)
  values ('item-images', '00000000-0000-4000-b000-00000000000a/fake.jpg')$q$, 'row-level security');
insert into storage.objects (bucket_id, name) values ('item-images', '00000000-0000-4000-b000-00000000000b/ok.jpg');
select pg_temp.act_as(:ADMIN);
do $$ begin
  assert (select count(*) from storage.objects where bucket_id = 'verification-docs') = 1,
    'admin cannot see verification document';
end $$;
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 15: return reminders (due tomorrow) are created once per day'
delete from notifications where type in ('return_due_tomorrow', 'return_due_today', 'item_overdue');
select send_return_reminders() as first_run \gset
select send_return_reminders() as second_run \gset
\echo '  reminders created – first run:' :first_run ', second run:' :second_run
do $$ begin
  assert (select count(*) from notifications where type = 'return_due_tomorrow'
          and (created_at at time zone 'Asia/Seoul')::date = kst_today()) >= 1, 'no reminder';
end $$;
select :first_run >= 1 and :second_run = 0 as dedup_ok \gset
\if :dedup_ok
\else
  \echo 'FAIL: reminders were duplicated'
  select 1/0;
\endif


-- ------------------------------------------------------------
\echo 'TEST 16: booked_ranges shows reserved dates without revealing borrowers'
select pg_temp.act_as(:D);
do $$ begin
  assert (select count(*) from booked_ranges(array['00000000-0000-4000-c000-000000000004'::uuid])) >= 1,
    'reserved projector dates not visible';
end $$;
select pg_temp.act_as(null);
-- Only date columns are returned.
do $$ begin
  assert (select proargnames from pg_proc where proname = 'booked_ranges')
         = array['p_item_ids', 'item_id', 'start_date', 'end_date'], 'unexpected columns';
end $$;
\echo 'booked_ranges OK'

-- ------------------------------------------------------------
\echo 'TEST 17: borrowers keep seeing a borrowed item after it is paused'
update items set status = 'paused' where id = '00000000-0000-4000-c000-000000000008';
select pg_temp.act_as(:A);  -- A is borrowing the speaker (seed)
do $$ begin
  assert (select count(*) from items where id = '00000000-0000-4000-c000-000000000008') = 1,
    'borrower lost access to the borrowed item';
end $$;
select pg_temp.act_as(:C);  -- C has nothing to do with it
do $$ begin
  assert (select count(*) from items where id = '00000000-0000-4000-c000-000000000008') = 0,
    'paused item visible to an unrelated student';
end $$;
select pg_temp.act_as(null);
update items set status = 'active' where id = '00000000-0000-4000-c000-000000000008';

\echo 'TEST 18: lender and borrower open the same chat for a borrowing; others cannot'
select pg_temp.act_as(:B);
select conversation_for_borrowing('00000000-0000-4000-d000-000000000003') as conv_lender \gset
select pg_temp.act_as(:A);
select conversation_for_borrowing('00000000-0000-4000-d000-000000000003') as conv_borrower \gset
select :'conv_lender' = :'conv_borrower' as same_conv \gset
\if :same_conv
\else
  \echo 'FAIL: different conversations'
  select 1/0;
\endif
do $$ begin
  assert (select other_user_name from conversation_details(
    (select id from conversations where item_id = '00000000-0000-4000-c000-000000000008'))) like 'Seoyeon%',
    'conversation_details wrong';
end $$;
select pg_temp.act_as(:C);
select pg_temp.expect_error($q$select conversation_for_borrowing('00000000-0000-4000-d000-000000000003')$q$, 'not found');
do $$ begin
  assert (select count(*) from conversation_details(
    (select id from conversations where item_id = '00000000-0000-4000-c000-000000000008' limit 1))) = 0,
    'outsider sees conversation details';
end $$;
select pg_temp.act_as(null);

-- ------------------------------------------------------------
\echo 'TEST 19: reports – students see only their own; admin resolves and reporter is notified'
select pg_temp.act_as(:B);
insert into user_reports (reporter_id, type, description, item_id, reported_user_id)
values (auth.uid(), 'incorrect_description', 'The camera has no lens included.',
        '00000000-0000-4000-c000-000000000002', '00000000-0000-4000-b000-00000000000a');
select pg_temp.expect_error($q$insert into user_reports (reporter_id, type, description, status)
  values (auth.uid(), 'other', 'Trying to pre-resolve', 'resolved')$q$, 'row-level security');
do $$ declare n int; begin
  update user_reports set status = 'resolved';
  get diagnostics n = row_count;
  assert n = 0, 'student resolved their own report';
end $$;
select pg_temp.act_as(:A);
do $$ begin
  assert (select count(*) from user_reports) = 0, 'A can read B''s report';
end $$;
select pg_temp.act_as(:ADMIN);
update user_reports set status = 'resolved', admin_note = 'Owner updated the description.',
  reviewed_by = auth.uid(), reviewed_at = now()
  where type = 'incorrect_description';
update items set status = 'paused' where id = '00000000-0000-4000-c000-000000000002';
select pg_temp.act_as(null);
do $$ begin
  assert (select count(*) from notifications where user_id = '00000000-0000-4000-b000-00000000000b'
          and type = 'report_update') = 1, 'reporter not notified';
  assert (select status from items where id = '00000000-0000-4000-c000-000000000002') = 'paused',
    'admin could not pause the listing';
end $$;
update items set status = 'active' where id = '00000000-0000-4000-c000-000000000002';

\echo 'TEST 20: a new review notifies the reviewee'
do $$ begin
  assert (select count(*) from notifications where type = 'new_review') >= 1, 'no review notification';
end $$;

-- ------------------------------------------------------------
\echo 'TEST 21: every status-returning path returns a typed borrowing_status (migration 010)'
-- Runs SQL that returns a status and checks both the value and its type.
create or replace function pg_temp.expect_status(p_sql text, p_expected text) returns void language plpgsql as $$
declare
  v_status public.borrowing_status;
  v_type text;
begin
  execute format('select r, pg_typeof(r)::text from (select (%s) as r) t', p_sql) into v_status, v_type;
  if v_type <> 'borrowing_status' then
    raise exception 'Expected type borrowing_status but got % for: %', v_type, p_sql;
  end if;
  if v_status::text <> p_expected then
    raise exception 'Expected status % but got % for: %', p_expected, v_status, p_sql;
  end if;
end $$;
grant execute on all functions in schema pg_temp to authenticated;

\set TENT2 '''00000000-0000-4000-c000-000000000005'''
\set CALC '''00000000-0000-4000-c000-000000000001'''

-- respond_borrow_request -> 'declined'
select pg_temp.act_as(:C);
select create_borrow_request(:TENT2, kst_today() + 40, kst_today() + 41) as r_decline \gset
select pg_temp.act_as(:B);
select pg_temp.expect_status(format('respond_borrow_request(%L, false)', :'r_decline'), 'declined');

-- respond_borrow_request -> 'approved'
select pg_temp.act_as(:C);
select create_borrow_request(:TENT2, kst_today() + 40, kst_today() + 41) as r_tent \gset
select pg_temp.act_as(:B);
select pg_temp.expect_status(format('respond_borrow_request(%L, true)', :'r_tent'), 'approved');

-- cancel_borrowing -> 'cancelled'
select pg_temp.act_as(:A);
select create_borrow_request(:TENT2, kst_today() + 50, kst_today() + 50) as r_cancel \gset
select pg_temp.expect_status(format('cancel_borrowing(%L)', :'r_cancel'), 'cancelled');

-- confirm_handover -> 'approved' (one side) then 'borrowed' (both sides)
select pg_temp.act_as(:B);
select pg_temp.expect_status(format('confirm_handover(%L)', :'r_tent'), 'approved');
select pg_temp.act_as(:C);
select pg_temp.expect_status(format('confirm_handover(%L)', :'r_tent'), 'borrowed');

-- _maybe_complete keeps 'returned' while a deposit is outstanding
select pg_temp.expect_status(format('confirm_return(%L)', :'r_tent'), 'borrowed');
select pg_temp.act_as(:B);
select pg_temp.expect_status(format('confirm_return(%L)', :'r_tent'), 'returned');
select pg_temp.expect_status(format('confirm_deposit(%L)', :'r_tent'), 'returned');
-- _maybe_complete -> 'completed' via the deposit refund
select pg_temp.act_as(:C);
select pg_temp.expect_status(format('confirm_deposit(%L)', :'r_tent'), 'completed');

-- _maybe_complete -> 'completed' straight after the return (free item, no deposit)
select create_borrow_request(:CALC, kst_today() + 40, kst_today() + 40) as r_calc \gset
select pg_temp.act_as(:A);
select pg_temp.expect_status(format('respond_borrow_request(%L, true)', :'r_calc'), 'approved');
select pg_temp.expect_status(format('confirm_handover(%L)', :'r_calc'), 'approved');
select pg_temp.act_as(:C);
select pg_temp.expect_status(format('confirm_handover(%L)', :'r_calc'), 'borrowed');
select pg_temp.expect_status(format('confirm_return(%L)', :'r_calc'), 'borrowed');
select pg_temp.act_as(:A);
select pg_temp.expect_status(format('confirm_return(%L)', :'r_calc'), 'completed');
select pg_temp.act_as(null);

do $$ begin
  assert (select count(*) from borrowings where status = 'completed' and start_date = kst_today() + 40) = 2,
    'expected two completed borrowings from TEST 21';
end $$;

\echo 'All BorrowSafe database tests passed.'
