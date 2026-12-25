-- Access-rule checks. Each block acts as a person through the same roles the
-- public API uses. Any failure stops the run.
\set QUIET on
\pset format unaligned
\pset tuples_only on
\o /dev/null
set client_min_messages = notice;
create schema t;
grant usage on schema t to anon, authenticated, service_role;
create table t.failures(name text);
grant insert on t.failures to anon, authenticated, service_role;

-- Act as someone: a user id, or null for a signed-out visitor.
create function t.as_user(uid uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(uid::text, ''), false);
  perform set_config('role', case when uid is null then 'anon' else 'authenticated' end, false);
end $$;

create function t.ok(name text, passed boolean) returns void language plpgsql as $$
begin
  if passed then raise notice 'ok    %', name;
  else raise notice 'FAIL  %', name; insert into t.failures values (name); end if;
end $$;

-- Passes when the statement raises an error or touches no rows.
create function t.refused(name text, stmt text) returns void language plpgsql as $$
declare n bigint; refused boolean := false;
begin
  begin
    execute stmt; get diagnostics n = row_count;
    refused := n = 0;
    if not refused then raise exception 'undo' using errcode = 'P0099'; end if;
  exception when sqlstate 'P0099' then refused := false;
            when insufficient_privilege or check_violation then refused := true;
  end;
  perform t.ok('refused: ' || name, refused);
end $$;

-- Passes when the statement works and touches exactly n rows.
create function t.allowed(name text, stmt text, want bigint default 1) returns void language plpgsql as $$
declare n bigint;
begin
  begin
    execute stmt; get diagnostics n = row_count;
  exception when others then raise notice '      %', sqlerrm; n := -1; end;
  perform t.ok('allowed: ' || name, n = want);
end $$;

\set A '''aaaaaaaa-0000-0000-0000-000000000001'''
\set V '''bbbbbbbb-0000-0000-0000-000000000002'''
\set B '''bbbbbbbb-0000-0000-0000-000000000003'''
\set PRO '''bbbbbbbb-0000-0000-0000-000000000004'''
\set ADMIN '''c983d602-d0e0-4da6-be9d-f91a456bfdb0'''

-- ── Sign-up ──
insert into vault.decrypted_secrets(name, decrypted_secret) values ('signup_webhook_secret', 'test-value');
insert into auth.users(id, email, raw_user_meta_data) values
  (:A, 'alice.person@example.com', '{}'), (:V, 'v@example.com', '{"full_name":"Vee"}'),
  (:B, 'b@example.com', '{"name":"Bee"}'), (:PRO, 'pro@example.com', '{"name":"Pro"}'),
  (:ADMIN, 'admin@example.com', '{"name":"Admin"}');
select t.ok('new profile does not reveal the email address',
  (select display_name ~ '^Hiker [0-9A-F]{5}$' from profiles where id = :A));
select t.ok('a given name is kept', (select display_name = 'Vee' from profiles where id = :V));
select t.ok('sign-up webhook uses the Vault secret',
  (select count(*) = 5 and bool_and(headers->>'Authorization' = 'Bearer test-value') from net.sent));
delete from vault.decrypted_secrets;
insert into auth.users(id, email) values ('dddddddd-0000-0000-0000-000000000009', 'nosecret@example.com');
select t.ok('sign-up still works when the Vault secret is missing',
  (select count(*) = 1 from profiles where id = 'dddddddd-0000-0000-0000-000000000009'));
select t.ok('no secret is written in the function',
  (select prosrc !~ '[0-9a-f]{32}' from pg_proc where proname = 'notify_user_signup'));

-- ── Private profiles ──
update user_subscriptions set plan = 'pro' where user_id = :PRO;
update profiles set is_public = false where id = :V;
insert into user_summits(id, user_id, peak_id, date_summited, notes)
  select '11111111-0000-0000-0000-000000000001', :V, id, '2026-07-01', 'private note' from peaks limit 1;
