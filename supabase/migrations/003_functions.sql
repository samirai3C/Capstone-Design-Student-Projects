-- ============================================================
-- BorrowSafe business logic.
-- Every state change of a borrowing happens here, inside the
-- database, so the Flutter app cannot skip any check.
-- Functions raise errors with user-friendly messages that the
-- app shows directly.
-- ============================================================

-- ---------- Internal: create a notification ----------
create or replace function public.notify(
  p_user uuid, p_type text, p_title text, p_body text,
  p_borrowing uuid default null, p_item uuid default null, p_conversation uuid default null
) returns void language sql security definer set search_path = public as $$
  insert into notifications (user_id, type, title, body, borrowing_id, item_id, conversation_id)
  values (p_user, p_type, p_title, p_body, p_borrowing, p_item, p_conversation)
$$;
revoke execute on function public.notify(uuid, text, text, text, uuid, uuid, uuid) from public, anon, authenticated;

-- ---------- Internal: load a borrowing the caller takes part in ----------
create or replace function public._lock_borrowing(p_id uuid)
returns public.borrowings language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
begin
  select * into b from borrowings where id = p_id for update;
  if not found or auth.uid() not in (b.borrower_id, b.lender_id) then
    raise exception 'Borrowing not found.';
  end if;
  return b;
end $$;
revoke execute on function public._lock_borrowing(uuid) from public, anon, authenticated;

-- ============================================================
-- CHAT
-- ============================================================

