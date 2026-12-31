-- En comisiones de culto, incluir automáticamente miembros cuya afinidad
-- principal del cuestionario corresponde a Redes Sociales. El titular puede
-- complementar esa lista con cualquier otro miembro activo desde la aplicación.
BEGIN;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_sugerencias_afinidad(
  p_organizacion_id uuid
) RETURNS TABLE (
  miembro_id uuid,
  nombre text,
  puntuacion numeric
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH codigo_area AS (
    SELECT COALESCE(
      (SELECT c.afinidad_codigo
       FROM public.organizacion_cargos_directiva c
       WHERE c.organizacion_id=p_organizacion_id
         AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
         AND c.afinidad_codigo IS NOT NULL
       LIMIT 1),
      (SELECT a.codigo
       FROM public.cuestionario_areas_servicio a
       WHERE a.organizacion_id=p_organizacion_id AND a.activo
         AND translate(lower(btrim(a.nombre)),'áéíóúü','aeiouu')='redes sociales'
       LIMIT 1),
      'ADM'
    ) AS codigo
  ), evaluacion_reciente AS (
    SELECT DISTINCT ON (e.organizacion_miembro_id)
      e.id, e.organizacion_miembro_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id
     AND m.organizacion_id=e.organizacion_id
     AND m.estado='activo'
    WHERE e.organizacion_id=p_organizacion_id AND e.estado='completada'
    ORDER BY e.organizacion_miembro_id, e.completada_en DESC NULLS LAST, e.id DESC
  ), resultados AS (
    SELECT er.organizacion_miembro_id, r.puntuacion
    FROM evaluacion_reciente er
    CROSS JOIN codigo_area ca
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=er.id AND r.afinidad_codigo=ca.codigo
    WHERE r.puntuacion > 0
      AND r.puntuacion >= ALL (
        SELECT rr.puntuacion
        FROM public.cuestionario_resultados rr
        WHERE rr.evaluacion_id=er.id
      )
  )
  SELECT m.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),
    r.puntuacion
  FROM resultados r
  JOIN public.organizacion_miembros m
    ON m.id=r.organizacion_miembro_id AND m.organizacion_id=p_organizacion_id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE public.coral_redes_sociales_es_equipo(p_organizacion_id)
  ORDER BY r.puntuacion DESC, pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
