-- ============================================================
-- Reserved date ranges for items, for the availability calendar.
-- Borrowings themselves stay private (RLS); this returns only the
-- dates, never who booked them.
-- ============================================================
create or replace function public.booked_ranges(p_item_ids uuid[])
returns table (item_id uuid, start_date date, end_date date)
language sql stable security definer set search_path = public as $$
  select b.item_id, b.start_date, b.end_date
  from borrowings b
  join items i on i.id = b.item_id
  where b.item_id = any(p_item_ids)
    and b.status in ('approved', 'borrowed')
    and b.end_date >= kst_today()
    and (i.university_id = my_university_id() or i.owner_id = auth.uid())
  order by b.item_id, b.start_date
$$;
revoke execute on function public.booked_ranges(uuid[]) from public, anon;
grant execute on function public.booked_ranges(uuid[]) to authenticated;