insert into user_summits(id, user_id, peak_id, date_summited, notes)
  select '11111111-0000-0000-0000-000000000002', :B, id, '2026-07-01', 'public note' from peaks limit 1;
insert into summit_comments(summit_id, user_id, body) values ('11111111-0000-0000-0000-000000000001', :V, 'hi');
insert into summit_reactions(summit_id, user_id) values ('11111111-0000-0000-0000-000000000001', :V);
insert into user_achievements(user_id, achievement_id) values (:V, 'first_summit'), (:A, 'seen_me');

select t.as_user(null);
select t.ok('visitor cannot read a private person''s summits', not exists (select 1 from user_summits where user_id = :V));
select t.ok('visitor can read a public person''s summits', exists (select 1 from user_summits where user_id = :B));
select t.ok('visitor cannot read a private person''s achievements', not exists (select 1 from user_achievements where user_id = :V));
select t.ok('visitor cannot read comments on a private summit', not exists (select 1 from summit_comments));
select t.ok('visitor cannot read reactions on a private summit', not exists (select 1 from summit_reactions));
reset role; select t.as_user(:V);
select t.ok('a private person still sees their own summits', exists (select 1 from user_summits where user_id = :V));
reset role; select t.as_user(:ADMIN);
select t.ok('admin still sees private summits', exists (select 1 from user_summits where user_id = :V));
reset role; select t.as_user(:A);
select t.allowed('comment on a public summit', format($$insert into summit_comments(summit_id,user_id,body) values ('11111111-0000-0000-0000-000000000002',%L,'nice')$$, :A));
select t.allowed('react to a public summit', format($$insert into summit_reactions(summit_id,user_id) values ('11111111-0000-0000-0000-000000000002',%L)$$, :A));
select t.refused('comment on a private summit', format($$insert into summit_comments(summit_id,user_id,body) values ('11111111-0000-0000-0000-000000000001',%L,'nice')$$, :A));

-- ── Summit limit ──
select t.allowed('free user logs five summits', format($$insert into user_summits(user_id,peak_id,date_summited) select %L,id,'2026-07-02' from peaks limit 5$$, :A), 5);
select t.refused('free user logs a sixth summit', format($$insert into user_summits(user_id,peak_id,date_summited) select %L,id,'2026-07-03' from peaks limit 1$$, :A));
select t.allowed('edit own summit', format($$update user_summits set notes='x' where user_id=%L$$, :A), 5);
select t.refused('hand a summit to someone else', format($$update user_summits set user_id=%L where user_id=%L$$, :B, :A));
select t.refused('make yourself Pro', format($$update user_subscriptions set plan='pro' where user_id=%L$$, :A));
reset role; select t.as_user(:B);
select t.refused('free user inserts many at once', format($$insert into user_summits(user_id,peak_id,date_summited) select %L,id,'2026-07-02' from peaks$$, :B));
reset role; select t.as_user(:PRO);
select t.allowed('Pro user logs seven summits', format($$insert into user_summits(user_id,peak_id,date_summited) select %L,id,'2026-07-02' from peaks limit 7$$, :PRO), 7);

-- ── Achievements ──
reset role; select t.as_user(:A);
select t.refused('award yourself an achievement', format($$insert into user_achievements(user_id,achievement_id) values (%L,'all_58')$$, :A));
select t.refused('rewrite an achievement', format($$update user_achievements set achievement_id='all_58' where user_id=%L$$, :A));
select t.allowed('mark own achievement as seen', format($$update user_achievements set notified=true where user_id=%L and notified=false$$, :A));
reset role; set role service_role;
select t.allowed('server awards an achievement', format($$insert into public.user_achievements(user_id,achievement_id) values (%L,'x')$$, :A));
reset role;

-- ── Photos ──
insert into storage.objects(bucket_id, name, owner_id) values
  ('peak-images', 'p1/victim.jpg', :V), ('peak-images', 'p1/mine.jpg', :A), ('gpx-traces', :V || '/r/x.gpx', :V);
