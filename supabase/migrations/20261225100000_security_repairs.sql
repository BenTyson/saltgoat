-- ============================================================================
-- Security repairs
--
-- Every signed-in user can talk to the database directly with the public anon
-- key and their own token, so the rules here have to hold without any help
-- from the web app. supabase/tests/run.sh proves each one.
--
-- How the guard triggers tell people from code: PostgREST runs a person's
-- request as `anon` or `authenticated`. Counter triggers below are SECURITY
-- DEFINER, so their writes run as the function owner and pass the guards. The
-- service role passes too.
-- ============================================================================

-- ─── Helpers ──────────────────────────────────────────────────────────────

-- Same UUID as ADMIN_USER_ID in src/lib/server/admin.ts.
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT COALESCE(auth.uid() = 'c983d602-d0e0-4da6-be9d-f91a456bfdb0'::uuid, false);
$$;

-- True when a row change comes straight from a person who is not the admin.
-- Must stay SECURITY INVOKER: it depends on current_user.
CREATE OR REPLACE FUNCTION public.is_untrusted_writer()
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT current_user IN ('anon', 'authenticated') AND NOT public.is_admin();
$$;

-- ─── Private profiles: hide their summits and what hangs off them ─────────
-- Subqueries on profiles and user_summits run under those tables' own RLS.

DROP POLICY IF EXISTS "Summits are publicly viewable" ON public.user_summits;
CREATE POLICY "Summits are viewable based on profile privacy"
  ON public.user_summits FOR SELECT
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT public.is_admin())
    OR user_id IN (SELECT p.id FROM public.profiles p WHERE p.is_public)
  );

DROP POLICY IF EXISTS "Achievements are publicly viewable" ON public.user_achievements;
CREATE POLICY "Achievements are viewable based on profile privacy"
  ON public.user_achievements FOR SELECT
  USING (
    user_id = (SELECT auth.uid())
    OR (SELECT public.is_admin())
    OR user_id IN (SELECT p.id FROM public.profiles p WHERE p.is_public)
  );

DROP POLICY IF EXISTS "summit_reactions_select" ON public.summit_reactions;
CREATE POLICY "summit_reactions_select" ON public.summit_reactions
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.user_summits s WHERE s.id = summit_id)
  );

DROP POLICY IF EXISTS "summit_reactions_insert" ON public.summit_reactions;
CREATE POLICY "summit_reactions_insert" ON public.summit_reactions
  FOR INSERT WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.user_summits s WHERE s.id = summit_id)
  );

DROP POLICY IF EXISTS "summit_comments_select" ON public.summit_comments;
CREATE POLICY "summit_comments_select" ON public.summit_comments
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.user_summits s WHERE s.id = summit_id)
  );

DROP POLICY IF EXISTS "summit_comments_insert" ON public.summit_comments;
CREATE POLICY "summit_comments_insert" ON public.summit_comments
  FOR INSERT WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.user_summits s WHERE s.id = summit_id)
  );

-- ─── Achievements: awarded by the server only ─────────────────────────────
-- checkAndAwardAchievements() writes with the service role. People may only
-- mark their own as seen.

DROP POLICY IF EXISTS "Users can insert own achievements" ON public.user_achievements;
REVOKE INSERT, UPDATE ON public.user_achievements FROM anon, authenticated;
GRANT UPDATE (notified) ON public.user_achievements TO authenticated;

-- ─── Photos ───────────────────────────────────────────────────────────────

-- The old rule let any signed-in user delete any file in the bucket. Storage
-- records who uploaded each file in owner_id. Files are stored by peak, not
-- by user, so the path can't be used.
DROP POLICY IF EXISTS "Users can delete own peak images" ON storage.objects;
CREATE POLICY "Users can delete own peak images"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'peak-images'
    AND (
      owner_id = (SELECT auth.uid()::text)
      OR (SELECT public.is_admin())
    )
  );

DROP POLICY IF EXISTS "Authenticated users can insert images" ON public.peak_images;
CREATE POLICY "Users can insert own images"
  ON public.peak_images FOR INSERT
  WITH CHECK (uploaded_by = auth.uid());

CREATE OR REPLACE FUNCTION public.guard_peak_image()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NOT public.is_untrusted_writer() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.status := 'approved';
    NEW.flag_count := 0;
    NEW.created_at := now();
    RETURN NEW;
  END IF;

  IF (NEW.uploaded_by, NEW.peak_id, NEW.storage_path, NEW.status, NEW.flag_count, NEW.created_at)
     IS DISTINCT FROM
     (OLD.uploaded_by, OLD.peak_id, OLD.storage_path, OLD.status, OLD.flag_count, OLD.created_at)
  THEN
    RAISE EXCEPTION 'Only a moderator can change these photo fields'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER guard_peak_image
  BEFORE INSERT OR UPDATE ON public.peak_images
  FOR EACH ROW EXECUTE FUNCTION public.guard_peak_image();

