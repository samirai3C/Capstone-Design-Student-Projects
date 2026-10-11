-- ============================================================
-- BorrowSafe security: helper functions, auth triggers,
-- column privileges and Row Level Security policies.
-- ============================================================

-- ---------- Helper functions (used inside policies) ----------
-- SECURITY DEFINER lets them read profiles without recursive RLS checks.

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'admin')
$$;

create or replace function public.is_verified()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from profiles
    where id = auth.uid() and verification_status = 'verified' and not is_restricted
  )
$$;

create or replace function public.my_university_id()
returns uuid language sql stable security definer set search_path = public as $$
  select university_id from profiles where id = auth.uid()
$$;

-- ---------- Create a profile automatically on sign-up ----------
-- The app passes full_name and university_id as sign-up metadata.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_university uuid;
begin
  begin
    v_university := nullif(new.raw_user_meta_data ->> 'university_id', '')::uuid;
  exception when invalid_text_representation then
    v_university := null;
  end;
  if v_university is not null
     and not exists (select 1 from universities where id = v_university and is_active) then
    v_university := null;
  end if;

  insert into profiles (id, full_name, university_id)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'Student'),
    v_university
  );
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Automatic verification by university email ----------
-- When a user confirms an email whose domain matches their university's
-- email_domain, they become verified. Otherwise admins review documents.
create or replace function public.handle_email_confirmed()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.email_confirmed_at is not null and old.email_confirmed_at is null then
    update profiles p
       set verification_status = 'verified'
      from universities u
     where p.id = new.id
       and u.id = p.university_id
       and u.email_domain is not null
       and lower(split_part(new.email, '@', 2)) = lower(u.email_domain)
       and p.verification_status <> 'verified';
  end if;
  return new;
end $$;

create trigger on_auth_user_email_confirmed
  after update of email_confirmed_at on auth.users
  for each row execute function public.handle_email_confirmed();

-- ---------- Protect profile fields ----------
-- Users may only edit their name, photo and (until verified) university.
revoke update on public.profiles from anon, authenticated;
grant update (full_name, avatar_url, university_id) on public.profiles to authenticated;

create or replace function public.guard_profile_update()
returns trigger language plpgsql as $$
begin
  if new.university_id is distinct from old.university_id
     and old.verification_status in ('verified', 'pending')
     and current_user = 'authenticated' then
    raise exception 'You cannot change university after verification has started.';
  end if;
  return new;
end $$;

create trigger guard_profile_update
  before update on public.profiles
  for each row execute function public.guard_profile_update();

-- ---------- Items: enforce owner's university & verification ----------
create or replace function public.guard_item_write()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_profile profiles;
begin
  select * into v_profile from profiles where id = new.owner_id;
  if tg_op = 'UPDATE' then
    new.owner_id := old.owner_id;
    new.university_id := old.university_id;
    -- Pausing/removing is always allowed (owner tidying up, or admin action).
    if new.status in ('paused', 'removed') then
      return new;
    end if;
  end if;
  if v_profile.verification_status <> 'verified' or v_profile.is_restricted then
    raise exception 'Only verified students can publish listings.';
  end if;
  if tg_op = 'INSERT' then
    new.university_id := v_profile.university_id;
  end if;
  return new;
end $$;

create trigger guard_item_write
  before insert or update on public.items
  for each row execute function public.guard_item_write();

-- ---------- Enable RLS everywhere ----------
alter table public.universities enable row level security;
alter table public.profiles enable row level security;
alter table public.student_verifications enable row level security;
alter table public.item_categories enable row level security;
alter table public.items enable row level security;
alter table public.item_images enable row level security;
alter table public.borrowings enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.favorites enable row level security;
alter table public.reviews enable row level security;
alter table public.notifications enable row level security;
alter table public.user_reports enable row level security;

-- ---------- universities ----------
-- Readable before login (the sign-up screen lists them).
create policy "universities: anyone reads active"
  on public.universities for select to anon, authenticated
  using (is_active or public.is_admin());
create policy "universities: admin inserts"
  on public.universities for insert to authenticated with check (public.is_admin());
create policy "universities: admin updates"
  on public.universities for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ---------- profiles ----------
-- Profiles hold only public info (name, photo, rating). Student numbers
-- and documents live in student_verifications.
create policy "profiles: logged-in users read"
  on public.profiles for select to authenticated using (true);
create policy "profiles: update own"
  on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- ---------- student_verifications ----------
revoke update, delete on public.student_verifications from anon, authenticated;
create policy "verifications: read own or admin"
  on public.student_verifications for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
create policy "verifications: submit own"
  on public.student_verifications for insert to authenticated
  with check (
    user_id = auth.uid()
    and status = 'pending'
    and reviewed_by is null
    and university_id = public.my_university_id()
  );

-- Submitting puts the profile in 'pending'.
create or replace function public.on_verification_submitted()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update profiles set verification_status = 'pending'
   where id = new.user_id and verification_status in ('unverified', 'rejected');
  return new;
