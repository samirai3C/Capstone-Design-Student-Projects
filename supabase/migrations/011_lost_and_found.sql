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