-- Open (or reuse) the conversation between the caller and an item's owner.
create or replace function public.get_or_create_conversation(p_item_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_item items;
  v_id uuid;
begin
  if not is_verified() then
    raise exception 'Please verify your student status before chatting.';
  end if;
  select * into v_item from items where id = p_item_id;
  if not found or v_item.university_id <> my_university_id() then
    raise exception 'Item not found.';
  end if;
  if v_item.owner_id = auth.uid() then
    raise exception 'This is your own item.';
  end if;

  insert into conversations (item_id, borrower_id, lender_id)
  values (p_item_id, auth.uid(), v_item.owner_id)
  on conflict (item_id, borrower_id) do nothing;

  select id into v_id from conversations
   where item_id = p_item_id and borrower_id = auth.uid();
  return v_id;
end $$;

-- After each message: update the conversation preview and notify the other person.
create or replace function public.on_message_sent()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c conversations;
  v_name text;
begin
  update conversations
     set last_message = left(new.body, 120), last_message_at = new.created_at
   where id = new.conversation_id
  returning * into c;

  select full_name into v_name from profiles where id = new.sender_id;
  perform notify(
    case when new.sender_id = c.borrower_id then c.lender_id else c.borrower_id end,
    'new_message', 'New message from ' || v_name, left(new.body, 80),
    null, c.item_id, c.id
  );
  return new;
end $$;

create trigger on_message_sent
  after insert on public.messages
  for each row execute function public.on_message_sent();

create or replace function public.mark_conversation_read(p_conversation_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (
    select 1 from conversations
    where id = p_conversation_id and auth.uid() in (borrower_id, lender_id)
  ) then
    raise exception 'Conversation not found.';
  end if;
  update messages set read_at = now()
   where conversation_id = p_conversation_id and sender_id <> auth.uid() and read_at is null;
  update notifications set is_read = true
   where user_id = auth.uid() and conversation_id = p_conversation_id and not is_read;
end $$;

-- Conversation list for the Chats tab, with the other person, item and unread count.
create or replace function public.my_conversations()
returns table (
  id uuid, item_id uuid, item_title text, item_image_path text,
  other_user_id uuid, other_user_name text, other_user_avatar text,
  last_message text, last_message_at timestamptz, unread_count integer
) language sql stable security definer set search_path = public as $$
  select
    c.id, c.item_id, i.title,
    (select ii.storage_path from item_images ii where ii.item_id = i.id order by ii.position limit 1),
    p.id, p.full_name, p.avatar_url,
    c.last_message, coalesce(c.last_message_at, c.created_at),
    (select count(*)::int from messages m
      where m.conversation_id = c.id and m.sender_id <> auth.uid() and m.read_at is null)
  from conversations c
  join items i on i.id = c.item_id
  join profiles p on p.id = case when c.borrower_id = auth.uid() then c.lender_id else c.borrower_id end
  where auth.uid() in (c.borrower_id, c.lender_id)
  order by coalesce(c.last_message_at, c.created_at) desc
$$;

-- ============================================================
-- BORROW REQUESTS
-- ============================================================

create or replace function public.create_borrow_request(
  p_item_id uuid, p_start date, p_end date,
  p_message text default null,
  p_payment_method public.payment_method default 'pay_at_handover'
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_item items;
  v_id uuid;
  v_name text;
  v_conversation uuid;
begin
  if not is_verified() then
    raise exception 'Please verify your student status before borrowing.';
  end if;

  select * into v_item from items where id = p_item_id;
  if not found or v_item.status <> 'active' or v_item.university_id <> my_university_id() then
    raise exception 'This item is not available.';
  end if;
  if v_item.owner_id = auth.uid() then
    raise exception 'You cannot borrow your own item.';
  end if;
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'Please choose a valid start and return date.';
  end if;
  if p_start < kst_today() then
    raise exception 'The start date cannot be in the past.';
  end if;
  if p_start < v_item.available_from or p_end > v_item.available_until then
    raise exception 'The item is only available from % to %.', v_item.available_from, v_item.available_until;
  end if;
  if p_end - p_start + 1 > v_item.max_days then
    raise exception 'This item can be borrowed for at most % days.', v_item.max_days;
  end if;
  if exists (
    select 1 from borrowings
    where item_id = p_item_id and status in ('approved', 'borrowed')
      and daterange(start_date, end_date, '[]') && daterange(p_start, p_end, '[]')
  ) then
    raise exception 'Some of these dates are already reserved. Please choose other dates.';
  end if;
  if exists (
    select 1 from borrowings
    where item_id = p_item_id and borrower_id = auth.uid() and status = 'pending'
  ) then
    raise exception 'You already have a pending request for this item.';
  end if;

  insert into borrowings (
    item_id, borrower_id, lender_id, start_date, end_date,
    price_per_day, deposit_amount, payment_method, message
  ) values (
    p_item_id, auth.uid(), v_item.owner_id, p_start, p_end,
    v_item.price_per_day, v_item.deposit_amount,
    case when v_item.price_per_day = 0 then 'free' else coalesce(p_payment_method, 'pay_at_handover') end,
    nullif(trim(p_message), '')
  ) returning id into v_id;

  select full_name into v_name from profiles where id = auth.uid();
  perform notify(
    v_item.owner_id, 'borrow_request', 'New borrow request',
    v_name || ' wants to borrow ' || v_item.title
      || ' (' || to_char(p_start, 'Mon DD') || ' – ' || to_char(p_end, 'Mon DD') || ').',
    v_id, p_item_id
  );

  -- Put the optional message into the chat so the conversation can continue there.
  if nullif(trim(p_message), '') is not null then
    v_conversation := get_or_create_conversation(p_item_id);
    insert into messages (conversation_id, sender_id, body)
    values (v_conversation, auth.uid(), trim(p_message));
  end if;

  return v_id;
end $$;

-- Lender accepts or declines a pending request.
create or replace function public.respond_borrow_request(p_borrowing_id uuid, p_accept boolean)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
  v_item items;
  v_other record;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.lender_id <> auth.uid() then
    raise exception 'Only the lender can respond to this request.';
  end if;
  if b.status <> 'pending' then
    raise exception 'This request has already been %.', b.status;
  end if;
  select * into v_item from items where id = b.item_id for update;

  if not p_accept then
    update borrowings set status = 'declined', declined_at = now() where id = b.id;
    perform notify(b.borrower_id, 'request_declined', 'Request declined',
      'Your request for ' || v_item.title || ' was declined.', b.id, b.item_id);
    return 'declined';
  end if;

  if not is_verified() then
    raise exception 'Please verify your student status before lending.';
  end if;
  if b.start_date < kst_today() then
    raise exception 'This request has expired because its start date has passed.';
  end if;

  begin
    update borrowings set status = 'approved', approved_at = now() where id = b.id;
  exception when exclusion_violation then
    raise exception 'These dates were already reserved by another approved request.';
  end;

  perform notify(b.borrower_id, 'request_accepted', 'Request accepted!',
    'Your request for ' || v_item.title || ' was accepted. Arrange pickup in chat.', b.id, b.item_id);

  -- Other pending requests for overlapping dates can no longer be approved.
  for v_other in
    update borrowings set status = 'declined', declined_at = now()
     where item_id = b.item_id and status = 'pending' and id <> b.id
       and daterange(start_date, end_date, '[]') && daterange(b.start_date, b.end_date, '[]')
    returning id, borrower_id
  loop
    perform notify(v_other.borrower_id, 'request_declined', 'Request declined',
      v_item.title || ' was reserved by someone else for those dates.', v_other.id, b.item_id);
  end loop;

  return 'approved';
end $$;

-- Borrower cancels before pickup (or lender cancels an approved booking).
create or replace function public.cancel_borrowing(p_borrowing_id uuid)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.status = 'pending' and b.borrower_id = auth.uid() then
    null;
  elsif b.status = 'approved' and b.lender_handover_at is null and b.borrower_handover_at is null then
    null;
  else
    raise exception 'This borrowing can no longer be cancelled.';
  end if;

  update borrowings set status = 'cancelled', cancelled_at = now() where id = b.id;
  perform notify(
    case when auth.uid() = b.borrower_id then b.lender_id else b.borrower_id end,
    'borrowing_cancelled', 'Borrowing cancelled',
    'A borrowing was cancelled by the other student.', b.id, b.item_id);
  return 'cancelled';
end $$;

-- ============================================================
-- HANDOVER, RETURN, PAYMENT, DEPOSIT
-- Each side confirms its own action. When both have confirmed,
-- the status moves forward automatically.
-- ============================================================

create or replace function public.confirm_handover(p_borrowing_id uuid)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
  v_is_lender boolean;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.status <> 'approved' then
    raise exception 'Handover can only be confirmed for an approved borrowing.';
  end if;
  v_is_lender := auth.uid() = b.lender_id;

  if v_is_lender then
    update borrowings set lender_handover_at = coalesce(lender_handover_at, now()) where id = b.id returning * into b;
  else
    update borrowings set borrower_handover_at = coalesce(borrower_handover_at, now()) where id = b.id returning * into b;
  end if;

  if b.lender_handover_at is not null and b.borrower_handover_at is not null then
    update borrowings set status = 'borrowed' where id = b.id;
    perform notify(b.lender_id, 'item_borrowed', 'Handover complete',
      'The item is now borrowed. Return date: ' || to_char(b.end_date, 'Mon DD') || '.', b.id, b.item_id);
    perform notify(b.borrower_id, 'item_borrowed', 'Handover complete',
      'Enjoy! Please return it by ' || to_char(b.end_date, 'Mon DD') || '.', b.id, b.item_id);
    return 'borrowed';
  end if;

  perform notify(
    case when v_is_lender then b.borrower_id else b.lender_id end,
    'handover_confirmation_needed', 'Confirm the handover',
    case when v_is_lender then 'The lender confirmed giving you the item. Please confirm you received it.'
         else 'The borrower confirmed receiving the item. Please confirm you gave it.' end,
    b.id, b.item_id);
  return 'approved';
end $$;

-- Moves a returned borrowing to completed when nothing else is outstanding.
create or replace function public._maybe_complete(b public.borrowings)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
begin
  if b.status = 'returned'
     and (b.deposit_amount = 0
          or (b.lender_deposit_returned_at is not null and b.borrower_deposit_received_at is not null)) then
    update borrowings set status = 'completed', completed_at = now() where id = b.id;
    update profiles set completed_count = completed_count + 1 where id in (b.borrower_id, b.lender_id);
    perform notify(b.borrower_id, 'review_available', 'Borrowing completed',
      'How was it? Leave a review for the lender.', b.id, b.item_id);
    perform notify(b.lender_id, 'review_available', 'Borrowing completed',
      'How was it? Leave a review for the borrower.', b.id, b.item_id);
    return 'completed';
  end if;
  return b.status;
end $$;
revoke execute on function public._maybe_complete(public.borrowings) from public, anon, authenticated;

create or replace function public.confirm_return(p_borrowing_id uuid)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
  v_is_lender boolean;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.status <> 'borrowed' then
    raise exception 'Return can only be confirmed while the item is borrowed.';
  end if;
  v_is_lender := auth.uid() = b.lender_id;

  if v_is_lender then
    update borrowings set lender_return_at = coalesce(lender_return_at, now()) where id = b.id returning * into b;
  else
    update borrowings set borrower_return_at = coalesce(borrower_return_at, now()) where id = b.id returning * into b;
  end if;

  if b.lender_return_at is not null and b.borrower_return_at is not null then
    update borrowings set status = 'returned' where id = b.id returning * into b;
    if b.deposit_amount > 0 then
      perform notify(b.lender_id, 'deposit_confirmation_needed', 'Return the deposit',
        'The item is back. Return the ₩' || to_char(b.deposit_amount, 'FM999,999,999') || ' deposit and confirm.', b.id, b.item_id);
      perform notify(b.borrower_id, 'deposit_confirmation_needed', 'Deposit return',
        'Confirm once you receive your deposit back.', b.id, b.item_id);
    end if;
    return _maybe_complete(b);
  end if;

  perform notify(
    case when v_is_lender then b.borrower_id else b.lender_id end,
    'return_confirmation_needed', 'Confirm the return',
    case when v_is_lender then 'The lender confirmed receiving the item back. Please confirm the return.'
         else 'The borrower says the item was returned. Please confirm you received it.' end,
    b.id, b.item_id);
  return b.status;
end $$;

-- Records that the borrowing fee was paid (borrower) / received (lender).
create or replace function public.confirm_payment(p_borrowing_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.fee_total = 0 then
    raise exception 'This is a free borrowing; there is no fee to confirm.';
  end if;
  if b.status not in ('approved', 'borrowed', 'returned', 'completed') then
    raise exception 'Payment can only be confirmed after the request is accepted.';
  end if;

  if auth.uid() = b.lender_id then
    update borrowings set lender_payment_received_at = coalesce(lender_payment_received_at, now()) where id = b.id;
  else
    update borrowings set borrower_paid_at = coalesce(borrower_paid_at, now()) where id = b.id;
    if b.lender_payment_received_at is null then
      perform notify(b.lender_id, 'payment_confirmation_needed', 'Confirm payment',
        'The borrower says they paid ₩' || to_char(b.fee_total, 'FM999,999,999') || '. Please confirm.', b.id, b.item_id);
    end if;
  end if;
end $$;

-- Deposit: at handover (paid / received) and after return (returned / received back).
create or replace function public.confirm_deposit(p_borrowing_id uuid)
returns public.borrowing_status language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
  v_is_lender boolean;
begin
  b := _lock_borrowing(p_borrowing_id);
  if b.deposit_amount = 0 then
    raise exception 'This borrowing has no deposit.';
  end if;
  v_is_lender := auth.uid() = b.lender_id;

  if b.status in ('approved', 'borrowed') then
    if v_is_lender then
      update borrowings set lender_deposit_received_at = coalesce(lender_deposit_received_at, now()) where id = b.id;
    else
      update borrowings set borrower_deposit_paid_at = coalesce(borrower_deposit_paid_at, now()) where id = b.id;
    end if;
    return b.status;
  elsif b.status = 'returned' then
    if v_is_lender then
      update borrowings set lender_deposit_returned_at = coalesce(lender_deposit_returned_at, now()) where id = b.id returning * into b;
    else
      update borrowings set borrower_deposit_received_at = coalesce(borrower_deposit_received_at, now()) where id = b.id returning * into b;
    end if;
    return _maybe_complete(b);
  end if;
  raise exception 'The deposit cannot be confirmed at this stage.';
end $$;

-- ============================================================
-- REVIEWS: keep each profile's average rating up to date
-- ============================================================
create or replace function public.on_review_created()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update profiles p set
    rating_count = s.cnt,
    rating_avg = round(s.avg_rating, 1)
  from (select count(*) cnt, avg(rating) avg_rating from reviews where reviewee_id = new.reviewee_id) s
  where p.id = new.reviewee_id;
  return new;
end $$;

create trigger on_review_created
  after insert on public.reviews
  for each row execute function public.on_review_created();

-- ============================================================
-- ADMIN
-- ============================================================
create or replace function public.admin_review_verification(
  p_verification_id uuid, p_approve boolean, p_note text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v student_verifications;
begin
  if not is_admin() then
    raise exception 'Admin only.';
  end if;
  select * into v from student_verifications where id = p_verification_id for update;
  if not found or v.status <> 'pending' then
    raise exception 'This verification request is not pending.';
  end if;

  update student_verifications
     set status = case when p_approve then 'approved'::review_status else 'rejected'::review_status end,
         admin_note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
   where id = v.id;
  update profiles
     set verification_status = case when p_approve then 'verified'::verification_status else 'rejected'::verification_status end,
         university_id = v.university_id
   where id = v.user_id;

  perform notify(v.user_id,
    case when p_approve then 'verification_approved' else 'verification_rejected' end,
    case when p_approve then 'You are verified!' else 'Verification not approved' end,
    case when p_approve then 'You can now borrow and lend items.'
         else coalesce(p_note, 'Please check your document and submit again.') end);
end $$;

create or replace function public.admin_set_restricted(p_user_id uuid, p_restricted boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then
    raise exception 'Admin only.';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'You cannot restrict yourself.';
  end if;
  update profiles set is_restricted = p_restricted where id = p_user_id;
  if p_restricted then
    update items set status = 'paused' where owner_id = p_user_id and status = 'active';
  end if;
end $$;

-- ============================================================
-- RETURN REMINDERS (run daily by pg_cron, see 005_cron.sql)
-- ============================================================
create or replace function public.send_return_reminders()
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_count integer := 0;
  v_today date := kst_today();
  v_type text;
  v_body text;
begin
  for r in
    select b.*, i.title from borrowings b join items i on i.id = b.item_id
    where b.status = 'borrowed' and b.end_date <= v_today + 1
  loop
    if r.end_date = v_today + 1 then
      v_type := 'return_due_tomorrow'; v_body := 'Your ' || r.title || ' is due tomorrow.';
    elsif r.end_date = v_today then
      v_type := 'return_due_today'; v_body := 'Your ' || r.title || ' must be returned today.';
    else
      v_type := 'item_overdue'; v_body := 'Your borrowing period for ' || r.title || ' has ended. Please return it.';
    end if;

    -- At most one reminder of each kind per borrowing per day.
    if not exists (
      select 1 from notifications
      where borrowing_id = r.id and type = v_type and user_id = r.borrower_id
        and (created_at at time zone 'Asia/Seoul')::date = v_today
    ) then
      perform notify(r.borrower_id, v_type,
        case when v_type = 'item_overdue' then 'Item overdue' else 'Return reminder' end,
        v_body, r.id, r.item_id);
      if v_type = 'item_overdue' then
        perform notify(r.lender_id, 'item_overdue', 'Item overdue',
          r.title || ' has not been returned yet.', r.id, r.item_id);
      end if;
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end $$;
revoke execute on function public.send_return_reminders() from public, anon, authenticated;
