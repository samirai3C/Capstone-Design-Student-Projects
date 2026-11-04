-- BorrowSafe: complete database setup (generated from supabase/migrations).
-- Paste into Supabase Dashboard > SQL Editor > New query > Run. Run ONCE.

-- >>> migrations/001_schema.sql
-- ============================================================
-- BorrowSafe schema: tables, types, indexes, constraints.
-- Security (RLS) is in 002, business logic (RPCs) in 003.
-- ============================================================

create extension if not exists btree_gist with schema extensions;

-- ---------- Enum types ----------
create type public.verification_status as enum ('unverified', 'pending', 'verified', 'rejected');
create type public.user_role as enum ('student', 'admin');
create type public.item_condition as enum ('like_new', 'good', 'fair', 'used');
create type public.item_status as enum ('active', 'paused', 'removed');
create type public.borrowing_status as enum (
  'pending', 'approved', 'borrowed', 'returned', 'completed', 'declined', 'cancelled'
);
create type public.payment_method as enum ('pay_at_handover', 'bank_transfer', 'cash', 'free');
create type public.review_status as enum ('pending', 'approved', 'rejected');
create type public.report_status as enum ('open', 'in_review', 'resolved', 'dismissed');
create type public.report_type as enum (
  'item_not_returned', 'item_damaged', 'incorrect_description',
  'deposit_not_returned', 'payment_problem', 'inappropriate_listing', 'other'
);

-- ---------- Helpers ----------
create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- All borrowing dates use Korean local time.
create or replace function public.kst_today()
returns date language sql stable as $$
  select (now() at time zone 'Asia/Seoul')::date
$$;

