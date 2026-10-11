-- ============================================================
-- 1) Both people in a borrowing can always see its item, even if
--    the lender later pauses or removes the listing.
-- 2) Conversation for a borrowing, usable by lender AND borrower.
-- 3) Live updates of borrowing status for both participants.
-- ============================================================

create or replace function public.is_borrowing_party(p_item_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from borrowings
    where item_id = p_item_id and auth.uid() in (borrower_id, lender_id)
  )
$$;

create policy "items: parties of a borrowing read"
  on public.items for select to authenticated
  using (public.is_borrowing_party(id));

-- Returns (creating if needed) the chat between the borrower and lender
-- of a borrowing. Either participant may call it.
create or replace function public.conversation_for_borrowing(p_borrowing_id uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  b borrowings;
  v_id uuid;
begin
  select * into b from borrowings where id = p_borrowing_id;
  if not found or auth.uid() not in (b.borrower_id, b.lender_id) then
    raise exception 'Borrowing not found.';
  end if;

  insert into conversations (item_id, borrower_id, lender_id)
  values (b.item_id, b.borrower_id, b.lender_id)
  on conflict (item_id, borrower_id) do nothing;

  select id into v_id from conversations
   where item_id = b.item_id and borrower_id = b.borrower_id;
  return v_id;
end $$;

-- Header info for a chat room (other person + item), participants only.
create or replace function public.conversation_details(p_conversation_id uuid)
returns table (
  id uuid, item_id uuid, item_title text, item_image_path text,
  other_user_id uuid, other_user_name text, other_user_avatar text, other_user_verified boolean,
  i_am_lender boolean
) language sql stable security definer set search_path = public as $$
  select
    c.id, c.item_id, i.title,
    (select ii.storage_path from item_images ii where ii.item_id = i.id order by ii.position limit 1),
    p.id, p.full_name, p.avatar_url, p.verification_status = 'verified',
    c.lender_id = auth.uid()
  from conversations c
  join items i on i.id = c.item_id
  join profiles p on p.id = case when c.borrower_id = auth.uid() then c.lender_id else c.borrower_id end
  where c.id = p_conversation_id and auth.uid() in (c.borrower_id, c.lender_id)
$$;

alter publication supabase_realtime add table public.borrowings;
