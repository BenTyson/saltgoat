-- The free plan's five-summit limit was only checked in the app, so a direct
-- database call could skip it. This mirrors canLogSummit() in
-- src/lib/server/subscriptions.ts; keep the two in step.
--
-- If the limit is ever dropped, undo this file with:
--   DROP TRIGGER enforce_free_summit_limit ON public.user_summits;
--   DROP FUNCTION public.enforce_free_summit_limit();

CREATE OR REPLACE FUNCTION public.enforce_free_summit_limit()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  IF current_user NOT IN ('anon', 'authenticated') THEN
    RETURN NEW;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.user_subscriptions s
    WHERE s.user_id = NEW.user_id AND s.plan = 'pro' AND s.status IN ('active', 'trialing')
  ) THEN
    RETURN NEW;
  END IF;

  -- One insert at a time per person, so parallel requests can't slip past.
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.user_id::text, 0));

  IF (SELECT count(*) FROM public.user_summits s WHERE s.user_id = NEW.user_id) >= 5 THEN
    RAISE EXCEPTION 'Free plan summit limit reached'
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER enforce_free_summit_limit
  BEFORE INSERT ON public.user_summits
  FOR EACH ROW EXECUTE FUNCTION public.enforce_free_summit_limit();