insert into peak_images(id, peak_id, storage_path, uploaded_by)
  select '22222222-0000-0000-0000-000000000001', id, 'p1/victim.jpg', :V from peaks limit 1;
select t.as_user(:A);
select t.refused('delete someone else''s stored photo', $$delete from storage.objects where name='p1/victim.jpg'$$);
select t.allowed('delete own stored photo', $$delete from storage.objects where name='p1/mine.jpg'$$);
select t.refused('add a photo as someone else', format($$insert into peak_images(peak_id,storage_path,uploaded_by) select id,'x',%L from peaks limit 1$$, :V));
select t.allowed('add own photo', format($$insert into peak_images(peak_id,storage_path,uploaded_by,flag_count) select id,'p1/mine.jpg',%L,-99 from peaks limit 1$$, :A));
select t.ok('a new photo cannot set its own report count', (select flag_count = 0 from peak_images where uploaded_by = :A));
select t.allowed('edit own caption', format($$update peak_images set caption='c', display_order=3 where uploaded_by=%L$$, :A));
reset role; update peak_images set status = 'removed' where uploaded_by = :A; select t.as_user(:A);
select t.refused('restore own removed photo', format($$update peak_images set status='approved' where uploaded_by=%L$$, :A));
select t.allowed('report a photo', format($$insert into content_flags(content_type,content_id,reported_by,reason) values ('photo','22222222-0000-0000-0000-000000000001',%L,'spam')$$, :A));
reset role; select t.as_user(:B);
select t.allowed('second report', format($$insert into content_flags(content_type,content_id,reported_by,reason) values ('photo','22222222-0000-0000-0000-000000000001',%L,'spam')$$, :B));
select t.ok('two reports leave the photo up', exists (select 1 from peak_images where id = '22222222-0000-0000-0000-000000000001'));
reset role; select t.as_user(:PRO);
select t.allowed('third report', format($$insert into content_flags(content_type,content_id,reported_by,reason) values ('photo','22222222-0000-0000-0000-000000000001',%L,'spam')$$, :PRO));
select t.ok('three reports hide the photo', not exists (select 1 from peak_images where id = '22222222-0000-0000-0000-000000000001'));
reset role; select t.as_user(:ADMIN);
select t.allowed('admin approves the photo again', $$update peak_images set status='approved', flag_count=0 where id='22222222-0000-0000-0000-000000000001'$$);
select t.allowed('admin deletes a stored photo', $$delete from storage.objects where name='p1/victim.jpg'$$);
reset role;

-- ── Trail lines ──
insert into route_traces(id, route_id, uploaded_by, trail_geometry, storage_path, point_count)
  select '33333333-0000-0000-0000-000000000001', id, :V, '{}', 'p', 2 from routes limit 1;
select t.as_user(null);
select t.refused('visitor votes', format($$select toggle_trace_vote('33333333-0000-0000-0000-000000000001',%L)$$, :V));
reset role; select t.as_user(:A);
select t.refused('vote as someone else', format($$select toggle_trace_vote('33333333-0000-0000-0000-000000000001',%L)$$, :V));
select t.ok('vote on', toggle_trace_vote('33333333-0000-0000-0000-000000000001', :A));
select t.ok('vote is counted', (select vote_count = 1 from route_traces));
select t.refused('delete the vote row behind the counter', $$delete from route_trace_votes$$);
select t.ok('vote off', not toggle_trace_vote('33333333-0000-0000-0000-000000000001', :A));
select t.ok('vote is uncounted', (select vote_count = 0 from route_traces));
select t.refused('upload a line with votes', format($$insert into route_traces(route_id,uploaded_by,trail_geometry,storage_path,point_count,vote_count) select id,%L,'{}','p',2,500 from routes limit 1$$, :A));
select t.allowed('upload a line', format($$insert into route_traces(route_id,uploaded_by,trail_geometry,storage_path,point_count) select id,%L,'{}','p',2 from routes limit 1$$, :A));
select t.refused('upload a file into someone else''s folder', format($$insert into storage.objects(bucket_id,name) values ('gpx-traces', %L || '/r/y.gpx')$$, :V));
select t.allowed('upload a file into own folder', format($$insert into storage.objects(bucket_id,name) values ('gpx-traces', %L || '/r/y.gpx')$$, :A));

