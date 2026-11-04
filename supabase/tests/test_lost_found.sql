-- ============================================================
-- Lost & Found database tests (migration 011).
-- Uses its own users and rolls everything back, so it does not
-- affect other test files.
-- ============================================================
\set ON_ERROR_STOP 1
begin;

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

-- Finder (F), owner (O), third student (T), unverified (U), other university (X).
insert into public.universities (id, name, email_domain)
values ('00000000-0000-4000-a000-0000000000f2', 'Other Test University', 'other.test')
on conflict (id) do nothing;

insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, email_confirmed_at)
select '00000000-0000-0000-0000-000000000000', v.id::uuid, 'authenticated', 'authenticated', v.email,
       jsonb_build_object('full_name', v.name, 'university_id', v.uni), now()
from (values
  ('00000000-0000-4000-b000-0000000001f1', 'finder@lf.test', 'Fin Finder', '00000000-0000-4000-a000-000000000001'),
  ('00000000-0000-4000-b000-0000000001f2', 'owner@lf.test', 'Olive Owner', '00000000-0000-4000-a000-000000000001'),
  ('00000000-0000-4000-b000-0000000001f3', 'third@lf.test', 'Theo Third', '00000000-0000-4000-a000-000000000001'),
  ('00000000-0000-4000-b000-0000000001f4', 'unver@lf.test', 'Uma Unverified', '00000000-0000-4000-a000-000000000001'),
  ('00000000-0000-4000-b000-0000000001f5', 'x@other.test', 'Xavi Other', '00000000-0000-4000-a000-0000000000f2')
) as v(id, email, name, uni);
update profiles set verification_status = 'verified'
 where id in ('00000000-0000-4000-b000-0000000001f1', '00000000-0000-4000-b000-0000000001f2',
              '00000000-0000-4000-b000-0000000001f3', '00000000-0000-4000-b000-0000000001f5');

\set F '''00000000-0000-4000-b000-0000000001f1'''
\set O '''00000000-0000-4000-b000-0000000001f2'''
\set T '''00000000-0000-4000-b000-0000000001f3'''
\set U '''00000000-0000-4000-b000-0000000001f4'''
\set X '''00000000-0000-4000-b000-0000000001f5'''
\set ADMIN '''00000000-0000-4000-b000-0000000000ad'''

-- ------------------------------------------------------------
\echo 'LF 1: only verified students post; dates and photo folder are checked'
select pg_temp.act_as(:U);
select pg_temp.expect_error($$select create_lost_found_post('lost', 'keys', 'My keys', '', 'Library', kst_today())$$,
  'verify your student status');
select pg_temp.act_as(:F);
select pg_temp.expect_error($$select create_lost_found_post('lost', 'keys', 'My keys', '', 'Library', kst_today() + 1)$$,
  'cannot be in the future');
select pg_temp.expect_error($$select create_lost_found_post('found', 'keys', 'Keys', '', 'Library', kst_today(), 'someone-else/x.jpg')$$,
  'invalid photo');
select pg_temp.expect_error($$select create_lost_found_post('lost', 'keys', 'My keys', '', 'Library', kst_today(), null, 'red tag')$$,
  'only found items');
select pg_temp.expect_error($$insert into lost_found_posts (author_id, university_id, kind, category, title, location, happened_on)
  values (auth.uid(), my_university_id(), 'lost', 'keys', 'Direct insert', 'Gym', kst_today())$$, 'permission denied');
select pg_temp.expect_error($$select create_lost_found_post('lost', 'spaceship', 'My ship', '', 'Library', kst_today())$$,
  'check constraint');

-- Finder posts a found wallet with a hidden detail.
select create_lost_found_post('found', 'wallet', 'Brown leather wallet', 'Found near the 2nd floor printers',
  'Main library', kst_today() - 1,
  '00000000-0000-4000-b000-0000000001f1/wallet.jpg', 'Has a cat sticker inside') as wallet \gset
-- Owner posts a lost umbrella.
select pg_temp.act_as(:O);
select create_lost_found_post('lost', 'other', 'Blue umbrella', 'Folding, with a white handle',
  'Student union', kst_today()) as umbrella \gset

