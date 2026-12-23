-- Publish each questionnaire edit as a new immutable version.
-- Existing/in-progress evaluations keep the version and option weights they started with.

ALTER TABLE public.cuestionario_preguntas ADD COLUMN IF NOT EXISTS codigo text;
UPDATE public.cuestionario_preguntas SET codigo = 'q_' || numero::text
WHERE codigo IS NULL OR btrim(codigo) = '';
ALTER TABLE public.cuestionario_preguntas ALTER COLUMN codigo SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS cuestionario_preguntas_version_codigo_key
  ON public.cuestionario_preguntas(version_id, codigo);

ALTER TABLE public.cuestionario_preguntas
  DROP CONSTRAINT IF EXISTS cuestionario_preguntas_bloque_check;
ALTER TABLE public.cuestionario_preguntas
  DROP CONSTRAINT IF EXISTS cuestionario_preguntas_numero_check;
ALTER TABLE public.cuestionario_preguntas
  ADD CONSTRAINT cuestionario_preguntas_numero_check CHECK (numero >= 1);
ALTER TABLE public.cuestionario_versiones
  DROP CONSTRAINT IF EXISTS cuestionario_versiones_cantidad_preguntas_check;

-- Migrate the current affinity rules into option metadata. Future scoring reads these weights.
UPDATE public.cuestionario_opciones o
SET puntuaciones = jsonb_strip_nulls(jsonb_build_object(
  'ALB', CASE
    WHEN p.numero = 16 THEN CASE o.orden WHEN 1 THEN 4 WHEN 2 THEN 3 WHEN 3 THEN 1 END
    WHEN p.numero = 17 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 2 WHEN 3 THEN 1 END
    WHEN p.numero = 18 THEN CASE WHEN o.orden BETWEEN 1 AND 5 THEN 3 WHEN o.orden = 6 THEN 1 END
    WHEN p.numero = 19 THEN o.orden::numeric
    WHEN p.numero = 29 AND o.orden IN (1,2) THEN 5 END,
  'EVA', CASE
    WHEN p.numero = 20 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 2 WHEN 4 THEN 1 END
    WHEN p.numero = 26 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 2 END
    WHEN p.numero = 29 AND o.orden = 3 THEN 5 END,
  'LOG', CASE
    WHEN p.numero = 24 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 1 END
    WHEN p.numero = 27 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 1 END
    WHEN p.numero = 29 AND o.orden = 4 THEN 5
    WHEN p.numero = 29 AND o.orden = 7 THEN 2 END,
  'ENS', CASE
    WHEN p.numero = 20 THEN CASE o.orden WHEN 1 THEN 1 WHEN 2 THEN 1 END
    WHEN p.numero = 21 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 1 END
    WHEN p.numero = 25 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 1 END
    WHEN p.numero = 29 AND o.orden IN (5,8) THEN 5 END,
  'ADM', CASE
    WHEN p.numero = 22 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 2 END
    WHEN p.numero = 29 AND o.orden = 6 THEN 5 END,
  'CUI', CASE
    WHEN p.numero = 23 THEN CASE o.orden WHEN 1 THEN 3 WHEN 2 THEN 1 END
    WHEN p.numero = 29 AND o.orden = 7 THEN 3 END,
  '__DIA', CASE WHEN p.numero = 1 THEN 0.05 END,
  '__DISPONIBILIDAD', CASE WHEN p.numero = 15 THEN
    CASE o.orden WHEN 1 THEN 0.55 WHEN 2 THEN 0.70 WHEN 3 THEN 0.85 WHEN 4 THEN 1.00 END END,
  '__MADUREZ', CASE
    WHEN p.numero = 46 THEN CASE o.orden WHEN 1 THEN 0.70 WHEN 2 THEN 0.75 WHEN 3 THEN 0.80 WHEN 4 THEN 0.90 WHEN 5 THEN 1.00 END
    WHEN p.numero = 49 THEN CASE o.orden WHEN 1 THEN 1.00 WHEN 2 THEN 0.90 WHEN 3 THEN 0.75 END
    WHEN p.numero = 59 THEN CASE o.orden WHEN 1 THEN 1.00 WHEN 2 THEN 0.90 WHEN 3 THEN 0.75 END END
))
FROM public.cuestionario_preguntas p
JOIN public.cuestionario_versiones v ON v.id = p.version_id
WHERE o.pregunta_id = p.id AND v.numero_version = 2;

