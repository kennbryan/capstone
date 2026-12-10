-- REVIEW REQUIRED. Not applied by app startup or tests.
-- Append-only companion consent records in the chatbot schema.
-- Prerequisite: backend/migrations/202611040001_checkins.sql is applied.
-- Do not edit this migration after it is applied; add a subsequent migration instead.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
SELECT pg_catalog.pg_advisory_xact_lock(20261210, 1);

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_namespace WHERE nspname = 'chatbot')
     OR pg_catalog.to_regclass('chatbot._backend_migrations') IS NULL THEN
    RAISE EXCEPTION 'chatbot schema is missing; apply 202611040001_checkins first';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM chatbot._backend_migrations WHERE version = '202611040001_checkins'
  ) THEN
    RAISE EXCEPTION 'ledger 202611040001_checkins not found';
  END IF;
  IF EXISTS (
    SELECT 1 FROM chatbot._backend_migrations WHERE version = '202612100001_consents'
  ) THEN
    RAISE EXCEPTION 'migration 202612100001_consents is already applied';
  END IF;
  IF pg_catalog.to_regclass('chatbot.consents') IS NOT NULL THEN
    RAISE EXCEPTION 'chatbot.consents already exists; reconcile before applying';
  END IF;
END;
$$;

CREATE TABLE chatbot.consents (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  version integer NOT NULL CHECK (version >= 1),
  granted_scopes text[] NOT NULL CHECK (
    pg_catalog.array_length(granted_scopes, 1) >= 1
    AND granted_scopes @> ARRAY['processData']::text[]
    AND granted_scopes <@ ARRAY['processData', 'personalizeWithReport']::text[]
  ),
  granted_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);

CREATE INDEX ix_consents_user_granted_at
  ON chatbot.consents (user_id, granted_at, created_at);

REVOKE ALL ON chatbot.consents FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON chatbot.consents TO authenticated;
GRANT INSERT (user_id, version, granted_scopes, granted_at) ON chatbot.consents TO authenticated;
ALTER TABLE chatbot.consents ENABLE ROW LEVEL SECURITY;

CREATE POLICY consents_read_own_active_participant ON chatbot.consents
  FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1 FROM public.users p WHERE p.id = (SELECT auth.uid())
        AND p.is_active = true AND p.role::text = 'PARTICIPANT'
    )
  );

CREATE POLICY consents_insert_own_active_participant ON chatbot.consents
  FOR INSERT TO authenticated
  WITH CHECK (
    user_id = (SELECT auth.uid())
    AND EXISTS (
      SELECT 1 FROM public.users p WHERE p.id = (SELECT auth.uid())
        AND p.is_active = true AND p.role::text = 'PARTICIPANT'
    )
  );

COMMENT ON TABLE chatbot.consents IS
  'Append-only consent audit log for MSU Well-being companion app.';

INSERT INTO chatbot._backend_migrations(version) VALUES ('202612100001_consents');
NOTIFY pgrst, 'reload schema';
COMMIT;