-- ------------------------------------------------------------
\echo 'LF 2: same university sees open posts; hidden detail stays hidden'
select pg_temp.act_as(:T);
do $$ begin
  assert (select count(*) from lost_found_posts where title in ('Brown leather wallet', 'Blue umbrella')) = 2,
    'third student should see both open posts';
  assert (select count(*) from lost_found_secrets) = 0, 'secrets must be hidden from others';
  assert public.lost_found_secret((select id from lost_found_posts where title = 'Brown leather wallet')) is null,
    'lost_found_secret must return null for others';
end $$;
select pg_temp.act_as(:X);
do $$ begin
  assert (select count(*) from lost_found_posts where title = 'Brown leather wallet') = 0,
    'other university must not see the post';
end $$;
select pg_temp.expect_error(format($$select respond_to_lost_found(%L, 'It is mine for sure')$$, :'wallet'),
  'post not found');
select pg_temp.act_as(:F);
do $$ begin
  assert public.lost_found_secret((select id from lost_found_posts where title = 'Brown leather wallet'))
    = 'Has a cat sticker inside', 'author must read own secret';
end $$;

-- ------------------------------------------------------------
\echo 'LF 3: claims on a found post wait for the finder'
select pg_temp.expect_error(format($$select respond_to_lost_found(%L, 'my own wallet')$$, :'wallet'),
  'your own post');
select pg_temp.act_as(:O);
select pg_temp.expect_error(format($$select respond_to_lost_found(%L, 'hi')$$, :'wallet'), 'at least 5');
select respond_to_lost_found(:'wallet', 'It is mine, there is a cat sticker inside') is null as no_chat_yet \gset
select pg_temp.expect_error(format($$select respond_to_lost_found(%L, 'mine again please')$$, :'wallet'),
  'already claimed');
select pg_temp.act_as(:T);
select respond_to_lost_found(:'wallet', 'I think that wallet is mine');
do $$ begin
  assert (select count(*) from lost_found_claims) = 1, 'claimant sees only own claim';
  assert (select count(*) from conversations where lost_found_post_id is not null) = 0, 'no chat before acceptance';
end $$;
select pg_temp.act_as(:F);
do $$ begin
  assert (select count(*) from lost_found_claims c join lost_found_posts p on p.id = c.post_id
          where p.title = 'Brown leather wallet' and c.status = 'pending') = 2, 'finder sees both claims';
  assert (select count(*) from notifications where type = 'lost_found_claim') = 2, 'finder notified twice';
end $$;

-- ------------------------------------------------------------
\echo 'LF 4: only the finder answers claims; accepting opens a chat'
select id as owner_claim from lost_found_claims where claimant_id = :O \gset
select id as third_claim from lost_found_claims where claimant_id = :T \gset
select pg_temp.act_as(:O);
select pg_temp.expect_error(format($$select respond_lost_found_claim(%L, true)$$, :'owner_claim'), 'claim not found');
select pg_temp.act_as(:F);
select respond_lost_found_claim(:'third_claim', false) is null as rejected \gset
select respond_lost_found_claim(:'owner_claim', true) as wallet_chat \gset
select pg_temp.expect_error(format($$select respond_lost_found_claim(%L, false)$$, :'owner_claim'), 'already answered');
select pg_temp.act_as(:O);
do $$ begin
  assert (select count(*) from notifications where type = 'lost_found_claim_accepted') = 1, 'owner told accepted';
  assert (select item_title from my_conversations() where lost_found_post_id is not null) = 'Brown leather wallet',
    'chat list shows the post title';
  assert (select lost_found_image_path from my_conversations() where lost_found_post_id is not null)
    = '00000000-0000-4000-b000-0000000001f1/wallet.jpg', 'chat list shows the post photo';
end $$;
insert into messages (conversation_id, sender_id, body) values (:'wallet_chat', :O, 'Can we meet at the library?');
select pg_temp.act_as(:T);
do $$ begin
  assert (select count(*) from notifications where type = 'lost_found_claim_rejected') = 1, 'third told rejected';
  assert (select count(*) from my_conversations() where lost_found_post_id is not null) = 0, 'no chat for rejected';
