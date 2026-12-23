CREATE OR REPLACE FUNCTION public.coral_mis_afinidades()
RETURNS TABLE (
  organizacion_nombre text,
  afinidad_codigo text,
  puntuacion numeric,
  nivel_confianza text,
  explicacion text,
  afinidad_asignada text,
  es_asignada boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;

  RETURN QUERY
  WITH evaluacion_reciente AS (
    SELECT e.id, e.organizacion_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id = e.organizacion_miembro_id
     AND m.organizacion_id = e.organizacion_id
    WHERE m.usuario_id = (SELECT auth.uid())
      AND e.estado = 'completada'
    ORDER BY e.completada_en DESC NULLS LAST
    LIMIT 1
  ), sugerencia AS (
    SELECT r.afinidad_codigo
    FROM public.cuestionario_resultados r
    JOIN evaluacion_reciente e ON e.id = r.evaluacion_id
    ORDER BY r.puntuacion DESC, r.afinidad_codigo
    LIMIT 1
  )
  SELECT org.nombre::text,
         r.afinidad_codigo,
         r.puntuacion,
         r.nivel_confianza,
         r.explicacion,
         COALESCE(manual.afinidad_codigo, sugerencia.afinidad_codigo),
         r.afinidad_codigo = COALESCE(manual.afinidad_codigo, sugerencia.afinidad_codigo)
  FROM evaluacion_reciente e
  JOIN public.organizaciones org ON org.id = e.organizacion_id
  JOIN public.cuestionario_resultados r ON r.evaluacion_id = e.id
  CROSS JOIN sugerencia
  LEFT JOIN public.cuestionario_asignaciones_manual manual
    ON manual.evaluacion_id = e.id
  ORDER BY r.puntuacion DESC, r.afinidad_codigo;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_mis_afinidades() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_mis_afinidades() TO authenticated;
