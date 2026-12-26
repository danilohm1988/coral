-- Elimina Cocina del catálogo de áreas y evita que vuelva a aparecer
-- en los resultados de afinidad de evaluaciones futuras.
BEGIN;

-- Si alguna persona tenía Cocina como asignación manual, quita esa asignación
-- antes de eliminar su resultado asociado.
DELETE FROM public.cuestionario_asignaciones_manual
WHERE afinidad_codigo = 'CUI';

DELETE FROM public.cuestionario_resultados
WHERE afinidad_codigo = 'CUI';

UPDATE public.cuestionario_areas_servicio
SET activo = false
WHERE codigo = 'CUI';

CREATE OR REPLACE FUNCTION public.coral_calcular_afinidades_cuestionario(
  p_evaluacion_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_eval public.cuestionario_evaluaciones%ROWTYPE;
  v_org uuid;
  v_codigo text;
  v_nombre text;
  v_area record;
  v_total numeric;
  v_maximo numeric;
  v_dias_factor numeric;
  v_horas_factor numeric;
  v_madurez_factor numeric;
BEGIN
  SELECT e.* INTO v_eval
  FROM public.cuestionario_evaluaciones e
  WHERE e.id = p_evaluacion_id AND e.estado = 'completada';
  IF NOT FOUND THEN RETURN; END IF;
  v_org := v_eval.organizacion_id;

  SELECT COALESCE(0.80 + LEAST(sum((o.puntuaciones->>'__DIA')::numeric), 4) * 0.05, 0.80)
    INTO v_dias_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

  SELECT COALESCE(max((o.puntuaciones->>'__DISPONIBILIDAD')::numeric), 0.70)
    INTO v_horas_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

  SELECT COALESCE(avg((o.puntuaciones->>'__MADUREZ')::numeric), 0.80)
    INTO v_madurez_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id
    AND p.version_id = v_eval.version_id
    AND o.puntuaciones ? '__MADUREZ';

  DELETE FROM public.cuestionario_resultados
  WHERE evaluacion_id = p_evaluacion_id;

  FOR v_area IN
    SELECT a.codigo, a.nombre
    FROM public.cuestionario_areas_servicio a
    WHERE a.organizacion_id = v_org AND a.activo
    UNION ALL
    SELECT x.codigo, x.nombre
    FROM (VALUES
      ('ALB', 'Coro y música'),
      ('EVA', 'Evangelismo'),
      ('LOG', 'Logística'),
      ('ENS', 'Enseñanza y discipulado'),
      ('ADM', 'Multimedia y redes')
    ) AS x(codigo, nombre)
    WHERE v_org IS NULL
      AND NOT EXISTS (
        SELECT 1
        FROM public.cuestionario_areas_servicio a
        WHERE a.codigo = x.codigo AND a.activo
      )
  LOOP
    v_codigo := v_area.codigo;
    v_nombre := v_area.nombre;

    SELECT COALESCE(sum(COALESCE(NULLIF(o.puntuaciones->>v_codigo, '')::numeric, 0)), 0)
      INTO v_total
    FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
    JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
    WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

    SELECT COALESCE(sum(x.max_puntos), 0)
      INTO v_maximo
    FROM (
      SELECT p.id,
        CASE WHEN p.tipo = 'seleccion_multiple'
          THEN sum(GREATEST(COALESCE(NULLIF(o.puntuaciones->>v_codigo, '')::numeric, 0), 0))
          ELSE max(GREATEST(COALESCE(NULLIF(o.puntuaciones->>v_codigo, '')::numeric, 0), 0))
        END AS max_puntos
      FROM public.cuestionario_preguntas p
      JOIN public.cuestionario_opciones o ON o.pregunta_id = p.id AND o.activa
      WHERE p.version_id = v_eval.version_id
      GROUP BY p.id, p.tipo
    ) x;

    INSERT INTO public.cuestionario_resultados
      (evaluacion_id, afinidad_codigo, puntuacion, nivel_confianza, explicacion)
    VALUES (
      p_evaluacion_id,
      v_codigo,
      CASE WHEN v_maximo > 0
        THEN round(LEAST(100, v_total / v_maximo * 100 * v_dias_factor * v_horas_factor * v_madurez_factor), 2)
        ELSE 0
      END,
      CASE
        WHEN v_maximo > 0 AND v_total >= v_maximo * 0.65
          AND v_dias_factor * v_horas_factor >= 0.75 AND v_madurez_factor >= 0.85 THEN 'alta'
        WHEN v_maximo > 0 AND v_total >= v_maximo * 0.30 THEN 'media'
        ELSE 'baja'
      END,
      'Tus respuestas muestran afinidad con ' || v_nombre ||
        '. La puntuación considera las respuestas vinculadas a esta área y tu disponibilidad.'
    );
  END LOOP;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) TO service_role;

NOTIFY pgrst, 'reload schema';
COMMIT;