-- ---------- universities ----------
create table public.universities (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  -- e.g. 'ks.ac.kr'. When set, a confirmed account with this
  -- email domain is verified automatically. Null = admin review only.
  email_domain text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------- profiles (one per auth user) ----------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  university_id uuid references public.universities (id),
  full_name text not null check (char_length(full_name) between 1 and 50),
  avatar_url text,
  verification_status public.verification_status not null default 'unverified',
  role public.user_role not null default 'student',
  is_restricted boolean not null default false,
  rating_avg numeric(2, 1) not null default 0,
  rating_count integer not null default 0,
  completed_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index profiles_university_idx on public.profiles (university_id);

-- ---------- student_verifications (private evidence) ----------
create table public.student_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  university_id uuid not null references public.universities (id),
  student_number text not null check (char_length(student_number) between 4 and 20),
  -- Path inside the private 'verification-docs' storage bucket.
  document_path text not null,
  status public.review_status not null default 'pending',
  admin_note text,
  reviewed_by uuid references public.profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index student_verifications_user_idx on public.student_verifications (user_id);
create unique index student_verifications_one_pending
  on public.student_verifications (user_id) where status = 'pending';

-- ---------- item_categories ----------
create table public.item_categories (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  icon text not null, -- Material icon name used by the app
  sort_order integer not null
);

-- ---------- items ----------
create table public.items (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  university_id uuid not null references public.universities (id),
  category_id uuid not null references public.item_categories (id),
  title text not null check (char_length(title) between 2 and 80),
  description text not null default '' check (char_length(description) <= 2000),
  condition public.item_condition not null,
  price_per_day integer not null default 0 check (price_per_day between 0 and 1000000), -- 0 = free
  deposit_amount integer not null default 0 check (deposit_amount between 0 and 5000000),
  pickup_area text not null check (char_length(pickup_area) between 2 and 80),
  available_from date not null,
  available_until date not null,
  max_days integer not null default 7 check (max_days between 1 and 60),
  -- Optional clothing details
  clothing_size text,
  clothing_brand text,
  clothing_material text,
  clothing_fit text,
  clothing_cleaning_status text,
  status public.item_status not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (available_until >= available_from)
);
create index items_feed_idx on public.items (university_id, status, created_at desc);
create index items_category_idx on public.items (category_id);
create index items_owner_idx on public.items (owner_id);

-- ---------- item_images ----------
create table public.item_images (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items (id) on delete cascade,
  storage_path text not null, -- path in public 'item-images' bucket
  position smallint not null default 0,
  created_at timestamptz not null default now()
);
create index item_images_item_idx on public.item_images (item_id, position);

-- ---------- borrowings (request -> completed, one row) ----------
create table public.borrowings (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items (id) on delete restrict,
  borrower_id uuid not null references public.profiles (id),
  lender_id uuid not null references public.profiles (id),
  start_date date not null,
  end_date date not null, -- return date, inclusive
  days integer generated always as (end_date - start_date + 1) stored,
  -- Prices are copied at request time so later listing edits don't change them.
  price_per_day integer not null check (price_per_day >= 0),
  deposit_amount integer not null check (deposit_amount >= 0),
  fee_total integer generated always as ((end_date - start_date + 1) * price_per_day) stored,
  payment_method public.payment_method not null default 'pay_at_handover',
  message text check (char_length(message) <= 500),
  status public.borrowing_status not null default 'pending',
  -- Two-sided confirmations (null = not yet confirmed)
  lender_handover_at timestamptz,
  borrower_handover_at timestamptz,
  borrower_paid_at timestamptz,
  lender_payment_received_at timestamptz,
  borrower_deposit_paid_at timestamptz,
  lender_deposit_received_at timestamptz,
  borrower_return_at timestamptz,
  lender_return_at timestamptz,
  lender_deposit_returned_at timestamptz,
  borrower_deposit_received_at timestamptz,
  approved_at timestamptz,
  declined_at timestamptz,
  cancelled_at timestamptz,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_date >= start_date),
  check (borrower_id <> lender_id),
  -- The core safety rule: the database itself refuses two active
  -- reservations of the same item whose dates overlap.
  constraint borrowings_no_overlap exclude using gist (
    item_id with =,
    daterange(start_date, end_date, '[]') with &&
  ) where (status in ('approved', 'borrowed'))
);
create index borrowings_borrower_idx on public.borrowings (borrower_id, status);
create index borrowings_lender_idx on public.borrowings (lender_id, status);
create index borrowings_item_idx on public.borrowings (item_id, status);

-- ---------- conversations & messages ----------
create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references public.items (id) on delete cascade,
  borrower_id uuid not null references public.profiles (id) on delete cascade,
  lender_id uuid not null references public.profiles (id) on delete cascade,
  last_message text,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (item_id, borrower_id),
  check (borrower_id <> lender_id)
);
create index conversations_borrower_idx on public.conversations (borrower_id);
create index conversations_lender_idx on public.conversations (lender_id);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index messages_conversation_idx on public.messages (conversation_id, created_at);

-- ---------- favorites ----------
create table public.favorites (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  item_id uuid not null references public.items (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, item_id)
);

-- ---------- reviews ----------
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  borrowing_id uuid not null references public.borrowings (id) on delete cascade,
  reviewer_id uuid not null references public.profiles (id) on delete cascade,
  reviewee_id uuid not null references public.profiles (id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (char_length(comment) <= 500),
  created_at timestamptz not null default now(),
  unique (borrowing_id, reviewer_id),
  check (reviewer_id <> reviewee_id)
);
create index reviews_reviewee_idx on public.reviews (reviewee_id, created_at desc);

-- ---------- notifications ----------
create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type text not null,
  title text not null,
  body text not null default '',
  borrowing_id uuid references public.borrowings (id) on delete cascade,
  item_id uuid references public.items (id) on delete cascade,
  conversation_id uuid references public.conversations (id) on delete cascade,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, is_read, created_at desc);