end $$;
select pg_temp.expect_error(format($$insert into messages (conversation_id, sender_id, body) values (%L, auth.uid(), 'let me in')$$,
  :'wallet_chat'), 'row-level security');

-- ------------------------------------------------------------
\echo 'LF 5: replying to a lost post opens a chat with the message'
select pg_temp.act_as(:F);
select respond_to_lost_found(:'umbrella', 'I saw a blue umbrella at the union desk') as umbrella_chat \gset
select pg_temp.act_as(:O);
do $$ begin
  assert (select last_message from my_conversations() where item_title = 'Blue umbrella')
    = 'I saw a blue umbrella at the union desk', 'reply became the first message';
  assert (select count(*) from notifications where type = 'lost_found_reply') = 1, 'owner notified of reply';
  assert (select i_am_lender from conversation_details(
    (select id from my_conversations() where item_title = 'Blue umbrella'))), 'author is the lender side';
end $$;

-- ------------------------------------------------------------
\echo 'LF 6: author resolves; closed posts take no claims; claimants still see them'
select pg_temp.act_as(:T);
select pg_temp.expect_error(format($$select set_lost_found_status(%L, 'resolved')$$, :'wallet'), 'post not found');
select pg_temp.act_as(:F);
select set_lost_found_status(:'wallet', 'resolved');
select pg_temp.expect_error(format($$select set_lost_found_status(%L, 'open')$$, :'wallet'), 'cannot be reopened');
select pg_temp.expect_error(format($$select set_lost_found_status(%L, 'removed')$$, :'wallet'), 'only admins');
select pg_temp.act_as(:O);
do $$ begin
  assert (select status from lost_found_posts where title = 'Brown leather wallet') = 'resolved',
    'claimant still sees the resolved post';
end $$;
select pg_temp.act_as(:T);
do $$ begin
  assert (select count(*) from lost_found_posts where title = 'Brown leather wallet') = 1,
    'rejected claimant still sees the post (own claim)';
end $$;
select pg_temp.act_as(null);
insert into auth.users (instance_id, id, aud, role, email, raw_user_meta_data, email_confirmed_at)
values ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-b000-0000000001f6',
        'authenticated', 'authenticated', 'late@lf.test',
        '{"full_name":"Lee Late","university_id":"00000000-0000-4000-a000-000000000001"}', now());
update profiles set verification_status = 'verified' where id = '00000000-0000-4000-b000-0000000001f6';
select pg_temp.act_as('00000000-0000-4000-b000-0000000001f6');
do $$ begin
  assert (select count(*) from lost_found_posts where title = 'Brown leather wallet') = 0,
    'resolved posts leave the public list';
end $$;
select pg_temp.expect_error(format($$select respond_to_lost_found(%L, 'is it still there?')$$, :'wallet'),
  'this post is closed');

-- ------------------------------------------------------------
\echo 'LF 7: admin removes a post and the author is told'
select pg_temp.act_as(:ADMIN);
select set_lost_found_status(:'umbrella', 'removed');
select pg_temp.act_as(:O);
do $$ begin
  assert (select count(*) from notifications where type = 'lost_found_removed') = 1, 'author told about removal';
end $$;

-- ------------------------------------------------------------
\echo 'LF 8: posts older than 30 days close automatically, once'
select pg_temp.act_as(:T);
select create_lost_found_post('lost', 'id_card', 'Student ID card', '', 'Gym', kst_today()) as old_post \gset
select pg_temp.act_as(null);
update lost_found_posts set created_at = now() - interval '31 days' where id = :'old_post';
do $$ begin
  assert public.close_old_lost_found_posts() = 1, 'first run closes one post';
  assert public.close_old_lost_found_posts() = 0, 'second run closes nothing';
  assert (select status from lost_found_posts where title = 'Student ID card') = 'closed', 'old post closed';
end $$;
select pg_temp.act_as(:T);
select pg_temp.expect_error($$select close_old_lost_found_posts()$$, 'permission denied');
do $$ begin
  assert (select count(*) from notifications where type = 'lost_found_expired') = 1, 'author told about expiry';
end $$;

select pg_temp.act_as(null);
rollback;
\echo 'All Lost & Found database tests passed.'