-- Reports: hide a photo once three different people report it. The app used to
-- do this with the reporter's own token, which could never update someone
-- else's photo, so nothing was ever hidden.
DROP POLICY IF EXISTS "Authenticated users can create flags" ON public.content_flags;
CREATE POLICY "Authenticated users can create flags"
  ON public.content_flags FOR INSERT
  WITH CHECK (
    auth.uid() = reported_by
    AND status = 'pending'
    AND reviewed_by IS NULL
  );

CREATE OR REPLACE FUNCTION public.handle_photo_flag()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_count integer;
BEGIN
  -- Lock the photo first so simultaneous reports are counted one at a time.
  PERFORM 1 FROM public.peak_images WHERE id = NEW.content_id FOR UPDATE;

  SELECT count(*) INTO v_count
  FROM public.content_flags
  WHERE content_type = 'photo' AND content_id = NEW.content_id AND status = 'pending';

  UPDATE public.peak_images
  SET flag_count = v_count,
      status = CASE WHEN v_count >= 3 AND status = 'approved' THEN 'flagged' ELSE status END
  WHERE id = NEW.content_id;

  RETURN NULL;
END;
$$;

CREATE TRIGGER handle_photo_flag
  AFTER INSERT ON public.content_flags
  FOR EACH ROW WHEN (NEW.content_type = 'photo')
  EXECUTE FUNCTION public.handle_photo_flag();

-- ─── Trail lines ──────────────────────────────────────────────────────────

DROP POLICY IF EXISTS "route_traces_insert" ON public.route_traces;
CREATE POLICY "route_traces_insert" ON public.route_traces
  FOR INSERT WITH CHECK (auth.uid() = uploaded_by AND COALESCE(vote_count, 0) = 0);

DROP POLICY IF EXISTS "route_traces_delete" ON public.route_traces;
CREATE POLICY "route_traces_delete" ON public.route_traces
  FOR DELETE USING (auth.uid() = uploaded_by OR (SELECT public.is_admin()));

-- Votes go through toggle_trace_vote() only, so the count can't drift.
DROP POLICY IF EXISTS "route_trace_votes_insert" ON public.route_trace_votes;
DROP POLICY IF EXISTS "route_trace_votes_delete" ON public.route_trace_votes;

DROP POLICY IF EXISTS "gpx_traces_auth_upload" ON storage.objects;
CREATE POLICY "gpx_traces_auth_upload" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'gpx-traces'
    AND auth.uid()::text = (storage.foldername(name))[1]
  );

DROP POLICY IF EXISTS "gpx_traces_owner_delete" ON storage.objects;
CREATE POLICY "gpx_traces_owner_delete" ON storage.objects
  FOR DELETE USING (
    bucket_id = 'gpx-traces'
    AND (
      auth.uid()::text = (storage.foldername(name))[1]
      OR (SELECT public.is_admin())
    )
  );