CREATE OR REPLACE FUNCTION public.coral_calcular_afinidades_cuestionario(p_evaluacion_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_eval public.cuestionario_evaluaciones%ROWTYPE;
  v_version_num integer;
  v_codigo text;
  v_total numeric;
  v_maximo numeric;
  v_dias_factor numeric;
  v_horas_factor numeric;
  v_madurez_factor numeric;
BEGIN
  SELECT e.* INTO v_eval FROM public.cuestionario_evaluaciones e
  WHERE e.id = p_evaluacion_id AND e.estado = 'completada';
  IF NOT FOUND THEN RETURN; END IF;
  SELECT v.numero_version INTO v_version_num
  FROM public.cuestionario_versiones v WHERE v.id = v_eval.version_id;
  -- Versiones anteriores a la lógica de afinidades de la v2 mantienen su cálculo histórico.
  IF v_version_num < 2 THEN RETURN; END IF;

  SELECT COALESCE(0.80 + LEAST(sum((o.puntuaciones ->> '__DIA')::numeric), 4) * 0.05, 0.80)
  INTO v_dias_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

  SELECT COALESCE(max((o.puntuaciones ->> '__DISPONIBILIDAD')::numeric), 0.70)
  INTO v_horas_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

  SELECT COALESCE(avg((o.puntuaciones ->> '__MADUREZ')::numeric), 0.80)
  INTO v_madurez_factor
  FROM public.cuestionario_respuestas r
  JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
  JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
  WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id
    AND o.puntuaciones ? '__MADUREZ';

  DELETE FROM public.cuestionario_resultados WHERE evaluacion_id = p_evaluacion_id;
  FOREACH v_codigo IN ARRAY ARRAY['ALB','EVA','LOG','ENS','ADM','CUI'] LOOP
    SELECT COALESCE(sum(COALESCE(NULLIF(o.puntuaciones ->> v_codigo,'')::numeric,0)),0)
    INTO v_total
    FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id = r.pregunta_id
    JOIN public.cuestionario_opciones o ON o.id = r.opcion_id
    WHERE r.evaluacion_id = p_evaluacion_id AND p.version_id = v_eval.version_id;

    SELECT COALESCE(sum(x.max_puntos),0) INTO v_maximo FROM (
      SELECT p.id,
        CASE WHEN p.tipo = 'seleccion_multiple'
          THEN sum(GREATEST(COALESCE(NULLIF(o.puntuaciones ->> v_codigo,'')::numeric,0),0))
          ELSE max(GREATEST(COALESCE(NULLIF(o.puntuaciones ->> v_codigo,'')::numeric,0),0))
        END AS max_puntos
      FROM public.cuestionario_preguntas p
      JOIN public.cuestionario_opciones o ON o.pregunta_id = p.id AND o.activa = true
      WHERE p.version_id = v_eval.version_id GROUP BY p.id,p.tipo
    ) x;

    INSERT INTO public.cuestionario_resultados
      (evaluacion_id,afinidad_codigo,puntuacion,nivel_confianza,explicacion)
    VALUES (
      p_evaluacion_id, v_codigo,
      CASE WHEN v_maximo > 0
        THEN round(LEAST(100,v_total/v_maximo*100*v_dias_factor*v_horas_factor*v_madurez_factor),2)
        ELSE 0 END,
      CASE
        WHEN v_maximo > 0 AND v_total >= v_maximo*0.65
          AND v_dias_factor*v_horas_factor >= 0.75 AND v_madurez_factor >= 0.85 THEN 'alta'
        WHEN v_maximo > 0 AND v_total >= v_maximo*0.30 THEN 'media'
        ELSE 'baja' END,
      CASE v_codigo
        WHEN 'ALB' THEN 'Tus respuestas muestran afinidad con Coro y música.'
        WHEN 'EVA' THEN 'Tus respuestas muestran afinidad con Evangelismo.'
        WHEN 'LOG' THEN 'Tus respuestas muestran afinidad con Logística.'
        WHEN 'ENS' THEN 'Tus respuestas muestran afinidad con Cultos familiares.'
        WHEN 'ADM' THEN 'Tus respuestas muestran afinidad con Multimedia.'
        WHEN 'CUI' THEN 'Tus respuestas muestran afinidad con Cocina.'
      END || ' La puntuación también considera tu disponibilidad y etapa de crecimiento.'
    );
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_publicar_cuestionario(p_preguntas jsonb)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_pregunta jsonb;
  v_opcion jsonb;
  v_version_id uuid;
  v_version_num integer;
  v_pregunta_id uuid;
  v_numero integer;
  v_codigo text;
  v_cantidad integer;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid()) AND rg.rol = 'dueno_global' AND rg.estado = 'activo') THEN
    RAISE EXCEPTION 'Solo el dueño global puede publicar preguntas.';
  END IF;
  IF jsonb_typeof(p_preguntas) <> 'array' OR jsonb_array_length(p_preguntas) < 1 THEN
    RAISE EXCEPTION 'El cuestionario debe tener al menos una pregunta.';
  END IF;
  v_cantidad := jsonb_array_length(p_preguntas);
  SELECT COALESCE(max(numero_version),0)+1 INTO v_version_num FROM public.cuestionario_versiones;
  INSERT INTO public.cuestionario_versiones
    (numero_version,nombre,estado,cantidad_preguntas,publicada_en)
  VALUES (v_version_num,'Cuestionario Coral '||v_version_num::text,'borrador',v_cantidad,NULL)
  RETURNING id INTO v_version_id;

  FOR v_pregunta IN SELECT value FROM jsonb_array_elements(p_preguntas) LOOP
    v_numero := (v_pregunta ->> 'numero')::integer;
    v_codigo := COALESCE(NULLIF(v_pregunta ->> 'codigo',''),'pregunta_'||gen_random_uuid()::text);
    IF v_numero < 1 OR NULLIF(btrim(v_pregunta ->> 'texto'),'') IS NULL THEN
      RAISE EXCEPTION 'Cada pregunta requiere número y texto.';
    END IF;
    IF (v_pregunta ->> 'tipo') NOT IN ('seleccion_unica','seleccion_multiple','escala','texto') THEN
      RAISE EXCEPTION 'Tipo de pregunta no válido: %',v_pregunta ->> 'tipo';
    END IF;
    IF (v_pregunta ->> 'tipo') IN ('seleccion_unica','seleccion_multiple')
      AND jsonb_array_length(COALESCE(v_pregunta -> 'opciones','[]'::jsonb)) < 1 THEN
      RAISE EXCEPTION 'La pregunta % necesita al menos una opción.',v_numero;
    END IF;
    INSERT INTO public.cuestionario_preguntas
      (version_id,codigo,numero,bloque,texto,tipo,obligatoria,configuracion)
    VALUES (v_version_id,v_codigo,v_numero,COALESCE(NULLIF(v_pregunta ->> 'bloque',''),'general'),
      btrim(v_pregunta ->> 'texto'),v_pregunta ->> 'tipo',
      COALESCE((v_pregunta ->> 'obligatoria')::boolean,true),COALESCE(v_pregunta -> 'configuracion','{}'::jsonb))
    RETURNING id INTO v_pregunta_id;
    FOR v_opcion IN SELECT value FROM jsonb_array_elements(COALESCE(v_pregunta -> 'opciones','[]'::jsonb)) LOOP
      INSERT INTO public.cuestionario_opciones
        (pregunta_id,codigo,texto,orden,puntuaciones,activa)
      VALUES (v_pregunta_id,COALESCE(NULLIF(v_opcion ->> 'codigo',''),'opcion_'||gen_random_uuid()::text),
        btrim(COALESCE(v_opcion ->> 'texto','')),(v_opcion ->> 'orden')::smallint,
        COALESCE(v_opcion -> 'puntuaciones','{}'::jsonb),COALESCE((v_opcion ->> 'activa')::boolean,true));
    END LOOP;
  END LOOP;

  UPDATE public.cuestionario_versiones SET estado='retirada',publicada_en=COALESCE(publicada_en,now())
  WHERE estado='publicada';
  UPDATE public.cuestionario_versiones SET estado='publicada',publicada_en=now() WHERE id=v_version_id;
  RETURN v_version_num;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_publicar_cuestionario(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_publicar_cuestionario(jsonb) TO authenticated;

DROP POLICY IF EXISTS cuestionario_versiones_lectura ON public.cuestionario_versiones;
CREATE POLICY cuestionario_versiones_lectura ON public.cuestionario_versiones FOR SELECT TO authenticated
USING (estado='publicada' OR EXISTS (
  SELECT 1 FROM public.cuestionario_evaluaciones e
  JOIN public.organizacion_miembros m ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
  WHERE e.version_id=cuestionario_versiones.id AND m.usuario_id=(SELECT auth.uid())
) OR EXISTS (
  SELECT 1 FROM public.roles_globales rg WHERE rg.usuario_id=(SELECT auth.uid())
  AND rg.rol='dueno_global' AND rg.estado='activo'
));

DROP POLICY IF EXISTS cuestionario_preguntas_lectura ON public.cuestionario_preguntas;
CREATE POLICY cuestionario_preguntas_lectura ON public.cuestionario_preguntas FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.cuestionario_versiones v
  WHERE v.id=cuestionario_preguntas.version_id AND v.estado='publicada') OR EXISTS (
  SELECT 1 FROM public.cuestionario_evaluaciones e
  JOIN public.organizacion_miembros m ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
  WHERE e.version_id=cuestionario_preguntas.version_id AND m.usuario_id=(SELECT auth.uid())
) OR EXISTS (
  SELECT 1 FROM public.roles_globales rg WHERE rg.usuario_id=(SELECT auth.uid())
  AND rg.rol='dueno_global' AND rg.estado='activo'
));

DROP POLICY IF EXISTS cuestionario_opciones_lectura ON public.cuestionario_opciones;
CREATE POLICY cuestionario_opciones_lectura ON public.cuestionario_opciones FOR SELECT TO authenticated
USING ((activa=true AND (EXISTS (
  SELECT 1 FROM public.cuestionario_preguntas p JOIN public.cuestionario_versiones v ON v.id=p.version_id
  WHERE p.id=cuestionario_opciones.pregunta_id AND v.estado='publicada'
) OR EXISTS (
  SELECT 1 FROM public.cuestionario_preguntas p
  JOIN public.cuestionario_evaluaciones e ON e.version_id=p.version_id
  JOIN public.organizacion_miembros m ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
  WHERE p.id=cuestionario_opciones.pregunta_id AND m.usuario_id=(SELECT auth.uid())
))) OR EXISTS (
  SELECT 1 FROM public.cuestionario_preguntas p JOIN public.cuestionario_versiones v ON v.id=p.version_id
  JOIN public.roles_globales rg ON rg.usuario_id=(SELECT auth.uid())
  WHERE p.id=cuestionario_opciones.pregunta_id AND v.estado='publicada'
  AND rg.rol='dueno_global' AND rg.estado='activo'
));
