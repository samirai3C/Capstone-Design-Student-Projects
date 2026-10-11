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