-- Same signature as before; p_user_id must now be the caller.
CREATE OR REPLACE FUNCTION public.toggle_trace_vote(p_trace_id UUID, p_user_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_voted BOOLEAN;
BEGIN
  IF auth.uid() IS NULL OR p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'You can only vote as yourself'
      USING ERRCODE = 'insufficient_privilege';
  END IF;

  PERFORM 1 FROM public.route_traces WHERE id = p_trace_id FOR UPDATE;

  DELETE FROM public.route_trace_votes
  WHERE trace_id = p_trace_id AND user_id = p_user_id;
  v_voted := NOT FOUND;

  IF v_voted THEN
    INSERT INTO public.route_trace_votes (trace_id, user_id)
    VALUES (p_trace_id, p_user_id);
  END IF;

  UPDATE public.route_traces
  SET vote_count = (SELECT count(*) FROM public.route_trace_votes WHERE trace_id = p_trace_id)
  WHERE id = p_trace_id;

  RETURN v_voted;
END;
$$;

REVOKE ALL ON FUNCTION public.toggle_trace_vote(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toggle_trace_vote(UUID, UUID) TO authenticated;

-- ─── Forum ────────────────────────────────────────────────────────────────

-- Runs before the search-vector triggers (alphabetical order), so clearing
-- search_vector here still leaves the correct one in place.
CREATE OR REPLACE FUNCTION public.guard_forum_topic()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NOT public.is_untrusted_writer() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.is_pinned := false;
    NEW.is_locked := false;
    NEW.reply_count := 0;
    NEW.view_count := 0;
    NEW.reaction_count := 0;
    NEW.last_reply_by := NULL;
    NEW.search_vector := NULL;
    NEW.created_at := now();
    NEW.updated_at := now();
    NEW.last_reply_at := now();
    RETURN NEW;
  END IF;

  IF (NEW.id, NEW.author_id, NEW.category_id, NEW.is_pinned, NEW.is_locked, NEW.reply_count,
      NEW.view_count, NEW.reaction_count, NEW.last_reply_at, NEW.last_reply_by,
      NEW.search_vector, NEW.created_at)
     IS DISTINCT FROM
     (OLD.id, OLD.author_id, OLD.category_id, OLD.is_pinned, OLD.is_locked, OLD.reply_count,
      OLD.view_count, OLD.reaction_count, OLD.last_reply_at, OLD.last_reply_by,
      OLD.search_vector, OLD.created_at)
  THEN
    RAISE EXCEPTION 'Only a moderator can change these topic fields'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER aa_guard_forum_topic
  BEFORE INSERT OR UPDATE ON public.forum_topics
  FOR EACH ROW EXECUTE FUNCTION public.guard_forum_topic();

CREATE OR REPLACE FUNCTION public.guard_forum_reply()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF NOT public.is_untrusted_writer() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.reaction_count := 0;
    NEW.search_vector := NULL;
    NEW.created_at := now();
    NEW.updated_at := now();
    RETURN NEW;
  END IF;

  IF (NEW.id, NEW.author_id, NEW.topic_id, NEW.reply_to_id, NEW.reaction_count,
      NEW.search_vector, NEW.created_at)
     IS DISTINCT FROM
     (OLD.id, OLD.author_id, OLD.topic_id, OLD.reply_to_id, OLD.reaction_count,
      OLD.search_vector, OLD.created_at)
  THEN
    RAISE EXCEPTION 'Only the text of a reply can be changed'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER aa_guard_forum_reply
  BEFORE INSERT OR UPDATE ON public.forum_replies
  FOR EACH ROW EXECUTE FUNCTION public.guard_forum_reply();

-- The counters ran with the token of whoever replied, reacted or viewed, and
-- RLS lets only the author update a topic. So other people's replies, views
-- and reactions were never counted. Run them as the owner instead.
ALTER FUNCTION public.handle_forum_reply_change() SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION public.handle_forum_topic_count_change() SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION public.handle_forum_topic_move() SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION public.handle_forum_reaction_change() SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION public.handle_forum_topic_view() SECURITY DEFINER SET search_path = public, pg_temp;

-- updated_at drives the "edited" label, so only a text edit may move it.
DROP TRIGGER IF EXISTS forum_topics_updated_at ON public.forum_topics;
CREATE TRIGGER forum_topics_updated_at
  BEFORE UPDATE OF title, body ON public.forum_topics
  FOR EACH ROW EXECUTE FUNCTION public.update_forum_updated_at();

DROP TRIGGER IF EXISTS forum_replies_updated_at ON public.forum_replies;
CREATE TRIGGER forum_replies_updated_at
  BEFORE UPDATE OF body ON public.forum_replies
  FOR EACH ROW EXECUTE FUNCTION public.update_forum_updated_at();

-- Recount once, now that the counters work.
UPDATE public.forum_topics t SET
  reply_count = (SELECT count(*) FROM public.forum_replies r WHERE r.topic_id = t.id),
  view_count = (SELECT count(*) FROM public.forum_topic_views v WHERE v.topic_id = t.id),
  reaction_count = (SELECT count(*) FROM public.forum_reactions x
                    WHERE x.reactable_type = 'topic' AND x.reactable_id = t.id),
  last_reply_at = COALESCE(
    (SELECT max(r.created_at) FROM public.forum_replies r WHERE r.topic_id = t.id), t.created_at),
  last_reply_by = (SELECT r.author_id FROM public.forum_replies r
                   WHERE r.topic_id = t.id ORDER BY r.created_at DESC LIMIT 1);
UPDATE public.forum_replies r SET
  reaction_count = (SELECT count(*) FROM public.forum_reactions x
                    WHERE x.reactable_type = 'reply' AND x.reactable_id = r.id);
UPDATE public.forum_categories c SET
  topic_count = (SELECT count(*) FROM public.forum_topics t WHERE t.category_id = c.id);

-- A mention must come from the person who wrote the post it is in.
DROP POLICY IF EXISTS "forum_mentions_insert" ON public.forum_mentions;
CREATE POLICY "forum_mentions_insert" ON public.forum_mentions
  FOR INSERT WITH CHECK (
    CASE post_type
      WHEN 'topic' THEN EXISTS (
        SELECT 1 FROM public.forum_topics t WHERE t.id = post_id AND t.author_id = auth.uid())
      WHEN 'reply' THEN EXISTS (
        SELECT 1 FROM public.forum_replies r WHERE r.id = post_id AND r.author_id = auth.uid())
      ELSE false
    END
  );

-- Runs with the searcher's own rights now, so a private author's name stays
-- hidden while their posts can still be found.
CREATE OR REPLACE FUNCTION public.search_forum(
  search_query TEXT,
  category_filter UUID DEFAULT NULL,
  result_limit INT DEFAULT 20,
  result_offset INT DEFAULT 0
)
RETURNS TABLE (
  result_type TEXT,
  id UUID,
  topic_id UUID,
  topic_title TEXT,
  topic_slug TEXT,
  category_slug TEXT,
  title TEXT,
  body TEXT,
  author_display_name TEXT,
  author_avatar_url TEXT,
  rank REAL,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  WITH q AS (
    SELECT websearch_to_tsquery('pg_catalog.english', search_query) AS tsq
  ),
  hits AS (
    SELECT 'topic'::text AS result_type, t.id, t.id AS topic_id, t.title AS topic_title,
           t.slug AS topic_slug, c.slug AS category_slug, t.title, left(t.body, 200) AS body,
           p.display_name, p.avatar_url, ts_rank(t.search_vector, q.tsq) AS rank, t.created_at
    FROM q
    JOIN public.forum_topics t ON t.search_vector @@ q.tsq
    JOIN public.forum_categories c ON c.id = t.category_id
    LEFT JOIN public.profiles p ON p.id = t.author_id
    WHERE category_filter IS NULL OR t.category_id = category_filter
    UNION ALL
    SELECT 'reply'::text, r.id, r.topic_id, t.title,
           t.slug, c.slug, NULL::text, left(r.body, 200),
           p.display_name, p.avatar_url, ts_rank(r.search_vector, q.tsq), r.created_at
    FROM q
    JOIN public.forum_replies r ON r.search_vector @@ q.tsq
    JOIN public.forum_topics t ON t.id = r.topic_id
    JOIN public.forum_categories c ON c.id = t.category_id
    LEFT JOIN public.profiles p ON p.id = r.author_id
    WHERE category_filter IS NULL OR t.category_id = category_filter
  )
  SELECT * FROM hits
  ORDER BY hits.rank DESC, hits.created_at DESC
  LIMIT LEAST(GREATEST(result_limit, 0), 50)
  OFFSET GREATEST(result_offset, 0);
$$;

-- ─── Admin moderation ─────────────────────────────────────────────────────
-- The admin pages use the admin's own token. Without these rules their
-- pin, lock, move and delete buttons changed nothing and showed no error.

CREATE POLICY "Admin can update topics" ON public.forum_topics
  FOR UPDATE USING ((SELECT public.is_admin()));
CREATE POLICY "Admin can delete topics" ON public.forum_topics
  FOR DELETE USING ((SELECT public.is_admin()));
CREATE POLICY "Admin can delete replies" ON public.forum_replies
  FOR DELETE USING ((SELECT public.is_admin()));
CREATE POLICY "Admin can delete reviews" ON public.user_reviews
  FOR DELETE USING ((SELECT public.is_admin()));
CREATE POLICY "Admin can delete trail reports" ON public.trail_reports
  FOR DELETE USING ((SELECT public.is_admin()));

-- ─── Sign-up ──────────────────────────────────────────────────────────────
-- Profiles are public by default, and the fallback name was the first half of
-- the person's email address.

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  INSERT INTO public.profiles (id, display_name, avatar_url)
  VALUES (
    NEW.id,
    COALESCE(
      NULLIF(btrim(NEW.raw_user_meta_data->>'full_name'), ''),
      NULLIF(btrim(NEW.raw_user_meta_data->>'name'), ''),
      'Hiker ' || upper(left(replace(gen_random_uuid()::text, '-', ''), 5))
    ),
    NEW.raw_user_meta_data->>'avatar_url'
  );
  RETURN NEW;
END;
$function$;
