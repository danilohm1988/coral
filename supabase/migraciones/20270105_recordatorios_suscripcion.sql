-- Avisos visibles en Coral para el usuario que adquirió la suscripción.
-- Solo lee sus propias organizaciones creadas y sus fechas de vencimiento.
CREATE OR REPLACE FUNCTION public.coral_mis_suscripciones_por_vencer()
RETURNS TABLE (
  organizacion_id uuid,
  organizacion_nombre text,
  periodo_hasta timestamptz,
  dias_restantes integer
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT
    o.id,
    o.nombre::text,
    s.periodo_hasta,
    GREATEST(
      1,
      CEIL(EXTRACT(EPOCH FROM (s.periodo_hasta - now())) / 86400)::integer
    )
  FROM public.organizaciones o
  JOIN public.suscripciones s ON s.organizacion_id = o.id
  WHERE o.creada_por = (SELECT auth.uid())
    AND s.estado = 'activa'
    AND s.periodo_hasta > now()
    AND s.periodo_hasta <= now() + interval '7 days'
    AND CEIL(EXTRACT(EPOCH FROM (s.periodo_hasta - now())) / 86400)::integer
      IN (1, 7)
  ORDER BY s.periodo_hasta ASC;
$function$;

REVOKE ALL ON FUNCTION public.coral_mis_suscripciones_por_vencer()
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_mis_suscripciones_por_vencer()
  TO authenticated;
