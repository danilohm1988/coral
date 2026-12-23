-- Coral: cálculo de afinidades y explicación para la versión 2.
-- Usa interés/dones como señal principal y modula el porcentaje con disponibilidad y madurez.
-- El grupo real se decidirá al crear actividades; aquí se guarda una sugerencia para el joven y el líder.

ALTER TABLE public.cuestionario_resultados
  ADD COLUMN IF NOT EXISTS explicacion text;

CREATE OR REPLACE FUNCTION public.coral_calcular_afinidades_cuestionario(p_evaluacion_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_version_num integer;
  v_dias integer;
  v_horas_factor numeric;
  v_disponibilidad_factor numeric;
  v_madurez_factor numeric;
BEGIN
  SELECT v.numero_version INTO v_version_num
  FROM public.cuestionario_evaluaciones e
  JOIN public.cuestionario_versiones v ON v.id = e.version_id
  WHERE e.id = p_evaluacion_id AND e.estado = 'completada';

  IF v_version_num IS DISTINCT FROM 2 THEN
    RETURN;
  END IF;

  SELECT count(*) INTO v_dias
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.numero = 1;

  SELECT CASE max(o.orden)
    WHEN 1 THEN 0.55 WHEN 2 THEN 0.70 WHEN 3 THEN 0.85 WHEN 4 THEN 1.00
    ELSE 0.70 END
  INTO v_horas_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.numero = 15;

  v_disponibilidad_factor := COALESCE(v_horas_factor, 0.70)
    * (0.80 + LEAST(COALESCE(v_dias, 0), 4) * 0.05);

  SELECT (
    (CASE max(o.orden) FILTER (WHERE p.numero = 46)
      WHEN 1 THEN 0.70 WHEN 2 THEN 0.75 WHEN 3 THEN 0.80 WHEN 4 THEN 0.90 WHEN 5 THEN 1.00 ELSE 0.80 END)
    + (CASE max(o.orden) FILTER (WHERE p.numero = 49)
      WHEN 1 THEN 1.00 WHEN 2 THEN 0.90 WHEN 3 THEN 0.75 ELSE 0.85 END)
    + (CASE max(o.orden) FILTER (WHERE p.numero = 59)
      WHEN 1 THEN 1.00 WHEN 2 THEN 0.90 WHEN 3 THEN 0.75 ELSE 0.85 END)
  ) / 3.0
  INTO v_madurez_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  LEFT JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.numero IN (46,49,59);

  DELETE FROM public.cuestionario_resultados
  WHERE evaluacion_id = p_evaluacion_id;

  WITH respuestas AS (
    SELECT p.numero, o.orden
    FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
    LEFT JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
    WHERE r.evaluacion_id = p_evaluacion_id
  ), puntos AS (
    SELECT 'ALB'::text AS codigo,
      COALESCE(sum(CASE
        WHEN numero = 16 THEN CASE orden WHEN 1 THEN 4 WHEN 2 THEN 3 WHEN 3 THEN 1 ELSE 0 END
        WHEN numero = 17 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 2 WHEN 3 THEN 1 ELSE 0 END
        WHEN numero = 18 THEN CASE WHEN orden BETWEEN 1 AND 5 THEN 3 ELSE 1 END
        WHEN numero = 19 THEN COALESCE(orden,0)
        WHEN numero = 29 AND orden IN (1,2) THEN 5
        ELSE 0 END),0)::numeric AS total, 19::numeric AS maximo,
      'Tus respuestas sobre canto, instrumentos y música muestran afinidad con el coro.'::text AS explicacion
      FROM respuestas
    UNION ALL
    SELECT 'EVA',
      COALESCE(sum(CASE
        WHEN numero = 20 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 2 WHEN 4 THEN 1 ELSE 0 END
        WHEN numero = 26 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 2 ELSE 0 END
        WHEN numero = 29 AND orden = 3 THEN 5 ELSE 0 END),0)::numeric,
      11::numeric,
      'Tus respuestas sobre hablar en público y compartir tu fe muestran afinidad con Evangelismo.'
      FROM respuestas
    UNION ALL
    SELECT 'LOG',
      COALESCE(sum(CASE
        WHEN numero = 24 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 27 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 29 AND orden = 4 THEN 5
        WHEN numero = 29 AND orden = 7 THEN 2 ELSE 0 END),0)::numeric,
      11::numeric,
      'Tus respuestas sobre recibir personas y organizar actividades muestran afinidad con Logística.'
      FROM respuestas
    UNION ALL
    SELECT 'ENS',
      COALESCE(sum(CASE
        WHEN numero = 20 THEN CASE orden WHEN 1 THEN 1 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 21 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 25 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 29 AND orden IN (5,8) THEN 5 ELSE 0 END),0)::numeric,
      12::numeric,
      'Tus respuestas sobre enseñar, acompañar y orar muestran afinidad con Cultos Familiares.'
      FROM respuestas
    UNION ALL
    SELECT 'ADM',
      COALESCE(sum(CASE
        WHEN numero = 22 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 2 ELSE 0 END
        WHEN numero = 29 AND orden = 6 THEN 5 ELSE 0 END),0)::numeric,
      8::numeric,
      'Tus respuestas sobre sonido, cámara, luces y redes muestran afinidad con Multimedia.'
      FROM respuestas
    UNION ALL
    SELECT 'CUI',
      COALESCE(sum(CASE
        WHEN numero = 23 THEN CASE orden WHEN 1 THEN 3 WHEN 2 THEN 1 ELSE 0 END
        WHEN numero = 29 AND orden = 7 THEN 3 ELSE 0 END),0)::numeric,
      6::numeric,
      'Tus respuestas sobre cocinar y apoyar actividades muestran afinidad con Cocina.'
      FROM respuestas
  )
  INSERT INTO public.cuestionario_resultados
    (evaluacion_id, afinidad_codigo, puntuacion, nivel_confianza, explicacion)
  SELECT p_evaluacion_id,
    codigo,
    round(LEAST(100, total / maximo * 100 * v_disponibilidad_factor * COALESCE(v_madurez_factor,0.80)), 2),
    CASE
      WHEN total >= maximo * 0.65 AND v_disponibilidad_factor >= 0.75 AND COALESCE(v_madurez_factor,0.80) >= 0.85 THEN 'alta'
      WHEN total >= maximo * 0.30 THEN 'media'
      ELSE 'baja'
    END,
    explicacion || ' El porcentaje también considera tu disponibilidad y etapa de crecimiento.'
  FROM puntos;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.coral_resultados_al_completar_evaluacion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.estado IS DISTINCT FROM NEW.estado AND NEW.estado = 'completada' THEN
    PERFORM public.coral_calcular_afinidades_cuestionario(NEW.id);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS coral_evaluacion_calcular_afinidades
ON public.cuestionario_evaluaciones;
CREATE TRIGGER coral_evaluacion_calcular_afinidades
AFTER UPDATE OF estado ON public.cuestionario_evaluaciones
FOR EACH ROW
EXECUTE FUNCTION public.coral_resultados_al_completar_evaluacion();

-- También calcula resultados para evaluaciones de prueba que ya se completaron.
DO $$
DECLARE
  v_evaluacion record;
BEGIN
  FOR v_evaluacion IN
    SELECT e.id
    FROM public.cuestionario_evaluaciones e
    JOIN public.cuestionario_versiones v ON v.id = e.version_id
    WHERE e.estado = 'completada' AND v.numero_version = 2
  LOOP
    PERFORM public.coral_calcular_afinidades_cuestionario(v_evaluacion.id);
  END LOOP;
END $$;
