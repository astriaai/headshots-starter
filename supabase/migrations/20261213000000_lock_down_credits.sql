-- Credits must only be written by the server with the service role key
-- (Stripe webhook and /astria/train-model), which bypasses RLS.
-- Previously an authenticated user could insert or update their own credits
-- row directly through the Supabase REST API and grant themselves credits.

DROP POLICY IF EXISTS "Enable update for authenticated users" ON "public"."credits";
DROP POLICY IF EXISTS "Enable insert for authenticated users only" ON "public"."credits";

REVOKE ALL ON TABLE "public"."credits" FROM "anon";
REVOKE INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER ON TABLE "public"."credits" FROM "authenticated";
GRANT SELECT ON TABLE "public"."credits" TO "authenticated";

REVOKE ALL ON SEQUENCE "public"."credits_id_seq" FROM "anon", "authenticated";
