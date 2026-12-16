-- Standalone METRA identity persistence.
-- This file defines storage only; it does not provision an administrator or enable login.
DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_local_identity_schema_outside_metra_local';
  END IF;
END
$guard$;

CREATE TABLE IF NOT EXISTS public.metra_auth_credentials (
  user_id uuid PRIMARY KEY,
  normalized_email text NOT NULL UNIQUE
    CHECK (
      length(normalized_email) BETWEEN 3 AND 254
      AND normalized_email = lower(btrim(normalized_email))
      AND normalized_email ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
    ),
  password_hash text NOT NULL
    CHECK (
      length(password_hash) BETWEEN 80 AND 512
      AND password_hash ~ '^pbkdf2-sha256\$[0-9]{6,9}\$[A-Za-z0-9+/]+={0,2}\$[A-Za-z0-9+/]+={0,2}$'
    ),
  is_enabled boolean NOT NULL DEFAULT true,
  failed_login_count integer NOT NULL DEFAULT 0
    CHECK (failed_login_count BETWEEN 0 AND 1000),
  lockout_until timestamptz,
  last_login_at timestamptz,
  password_changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE IF NOT EXISTS public.metra_auth_sessions (
  session_id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES public.metra_auth_credentials(user_id) ON DELETE CASCADE,
  refresh_token_hash bytea NOT NULL UNIQUE
    CHECK (octet_length(refresh_token_hash) = 32),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  replaced_by_session_id uuid REFERENCES public.metra_auth_sessions(session_id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  last_used_at timestamptz,
  CHECK (expires_at > created_at),
  CHECK (replaced_by_session_id IS NULL OR revoked_at IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS metra_auth_sessions_user_active_idx
  ON public.metra_auth_sessions(user_id, expires_at DESC)
  WHERE revoked_at IS NULL;
CREATE INDEX IF NOT EXISTS metra_auth_sessions_expiry_idx
  ON public.metra_auth_sessions(expires_at)
  WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS public.metra_auth_audit_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid,
  session_id uuid,
  event_code text NOT NULL CHECK (event_code IN (
    'login_succeeded','login_failed','login_locked',
    'refresh_succeeded','refresh_rejected','logout_succeeded',
    'credential_disabled','password_changed'
  )),
  occurred_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb
    CHECK (jsonb_typeof(metadata) = 'object')
);
CREATE INDEX IF NOT EXISTS metra_auth_audit_user_time_idx
  ON public.metra_auth_audit_events(user_id, occurred_at DESC, id DESC);

CREATE OR REPLACE FUNCTION public.reject_metra_auth_audit_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public
AS $function$
BEGIN
  RAISE EXCEPTION 'metra_auth_audit_is_append_only' USING ERRCODE='42501';
END
$function$;

DROP TRIGGER IF EXISTS metra_auth_audit_no_update ON public.metra_auth_audit_events;
CREATE TRIGGER metra_auth_audit_no_update
  BEFORE UPDATE OR DELETE ON public.metra_auth_audit_events
  FOR EACH ROW EXECUTE FUNCTION public.reject_metra_auth_audit_mutation();

REVOKE ALL ON public.metra_auth_credentials FROM PUBLIC;
REVOKE ALL ON public.metra_auth_sessions FROM PUBLIC;
REVOKE ALL ON public.metra_auth_audit_events FROM PUBLIC;
REVOKE ALL ON FUNCTION public.reject_metra_auth_audit_mutation() FROM PUBLIC;

DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='metra_local_api') THEN
    EXECUTE 'GRANT SELECT, INSERT, UPDATE ON public.metra_auth_credentials TO metra_local_api';
    EXECUTE 'GRANT SELECT, INSERT, UPDATE ON public.metra_auth_sessions TO metra_local_api';
    EXECUTE 'GRANT INSERT, SELECT ON public.metra_auth_audit_events TO metra_local_api';
    EXECUTE 'GRANT USAGE, SELECT ON SEQUENCE public.metra_auth_audit_events_id_seq TO metra_local_api';
  END IF;
END
$grant$;

COMMENT ON TABLE public.metra_auth_credentials IS
  'METRA-owned login credentials. Passwords are PBKDF2-SHA256 hashes; never store plaintext.';
COMMENT ON TABLE public.metra_auth_sessions IS
  'Rotating refresh sessions. Only SHA-256 digests of opaque refresh tokens are stored.';
COMMENT ON TABLE public.metra_auth_audit_events IS
  'Append-only security events for local METRA authentication.';
