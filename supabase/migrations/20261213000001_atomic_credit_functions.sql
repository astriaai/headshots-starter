-- Atomic credit changes, so concurrent requests cannot race on the balance.
-- Previously the app read the balance, then wrote back a computed value, so
-- e.g. several simultaneous /astria/train-model calls with 1 credit could each
-- pass the check and train a model.
--
-- Both functions take a per-user transaction lock, so all changes to one
-- user's balance run one after another. Only the service role may call them.

-- Takes 1 credit from the user if they have one.
-- Returns the id of the credits row charged, or NULL if the user has no credit.
CREATE OR REPLACE FUNCTION "public"."consume_credit"("p_user_id" "uuid")
RETURNS bigint
LANGUAGE "plpgsql"
SET "search_path" = ''
AS $$
DECLARE
  v_id bigint;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user_id::text, 0));

  UPDATE public.credits
  SET credits = credits - 1
  WHERE id = (
    SELECT c.id FROM public.credits c
    WHERE c.user_id = p_user_id AND c.credits >= 1
    ORDER BY c.id
    LIMIT 1
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

-- Adds p_amount credits to the user (a purchase or a refund), creating their
-- credits row if they have none. Returns the new balance.
CREATE OR REPLACE FUNCTION "public"."add_credits"("p_user_id" "uuid", "p_amount" integer)
RETURNS integer
LANGUAGE "plpgsql"
SET "search_path" = ''
AS $$
DECLARE
  v_balance integer;
BEGIN
  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'add_credits: amount must be positive, got %', p_amount;
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user_id::text, 0));

  UPDATE public.credits
  SET credits = credits + p_amount
  WHERE id = (
    SELECT c.id FROM public.credits c
    WHERE c.user_id = p_user_id
    ORDER BY c.id
    LIMIT 1
  )
  RETURNING credits INTO v_balance;

  IF NOT FOUND THEN
    INSERT INTO public.credits (user_id, credits)
    VALUES (p_user_id, p_amount)
    RETURNING credits INTO v_balance;
  END IF;

  RETURN v_balance;
END;
$$;

ALTER FUNCTION "public"."consume_credit"("uuid") OWNER TO "postgres";
ALTER FUNCTION "public"."add_credits"("uuid", integer) OWNER TO "postgres";

REVOKE ALL ON FUNCTION "public"."consume_credit"("uuid") FROM PUBLIC, "anon", "authenticated";
REVOKE ALL ON FUNCTION "public"."add_credits"("uuid", integer) FROM PUBLIC, "anon", "authenticated";
GRANT EXECUTE ON FUNCTION "public"."consume_credit"("uuid") TO "service_role";
GRANT EXECUTE ON FUNCTION "public"."add_credits"("uuid", integer) TO "service_role";
