-- ============================================================
-- 010: explicit enum casts in borrowing status functions.
--
-- The Supabase database linter (plpgsql_check) reported
--   "target type is different type than source type
--    – cast text value to borrowing_status type"
-- for RETURN statements that returned bare string literals (e.g.
-- RETURN 'declined') from functions declared RETURNS
-- public.borrowing_status. PostgreSQL converted them implicitly, so the
-- behaviour was already correct; this makes the conversion explicit.
--
-- Each function below is identical to its definition in
-- 003_functions.sql except that every literal RETURN value now carries
-- ::public.borrowing_status. CREATE OR REPLACE keeps the existing
-- owner, grants/revokes, SECURITY DEFINER and search_path settings.
-- Safe to run more than once.
-- ============================================================

-- _maybe_complete: 1 literal return(s) cast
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
    return 'completed'::public.borrowing_status;
  end if;
  return b.status;
end $$;

-- respond_borrow_request: 2 literal return(s) cast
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
    return 'declined'::public.borrowing_status;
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

  return 'approved'::public.borrowing_status;
end $$;

-- cancel_borrowing: 1 literal return(s) cast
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
  return 'cancelled'::public.borrowing_status;
end $$;

-- confirm_handover: 2 literal return(s) cast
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
    return 'borrowed'::public.borrowing_status;
  end if;

  perform notify(
    case when v_is_lender then b.borrower_id else b.lender_id end,
    'handover_confirmation_needed', 'Confirm the handover',
    case when v_is_lender then 'The lender confirmed giving you the item. Please confirm you received it.'
         else 'The borrower confirmed receiving the item. Please confirm you gave it.' end,
    b.id, b.item_id);
  return 'approved'::public.borrowing_status;
end $$;