-- ── Forum ──
select t.allowed('start a topic', format($$insert into forum_topics(id,slug,title,body,category_id,author_id,is_pinned,view_count,created_at) select '44444444-0000-0000-0000-000000000001','s','Marmots stole lunch','They took the sandwich',id,%L,true,99999,'2099-01-01' from forum_categories where slug='general'$$, :A));
select t.ok('a new topic cannot pin itself or fake its numbers',
  (select not is_pinned and view_count = 0 and created_at <= now() from forum_topics));
select t.refused('pin own topic', $$update forum_topics set is_pinned=true$$);
select t.refused('fake own view count', $$update forum_topics set view_count=5$$);
select t.ok('unedited topic is not marked edited', (select updated_at = created_at from forum_topics));
reset role; select t.as_user(:B);
select t.allowed('someone else replies', format($$insert into forum_replies(id,topic_id,author_id,body) values ('55555555-0000-0000-0000-000000000001','44444444-0000-0000-0000-000000000001',%L,'marmots always do')$$, :B));
select t.allowed('someone else views', format($$insert into forum_topic_views(topic_id,user_id) values ('44444444-0000-0000-0000-000000000001',%L)$$, :B));
select t.allowed('someone else reacts', format($$insert into forum_reactions(reactable_type,reactable_id,user_id,reaction_type) values ('topic','44444444-0000-0000-0000-000000000001',%L,'like')$$, :B));
select t.ok('replies, views and reactions are counted',
  (select reply_count = 1 and view_count = 1 and reaction_count = 1 and last_reply_by = :B from forum_topics));
select t.ok('counting does not mark the topic as edited', (select updated_at = created_at from forum_topics));
select t.ok('category count is kept', (select topic_count = 1 from forum_categories where slug = 'general'));
select t.refused('edit someone else''s topic', $$update forum_topics set title='hacked title'$$);
select t.refused('mention from someone else''s topic', format($$insert into forum_mentions(post_type,post_id,mentioned_user_id) values ('topic','44444444-0000-0000-0000-000000000001',%L)$$, :V));
select t.allowed('mention from own reply', format($$insert into forum_mentions(post_type,post_id,mentioned_user_id) values ('reply','55555555-0000-0000-0000-000000000001',%L)$$, :V));
reset role; select t.as_user(:A);
select t.allowed('edit own topic', $$update forum_topics set title='Marmots stole dinner'$$);
reset role; select t.as_user(null);
select t.ok('visitor can search the forum', (select count(*) = 2 from search_forum('marmots')));
select t.ok('search finds the edited title', (select count(*) = 1 from search_forum('dinner')));
reset role; select t.as_user(:ADMIN);
select t.allowed('admin pins a topic', $$update forum_topics set is_pinned=true$$);
select t.allowed('admin moves a topic', $$update forum_topics set category_id=(select id from forum_categories where slug='gear')$$);
select t.allowed('admin deletes a topic', $$delete from forum_topics$$);
reset role;
select t.ok('category counts follow a move and a delete', (select sum(topic_count) = 0 from forum_categories));

-- ── Every table and function ──
select t.ok('every public table has row level security',
  not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity));
select t.ok('every SECURITY DEFINER function pins its search path',
  not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosecdef and proconfig is null));

do $$ declare n int; begin
  select count(*) into n from t.failures;
  if n > 0 then raise exception '% access-rule check(s) failed', n; end if;
  raise notice 'All access-rule checks passed.';
end $$;
