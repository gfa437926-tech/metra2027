-- Local PostgreSQL station catalogue review transaction.
-- Replaces the Supabase RPC without relying on PostgREST roles or private schema helpers.
DO $guard$
BEGIN
  IF current_database() <> 'metra_local' THEN
    RAISE EXCEPTION 'refusing_station_catalogue_review_outside_metra_local';
  END IF;
END
$guard$;

CREATE OR REPLACE FUNCTION public.decide_station_catalogue_review(
  p_station_id uuid,
  p_expected_status text,
  p_actor_user_id uuid,
  p_decision text,
  p_reason text,
  p_occurred_at timestamptz
)
RETURNS TABLE(result_status text, resulting_status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
DECLARE
  v_current_status text;
  v_authority_id uuid;
  v_now timestamptz := COALESCE(p_occurred_at, clock_timestamp());
  v_before jsonb;
  v_after jsonb;
BEGIN
  IF p_station_id IS NULL OR p_actor_user_id IS NULL
     OR p_expected_status IS DISTINCT FROM 'pending'
     OR p_decision IS NULL
     OR p_decision NOT IN ('approved','rejected','changes_requested')
     OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 5 AND 2000
     OR p_reason <> btrim(p_reason)
     OR p_reason ~ '[[:cntrl:]]'
     OR p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'invalid_station_review_request' USING ERRCODE='22023';
  END IF;

  SELECT station.approval_status, station.owner_authority_id
    INTO v_current_status, v_authority_id
    FROM public.station_catalogue station
    JOIN public.meteorological_authorities authority
      ON authority.id=station.owner_authority_id
     AND authority.country_id=station.country_id
    JOIN public.countries country ON country.id=station.country_id
   WHERE station.id=p_station_id
     AND station.is_demo=false
     AND authority.is_active=true
     AND country.is_active=true
   FOR UPDATE OF station;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'station_not_found_or_unavailable' USING ERRCODE='P0002';
  END IF;

  IF v_current_status <> p_expected_status THEN
    RAISE EXCEPTION 'station_review_state_conflict' USING ERRCODE='40001';
  END IF;

  IF public.metra_user_has_station_owner_authority_permission(
       p_actor_user_id, p_station_id, 'stations.catalogue.review'
     ) IS NOT TRUE THEN
    RAISE EXCEPTION 'station_review_authorization_denied' USING ERRCODE='42501';
  END IF;

  v_before := jsonb_build_object(
    'approval_status', v_current_status,
    'owner_authority_id', v_authority_id
  );
  v_after := jsonb_build_object(
    'approval_status', p_decision,
    'owner_authority_id', v_authority_id
  );

  UPDATE public.station_catalogue
     SET approval_status=p_decision,
         updated_at=v_now
   WHERE id=p_station_id
     AND approval_status=p_expected_status;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'station_review_state_conflict' USING ERRCODE='40001';
  END IF;

  INSERT INTO public.station_audit_log(
    entity_type, entity_id, action, actor_id, reason,
    before_data, after_data, occurred_at
  ) VALUES (
    'station', p_station_id, 'catalogue_review_' || p_decision,
    p_actor_user_id, p_reason, v_before, v_after, v_now
  );

  RETURN QUERY SELECT 'committed'::text, p_decision;
END
$function$;

REVOKE ALL ON FUNCTION public.decide_station_catalogue_review(
  uuid,text,uuid,text,text,timestamptz
) FROM PUBLIC;
DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='metra_local_api') THEN
    GRANT EXECUTE ON FUNCTION public.decide_station_catalogue_review(
      uuid,text,uuid,text,text,timestamptz
    ) TO metra_local_api;
  END IF;
END
$grant$;