-- ---------- user_reports (problems & disputes) ----------
create table public.user_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  type public.report_type not null,
  description text not null check (char_length(description) between 5 and 2000),
  borrowing_id uuid references public.borrowings (id) on delete set null,
  item_id uuid references public.items (id) on delete set null,
  reported_user_id uuid references public.profiles (id) on delete set null,
  photo_paths text[] not null default '{}', -- private 'report-photos' bucket
  status public.report_status not null default 'open',
  admin_note text,
  reviewed_by uuid references public.profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index user_reports_status_idx on public.user_reports (status, created_at desc);

-- ---------- updated_at triggers ----------
do $$
declare t text;
begin
  foreach t in array array[
    'universities', 'profiles', 'student_verifications', 'items',
    'borrowings', 'conversations', 'user_reports'
  ] loop
    execute format(
      'create trigger set_updated_at before update on public.%I
       for each row execute function public.set_updated_at()', t);
  end loop;
end $$;

-- >>> migrations/002_security.sql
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

-- >>> migrations/003_functions.sql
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

-- >>> migrations/004_storage.sql
-- ============================================================
-- BorrowSafe file storage.
-- Every upload goes into a folder named after the uploader's
-- user id: <bucket>/<user_id>/<file>. Policies check that folder.
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('item-images', 'item-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp']),
  -- Private: only the owner and admins can read.
  ('verification-docs', 'verification-docs', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']),
  ('report-photos', 'report-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Public buckets (item-images, avatars) are readable through public URLs.
-- Uploading/deleting is limited to the owner's own folder.
create policy "public images: upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "public images: delete own"
  on storage.objects for delete to authenticated
  using (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Private buckets: owner uploads and reads own files; admins read all.
create policy "private files: upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id in ('verification-docs', 'report-photos')
    and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "private files: owner or admin reads"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('verification-docs', 'report-photos')
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin())
  );

-- >>> migrations/005_realtime_cron.sql
-- ============================================================
-- Realtime (live chat & notifications) and daily reminders.
-- ============================================================

-- Supabase Realtime streams inserts on these tables to the app.
-- RLS still applies: users only receive rows they may read.
alter publication supabase_realtime add table public.messages;
alter publication supabase_realtime add table public.notifications;

-- Daily return reminders at 09:00 Korea time (00:00 UTC).
-- pg_cron is available on every Supabase project, including Free.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule(
      'borrowsafe-return-reminders',
      '0 0 * * *',
      'select public.send_return_reminders()'
    );
  else
    raise notice 'pg_cron not available: return reminders are not scheduled.';
  end if;
end $$;

-- >>> migrations/006_booked_ranges.sql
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

-- >>> migrations/007_storage_owner_select.sql
-- Storage deletes need SELECT permission on the object as well as DELETE.
-- Without this, removing a listing photo silently left the file behind.
create policy "public images: owner reads own"
  on storage.objects for select to authenticated
  using (
    bucket_id in ('item-images', 'avatars')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- >>> migrations/008_borrowing_access_and_chat.sql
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

-- >>> migrations/009_reviews_reports_admin.sql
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

-- >>> migrations/010_explicit_borrowing_status_casts.sql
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

-- >>> migrations/011_lost_and_found.sql
-- ============================================================
-- Lost & Found.
-- Students post things they LOST or FOUND on campus (own university
-- only). Found posts can keep a hidden detail that only the real
-- owner would know; owners claim found items and the finder accepts
-- or rejects each claim. Accepting (or answering a lost post) opens
-- a chat. Open posts close automatically after 30 days.
-- All writes go through the functions below.
-- ============================================================

create type public.lost_found_kind as enum ('lost', 'found');
-- resolved = returned to its owner, closed = closed by author or after
-- 30 days, removed = taken down by an admin.
create type public.lost_found_status as enum ('open', 'resolved', 'closed', 'removed');
create type public.lost_found_claim_status as enum ('pending', 'accepted', 'rejected');

create table public.lost_found_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles (id) on delete cascade,
  university_id uuid not null references public.universities (id),
  kind public.lost_found_kind not null,
  category text not null check (category in (
    'id_card', 'keys', 'wallet', 'phone', 'electronics', 'bag', 'books', 'clothing', 'other'
  )),
  title text not null check (char_length(title) between 3 and 80),
  description text not null default '' check (char_length(description) <= 1000),
  location text not null check (char_length(location) between 2 and 120),
  happened_on date not null,
  image_path text, -- public 'lost-found-images' bucket: <author_id>/<file>
  status public.lost_found_status not null default 'open',
  closed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index lost_found_posts_feed_idx
  on public.lost_found_posts (university_id, status, kind, created_at desc);
create index lost_found_posts_author_idx on public.lost_found_posts (author_id, created_at desc);
create trigger lost_found_posts_updated_at
  before update on public.lost_found_posts
  for each row execute function public.set_updated_at();

-- The hidden detail lives in its own table so other students can never
-- select it, even though they can read the post.
create table public.lost_found_secrets (
  post_id uuid primary key references public.lost_found_posts (id) on delete cascade,
  detail text not null check (char_length(detail) between 2 and 200)
);

-- "This is mine" (found posts) or "I found this" (lost posts).
create table public.lost_found_claims (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.lost_found_posts (id) on delete cascade,
  claimant_id uuid not null references public.profiles (id) on delete cascade,
  message text not null check (char_length(message) between 5 and 1000),
  status public.lost_found_claim_status not null default 'pending',
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  unique (post_id, claimant_id)
);
create index lost_found_claims_claimant_idx on public.lost_found_claims (claimant_id, created_at desc);

-- ---------- Chats and notifications can belong to a post ----------
alter table public.conversations
  alter column item_id drop not null,
  add column lost_found_post_id uuid references public.lost_found_posts (id) on delete cascade,
  add constraint conversations_one_subject
    check ((item_id is null) <> (lost_found_post_id is null)),
  add constraint conversations_post_person_unique unique (lost_found_post_id, borrower_id);

alter table public.notifications
  add column lost_found_post_id uuid references public.lost_found_posts (id) on delete cascade;

alter table public.user_reports
  add column lost_found_post_id uuid references public.lost_found_posts (id) on delete set null;

-- ---------- Helpers (security definer: no recursive RLS) ----------
create or replace function public.is_lost_found_author(p_post_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from lost_found_posts where id = p_post_id and author_id = auth.uid())
$$;

create or replace function public.has_lost_found_claim(p_post_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from lost_found_claims where post_id = p_post_id and claimant_id = auth.uid()
  )
$$;

-- ---------- Row Level Security ----------
alter table public.lost_found_posts enable row level security;
alter table public.lost_found_secrets enable row level security;
alter table public.lost_found_claims enable row level security;
revoke all on public.lost_found_posts, public.lost_found_secrets, public.lost_found_claims from anon;
revoke insert, update, delete on public.lost_found_posts, public.lost_found_secrets,
  public.lost_found_claims from authenticated;

create policy "lost_found_posts: open at own university, own, claimed or admin"
  on public.lost_found_posts for select to authenticated
  using (
    author_id = auth.uid()
    or public.is_admin()
    or (status = 'open' and university_id = public.my_university_id())
    or public.has_lost_found_claim(id)
  );

create policy "lost_found_secrets: author or admin"
  on public.lost_found_secrets for select to authenticated
  using (public.is_lost_found_author(post_id) or public.is_admin());

create policy "lost_found_claims: claimant, post author or admin"
  on public.lost_found_claims for select to authenticated
  using (
    claimant_id = auth.uid()
    or public.is_lost_found_author(post_id)
    or public.is_admin()
  );

-- Chats on a post: same participants rule as item chats (already in place).
create policy "lost_found_posts: chat participants read"
  on public.lost_found_posts for select to authenticated
  using (exists (
    select 1 from public.conversations c
    where c.lost_found_post_id = id and auth.uid() in (c.borrower_id, c.lender_id)
  ));

-- ---------- Storage: public photos, uploads into own folder ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('lost-found-images', 'lost-found-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "lost-found images: upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'lost-found-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
create policy "lost-found images: delete own"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'lost-found-images'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ---------- Internal: notification about a post ----------
create or replace function public.notify_lost_found(
  p_user uuid, p_type text, p_title text, p_body text,
  p_post uuid, p_conversation uuid default null
) returns void language sql security definer set search_path = public as $$
  insert into notifications (user_id, type, title, body, lost_found_post_id, conversation_id)
  values (p_user, p_type, p_title, p_body, p_post, p_conversation)
$$;
revoke execute on function public.notify_lost_found(uuid, text, text, text, uuid, uuid)
  from public, anon, authenticated;

-- Internal: chat between a post's author and another student.
create or replace function public._lost_found_conversation(p_post_id uuid, p_other uuid, p_author uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  insert into conversations (lost_found_post_id, borrower_id, lender_id)
  values (p_post_id, p_other, p_author)
  on conflict (lost_found_post_id, borrower_id) do nothing;
  select id into v_id from conversations
   where lost_found_post_id = p_post_id and borrower_id = p_other;
  return v_id;
end $$;
revoke execute on function public._lost_found_conversation(uuid, uuid, uuid)
  from public, anon, authenticated;

-- ============================================================
-- Functions used by the app
-- ============================================================

-- Create a post. Upload the photo first (to <your id>/...) and pass its path.
create or replace function public.create_lost_found_post(
  p_kind public.lost_found_kind,
  p_category text,
  p_title text,
  p_description text,
  p_location text,
  p_happened_on date,
  p_image_path text default null,
  p_secret_detail text default null
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_secret text := nullif(trim(coalesce(p_secret_detail, '')), '');
begin
  if not is_verified() then
    raise exception 'Please verify your student status before posting.';
  end if;
  if p_happened_on > kst_today() then
    raise exception 'The date cannot be in the future.';
  end if;
  if p_happened_on < kst_today() - 365 then
    raise exception 'The date must be within the last year.';
  end if;
  if p_image_path is not null and split_part(p_image_path, '/', 1) <> auth.uid()::text then
    raise exception 'Invalid photo.';
  end if;
  if v_secret is not null and p_kind <> 'found' then
    raise exception 'Only found items can have a hidden detail.';
  end if;

  insert into lost_found_posts (
    author_id, university_id, kind, category, title, description, location, happened_on, image_path
  ) values (
    auth.uid(), my_university_id(), p_kind, p_category, trim(p_title),
    trim(coalesce(p_description, '')), trim(p_location), p_happened_on, p_image_path
  ) returning id into v_id;

  if v_secret is not null then
    insert into lost_found_secrets (post_id, detail) values (v_id, v_secret);
  end if;
  return v_id;
end $$;

-- "This is mine" on a found post (waits for the finder), or
-- "I found this" on a lost post (opens a chat straight away).
-- Returns the conversation id for lost posts, null for found posts.
create or replace function public.respond_to_lost_found(p_post_id uuid, p_message text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  p lost_found_posts;
  v_name text;
  v_conversation uuid;
  v_message text := trim(coalesce(p_message, ''));
begin
  if not is_verified() then
    raise exception 'Please verify your student status first.';
  end if;
  select * into p from lost_found_posts where id = p_post_id for update;
  if not found or p.university_id <> my_university_id() then
    raise exception 'Post not found.';
  end if;
  if p.author_id = auth.uid() then
    raise exception 'This is your own post.';
  end if;
  if p.status <> 'open' then
    raise exception 'This post is closed.';
  end if;
  if exists (select 1 from lost_found_claims where post_id = p.id and claimant_id = auth.uid()) then
    if p.kind = 'found' then
      raise exception 'You already claimed this item.';
    end if;
    raise exception 'You already replied to this post.';
  end if;
  if char_length(v_message) < 5 then
    raise exception 'Please write at least 5 characters.';
  end if;

  select full_name into v_name from profiles where id = auth.uid();

  if p.kind = 'found' then
    insert into lost_found_claims (post_id, claimant_id, message)
    values (p.id, auth.uid(), v_message);
    perform notify_lost_found(p.author_id, 'lost_found_claim', 'New claim',
      v_name || ' says "' || p.title || '" is theirs. Check their description.', p.id);
    return null;
  end if;

  -- Lost post: the reply is accepted at once and becomes the first message.
  insert into lost_found_claims (post_id, claimant_id, message, status, responded_at)
  values (p.id, auth.uid(), v_message, 'accepted', now());
  v_conversation := _lost_found_conversation(p.id, auth.uid(), p.author_id);
  insert into messages (conversation_id, sender_id, body)
  values (v_conversation, auth.uid(), left(v_message, 2000));
  perform notify_lost_found(p.author_id, 'lost_found_reply', 'Someone may have your item',
    v_name || ' replied to "' || p.title || '".', p.id, v_conversation);
  return v_conversation;
end $$;

-- The finder accepts or rejects a claim. Accepting opens a chat
-- (returned) so they can arrange the handover.
create or replace function public.respond_lost_found_claim(p_claim_id uuid, p_accept boolean)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  c lost_found_claims;
  p lost_found_posts;
  v_conversation uuid;
begin
  select * into c from lost_found_claims where id = p_claim_id for update;
  if not found then
    raise exception 'Claim not found.';
  end if;
  select * into p from lost_found_posts where id = c.post_id;
  if p.author_id <> auth.uid() then
    raise exception 'Claim not found.';
  end if;
  if p.status <> 'open' then
    raise exception 'This post is closed.';
  end if;
  if c.status <> 'pending' then
    raise exception 'This claim was already answered.';
  end if;

  update lost_found_claims
     set status = case when p_accept then 'accepted'::lost_found_claim_status
                       else 'rejected'::lost_found_claim_status end,
         responded_at = now()
   where id = c.id;

  if not p_accept then
    perform notify_lost_found(c.claimant_id, 'lost_found_claim_rejected', 'Claim not accepted',
      'The finder of "' || p.title || '" did not accept your claim.', p.id);
    return null;
  end if;

  v_conversation := _lost_found_conversation(p.id, c.claimant_id, p.author_id);
  perform notify_lost_found(c.claimant_id, 'lost_found_claim_accepted', 'Claim accepted',
    'Your claim for "' || p.title || '" was accepted. Chat to arrange the handover.',
    p.id, v_conversation);
  return v_conversation;
end $$;

-- Author: mark as returned ('resolved') or close it. Admin: remove it.
create or replace function public.set_lost_found_status(
  p_post_id uuid, p_status public.lost_found_status
) returns void language plpgsql security definer set search_path = public as $$
declare
  p lost_found_posts;
begin
  select * into p from lost_found_posts where id = p_post_id for update;
  if not found or (p.author_id <> auth.uid() and not is_admin()) then
    raise exception 'Post not found.';
  end if;
  if p_status = 'removed' then
    if not is_admin() then
      raise exception 'Only admins can remove posts.';
    end if;
    if p.author_id <> auth.uid() then
      perform notify_lost_found(p.author_id, 'lost_found_removed', 'Post removed',
        '"' || p.title || '" was removed by an admin.', p.id);
    end if;
  elsif p_status in ('resolved', 'closed') then
    if p.status <> 'open' then
      raise exception 'This post is already closed.';
    end if;
  else
    raise exception 'Closed posts cannot be reopened.';
  end if;

  update lost_found_posts set status = p_status, closed_at = now() where id = p.id;
  -- Claims still waiting are answered automatically.
  update lost_found_claims set status = 'rejected', responded_at = now()
   where post_id = p.id and status = 'pending';
end $$;

-- The author's own hidden detail (null for others).
create or replace function public.lost_found_secret(p_post_id uuid)
returns text language sql stable security definer set search_path = public as $$
  select s.detail from lost_found_secrets s
  join lost_found_posts p on p.id = s.post_id
  where s.post_id = p_post_id and (p.author_id = auth.uid() or is_admin())
$$;

-- ---------- Daily: close posts older than 30 days ----------
create or replace function public.close_old_lost_found_posts()
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_count integer := 0;
begin
  for r in
    update lost_found_posts set status = 'closed', closed_at = now()
     where status = 'open' and created_at < now() - interval '30 days'
    returning id, author_id, title
  loop
    update lost_found_claims set status = 'rejected', responded_at = now()
     where post_id = r.id and status = 'pending';
    perform notify_lost_found(r.author_id, 'lost_found_expired', 'Post closed',
      '"' || r.title || '" was closed after 30 days. Post again if you still need it.', r.id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end $$;
revoke execute on function public.close_old_lost_found_posts() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'borrowsafe-close-old-lost-found',
      '10 0 * * *',
      'select public.close_old_lost_found_posts()'
    );
  else
    raise notice 'pg_cron not available: old lost & found posts are not closed automatically.';
  end if;
end $$;

-- ============================================================
-- Chat list and chat header also cover Lost & Found chats.
-- (Return columns change, so the functions are recreated.)
-- ============================================================
drop function public.my_conversations();
create function public.my_conversations()
returns table (
  id uuid, item_id uuid, lost_found_post_id uuid, lost_found_image_path text,
  item_title text, item_image_path text,
  other_user_id uuid, other_user_name text, other_user_avatar text,
  last_message text, last_message_at timestamptz, unread_count integer
) language sql stable security definer set search_path = public as $$
  select
    c.id, c.item_id, c.lost_found_post_id, lf.image_path,
    coalesce(i.title, lf.title),
    case when i.id is not null then
      (select ii.storage_path from item_images ii where ii.item_id = i.id order by ii.position limit 1)
    end,
    p.id, p.full_name, p.avatar_url,
    c.last_message, coalesce(c.last_message_at, c.created_at),
    (select count(*)::int from messages m
      where m.conversation_id = c.id and m.sender_id <> auth.uid() and m.read_at is null)
  from conversations c
  left join items i on i.id = c.item_id
  left join lost_found_posts lf on lf.id = c.lost_found_post_id
  join profiles p on p.id = case when c.borrower_id = auth.uid() then c.lender_id else c.borrower_id end
  where auth.uid() in (c.borrower_id, c.lender_id)
  order by coalesce(c.last_message_at, c.created_at) desc
$$;

drop function public.conversation_details(uuid);
create function public.conversation_details(p_conversation_id uuid)
returns table (
  id uuid, item_id uuid, lost_found_post_id uuid, lost_found_image_path text,
  item_title text, item_image_path text,
  other_user_id uuid, other_user_name text, other_user_avatar text, other_user_verified boolean,
  i_am_lender boolean
) language sql stable security definer set search_path = public as $$
  select
    c.id, c.item_id, c.lost_found_post_id, lf.image_path,
    coalesce(i.title, lf.title),
    case when i.id is not null then
      (select ii.storage_path from item_images ii where ii.item_id = i.id order by ii.position limit 1)
    end,
    p.id, p.full_name, p.avatar_url, p.verification_status = 'verified',
    c.lender_id = auth.uid()
  from conversations c
  left join items i on i.id = c.item_id
  left join lost_found_posts lf on lf.id = c.lost_found_post_id
  join profiles p on p.id = case when c.borrower_id = auth.uid() then c.lender_id else c.borrower_id end
  where c.id = p_conversation_id and auth.uid() in (c.borrower_id, c.lender_id)
$$;
