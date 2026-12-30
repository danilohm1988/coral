-- La persona titular de Decoración y ambientación puede consultar únicamente
-- los nombres y días de cumpleaños de miembros activos de su organización.
CREATE OR REPLACE FUNCTION public.coral_decoracion_cumpleanos_mes(
  p_organizacion_id uuid,
  p_mes integer
)
RETURNS TABLE (
  miembro_id uuid,
  nombre text,
  dia smallint
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_mes IS NULL OR p_mes < 1 OR p_mes > 12 THEN
    RAISE EXCEPTION 'El mes indicado no es válido.' USING ERRCODE = '22023';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.organizacion_miembros m
    JOIN public.organizacion_cargos_directiva c
      ON c.organizacion_id = m.organizacion_id
     AND c.asignado_miembro_id = m.id
    WHERE m.organizacion_id = p_organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
      AND translate(lower(btrim(c.nombre)), 'áéíóúü', 'aeiouu') =
          'encargado de decoracion y ambientacion'
  ) THEN
    RAISE EXCEPTION 'Solo la persona titular de Decoración y ambientación puede consultar esta lista.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    m.id,
    COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Miembro de la organización')::text,
    extract(day FROM p.fecha_nacimiento)::smallint
  FROM public.organizacion_miembros m
  JOIN public.perfiles_miembros p ON p.usuario_id = m.usuario_id
  WHERE m.organizacion_id = p_organizacion_id
    AND m.estado = 'activo'
    AND extract(month FROM p.fecha_nacimiento)::integer = p_mes
  ORDER BY extract(day FROM p.fecha_nacimiento), p.nombre_completo;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_decoracion_cumpleanos_mes(uuid, integer)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_decoracion_cumpleanos_mes(uuid, integer)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