end $$;

create trigger on_verification_submitted
  after insert on public.student_verifications
  for each row execute function public.on_verification_submitted();

-- ---------- item_categories ----------
create policy "categories: anyone reads"
  on public.item_categories for select to anon, authenticated using (true);

-- ---------- items ----------
create policy "items: read own university or own"
  on public.items for select to authenticated
  using (
    owner_id = auth.uid()
    or public.is_admin()
    or (status = 'active' and university_id = public.my_university_id())
  );
create policy "items: verified students create own"
  on public.items for insert to authenticated
  with check (owner_id = auth.uid() and public.is_verified());
create policy "items: owner updates"
  on public.items for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy "items: owner or admin deletes"
  on public.items for delete to authenticated
  using (owner_id = auth.uid() or public.is_admin());

-- ---------- item_images ----------
create policy "item_images: read with item"
  on public.item_images for select to authenticated
  using (exists (select 1 from public.items i where i.id = item_id));
create policy "item_images: owner adds"
  on public.item_images for insert to authenticated
  with check (exists (select 1 from public.items i where i.id = item_id and i.owner_id = auth.uid()));
create policy "item_images: owner updates"
  on public.item_images for update to authenticated
  using (exists (select 1 from public.items i where i.id = item_id and i.owner_id = auth.uid()));
create policy "item_images: owner removes"
  on public.item_images for delete to authenticated
  using (exists (select 1 from public.items i where i.id = item_id and i.owner_id = auth.uid()));

-- ---------- borrowings ----------
-- Read-only from the app. Every change goes through the RPC functions
-- in 003_functions.sql, which check who is allowed to do what.
revoke insert, update, delete on public.borrowings from anon, authenticated;
create policy "borrowings: participants or admin read"
  on public.borrowings for select to authenticated
  using (borrower_id = auth.uid() or lender_id = auth.uid() or public.is_admin());

-- ---------- conversations ----------
revoke insert, update, delete on public.conversations from anon, authenticated;
create policy "conversations: participants read"
  on public.conversations for select to authenticated
  using (borrower_id = auth.uid() or lender_id = auth.uid());

-- ---------- messages ----------
revoke update, delete on public.messages from anon, authenticated;
create policy "messages: participants read"
  on public.messages for select to authenticated
  using (exists (
    select 1 from public.conversations c
    where c.id = conversation_id and auth.uid() in (c.borrower_id, c.lender_id)
  ));
create policy "messages: participants send as self"
  on public.messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and read_at is null
    and exists (
      select 1 from public.conversations c
      where c.id = conversation_id and auth.uid() in (c.borrower_id, c.lender_id)
    )
  );

-- ---------- favorites ----------
create policy "favorites: own read"
  on public.favorites for select to authenticated using (user_id = auth.uid());
create policy "favorites: own add"
  on public.favorites for insert to authenticated with check (user_id = auth.uid());
create policy "favorites: own remove"
  on public.favorites for delete to authenticated using (user_id = auth.uid());

-- ---------- reviews ----------
revoke update, delete on public.reviews from anon, authenticated;
create policy "reviews: logged-in users read"
  on public.reviews for select to authenticated using (true);
-- Only the two participants of a COMPLETED borrowing, reviewing each other.
create policy "reviews: participants of completed borrowing"
  on public.reviews for insert to authenticated
  with check (
    reviewer_id = auth.uid()
    and exists (
      select 1 from public.borrowings b
      where b.id = borrowing_id
        and b.status = 'completed'
        and (
          (b.borrower_id = auth.uid() and reviewee_id = b.lender_id)
          or (b.lender_id = auth.uid() and reviewee_id = b.borrower_id)
        )
    )
  );

-- ---------- notifications ----------
-- Created only by server functions; users can mark their own as read.
revoke insert, update, delete on public.notifications from anon, authenticated;
grant update (is_read) on public.notifications to authenticated;
grant delete on public.notifications to authenticated;
create policy "notifications: own read"
  on public.notifications for select to authenticated using (user_id = auth.uid());
create policy "notifications: own mark read"
  on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "notifications: own delete"
  on public.notifications for delete to authenticated using (user_id = auth.uid());

-- ---------- user_reports ----------
revoke update, delete on public.user_reports from anon, authenticated;
grant update (status, admin_note, reviewed_by, reviewed_at) on public.user_reports to authenticated;
create policy "reports: own or admin read"
  on public.user_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_admin());
create policy "reports: submit own"
  on public.user_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and status = 'open'
    and admin_note is null
    and reviewed_by is null
  );
create policy "reports: admin updates"
  on public.user_reports for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Anonymous visitors get nothing except universities & categories.
revoke all on public.profiles, public.student_verifications, public.items,
  public.item_images, public.borrowings, public.conversations, public.messages,
  public.favorites, public.reviews, public.notifications, public.user_reports
  from anon;
