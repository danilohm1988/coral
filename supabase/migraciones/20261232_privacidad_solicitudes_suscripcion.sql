-- Las solicitudes de compra son privadas para quien las envió.
-- La verificación de pago debe correr por un proceso de servidor de confianza.

ALTER TABLE public.solicitudes_suscripcion ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.solicitudes_suscripcion FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.solicitudes_suscripcion TO authenticated;

DO $$
DECLARE
  v_policy record;
BEGIN
  -- Retirar políticas anteriores que permitían al dueño global leer solicitudes ajenas.
  FOR v_policy IN
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'solicitudes_suscripcion'
  LOOP
    EXECUTE format(
      'DROP POLICY %I ON public.solicitudes_suscripcion',
      v_policy.policyname
    );
  END LOOP;

END;
$$;

CREATE POLICY solicitudes_suscripcion_leer_propia
ON public.solicitudes_suscripcion FOR SELECT TO authenticated
USING (usuario_id = (SELECT auth.uid()));

CREATE POLICY solicitudes_suscripcion_crear_propia
ON public.solicitudes_suscripcion FOR INSERT TO authenticated
WITH CHECK (usuario_id = (SELECT auth.uid()));

DO $$
DECLARE
  v_funcion regprocedure;
BEGIN
  -- El cliente autenticado no puede aprobar ni consultar solicitudes ajenas
  -- llamando directamente a la función histórica de aprobación.
  FOR v_funcion IN
    SELECT p.oid::regprocedure
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'aprobar_solicitud_suscripcion'
  LOOP
    EXECUTE format(
      'REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      v_funcion
    );
    EXECUTE format(
      'GRANT EXECUTE ON FUNCTION %s TO service_role',
      v_funcion
    );
  END LOOP;
END;
$$;
