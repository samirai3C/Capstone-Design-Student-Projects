-- ============================================================
-- Reviews, reports and admin moderation.
-- ============================================================

-- Admins may hide or restore any listing (e.g. after a report).
create policy "items: admin updates"
  on public.items for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Tell students when someone reviews them (and keep the rating up to date).
create or replace function public.on_review_created()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_name text;
begin
  update profiles p set
    rating_count = s.cnt,
    rating_avg = round(s.avg_rating, 1)
  from (select count(*) cnt, avg(rating) avg_rating from reviews where reviewee_id = new.reviewee_id) s
  where p.id = new.reviewee_id;

  select full_name into v_name from profiles where id = new.reviewer_id;
  perform notify(new.reviewee_id, 'new_review', 'New review',
    v_name || ' gave you ' || new.rating || ' star' || case when new.rating = 1 then '' else 's' end || '.',
    new.borrowing_id);
  return new;
end $$;

-- Tell the reporter when an admin updates their report.
create or replace function public.on_report_reviewed()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and new.status in ('resolved', 'dismissed', 'in_review') then
    perform notify(new.reporter_id, 'report_update',
      case new.status
        when 'resolved' then 'Your report was resolved'
        when 'dismissed' then 'Your report was closed'
        else 'Your report is being reviewed'
      end,
      coalesce(new.admin_note, 'Thank you for helping keep BorrowSafe safe.'),
      new.borrowing_id, new.item_id);
  end if;
  return new;
end $$;

create trigger on_report_reviewed
  after update on public.user_reports
  for each row execute function public.on_report_reviewed();

-- Admins see who reported what (reporter + reported user names).
-- profiles are already readable by logged-in users, so no extra policy needed.
