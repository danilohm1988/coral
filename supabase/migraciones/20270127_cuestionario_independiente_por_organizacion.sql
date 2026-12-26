-- Cuestionarios independientes por Coral. Las versiones globales usan NULL.
BEGIN;
ALTER TABLE public.cuestionario_versiones
  ADD COLUMN IF NOT EXISTS organizacion_id uuid
  REFERENCES public.organizaciones(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS cuestionario_versiones_org_estado_idx
  ON public.cuestionario_versiones(organizacion_id, estado, numero_version DESC);

CREATE OR REPLACE FUNCTION public.coral_publicar_cuestionario_organizacion(
  p_organizacion_id uuid,
  p_preguntas jsonb
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_pregunta jsonb;
  v_opcion jsonb;
  v_version_id uuid;
  v_numero_version integer;
  v_pregunta_id uuid;
  v_orden integer := 0;
BEGIN
  IF NOT public.coral_es_primer_lider_org(p_organizacion_id) THEN
    RAISE EXCEPTION 'Solo el primer líder puede administrar el cuestionario de esta organización.';
  END IF;
  IF jsonb_typeof(p_preguntas) <> 'array' OR jsonb_array_length(p_preguntas) < 1 THEN
    RAISE EXCEPTION 'El cuestionario debe tener al menos una pregunta.';
  END IF;

  -- numero_version tiene una restricción UNIQUE global en el esquema actual.
  SELECT COALESCE(max(numero_version), 0) + 1 INTO v_numero_version
  FROM public.cuestionario_versiones;

  INSERT INTO public.cuestionario_versiones
    (organizacion_id, numero_version, nombre, estado, cantidad_preguntas, publicada_en)
  VALUES (p_organizacion_id, v_numero_version,
    'Cuestionario de la organización · ' || v_numero_version::text,
    'borrador', jsonb_array_length(p_preguntas), NULL)
  RETURNING id INTO v_version_id;

  FOR v_pregunta IN SELECT value FROM jsonb_array_elements(p_preguntas) LOOP
    v_orden := v_orden + 1;
    IF NULLIF(btrim(v_pregunta->>'texto'), '') IS NULL THEN
      RAISE EXCEPTION 'La pregunta % necesita texto.', v_orden;
    END IF;
    IF COALESCE(v_pregunta->>'tipo','') NOT IN
      ('seleccion_unica','seleccion_multiple','escala','texto') THEN
      RAISE EXCEPTION 'Tipo de pregunta no válido en la pregunta %.', v_orden;
    END IF;
    IF v_pregunta->>'tipo' IN ('seleccion_unica','seleccion_multiple')
       AND jsonb_array_length(COALESCE(v_pregunta->'opciones','[]'::jsonb)) < 1 THEN
      RAISE EXCEPTION 'La pregunta % necesita al menos una opción.', v_orden;
    END IF;
    INSERT INTO public.cuestionario_preguntas
      (version_id,codigo,numero,bloque,texto,tipo,obligatoria,configuracion)
    VALUES (v_version_id,
      COALESCE(NULLIF(v_pregunta->>'codigo',''), 'org_'||gen_random_uuid()::text),
      v_orden, COALESCE(NULLIF(v_pregunta->>'bloque',''),'general'),
      btrim(v_pregunta->>'texto'), v_pregunta->>'tipo',
      COALESCE((v_pregunta->>'obligatoria')::boolean,true),
      COALESCE(v_pregunta->'configuracion','{}'::jsonb))
    RETURNING id INTO v_pregunta_id;
    FOR v_opcion IN SELECT value FROM jsonb_array_elements(COALESCE(v_pregunta->'opciones','[]'::jsonb)) LOOP
      INSERT INTO public.cuestionario_opciones
        (pregunta_id,codigo,texto,orden,puntuaciones,activa)
      VALUES (v_pregunta_id,
        COALESCE(NULLIF(v_opcion->>'codigo',''),'op_'||gen_random_uuid()::text),
        btrim(COALESCE(v_opcion->>'texto','')),
        COALESCE((v_opcion->>'orden')::smallint,1),
        COALESCE(v_opcion->'puntuaciones','{}'::jsonb),
        COALESCE((v_opcion->>'activa')::boolean,true));
    END LOOP;
  END LOOP;

  UPDATE public.cuestionario_versiones SET estado='retirada'
  WHERE organizacion_id=p_organizacion_id AND estado='publicada';
  UPDATE public.cuestionario_versiones SET estado='publicada', publicada_en=now()
  WHERE id=v_version_id;
  RETURN v_numero_version;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_publicar_cuestionario_organizacion(uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_publicar_cuestionario_organizacion(uuid,jsonb) TO authenticated;

-- Mantiene el editor del dueño limitado a las versiones base (organizacion_id NULL).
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
    WHERE rg.usuario_id=(SELECT auth.uid()) AND rg.rol='dueno_global' AND rg.estado='activo') THEN
    RAISE EXCEPTION 'Solo el dueño global puede publicar preguntas base.';
  END IF;
  IF jsonb_typeof(p_preguntas)<>'array' OR jsonb_array_length(p_preguntas)<1 THEN
    RAISE EXCEPTION 'El cuestionario debe tener al menos una pregunta.';
  END IF;
  v_cantidad := jsonb_array_length(p_preguntas);
  SELECT COALESCE(max(numero_version),0)+1 INTO v_version_num
    FROM public.cuestionario_versiones WHERE organizacion_id IS NULL;
  INSERT INTO public.cuestionario_versiones
    (organizacion_id,numero_version,nombre,estado,cantidad_preguntas,publicada_en)
  VALUES (NULL,v_version_num,'Cuestionario Coral '||v_version_num::text,'borrador',v_cantidad,NULL)
  RETURNING id INTO v_version_id;
  FOR v_pregunta IN SELECT value FROM jsonb_array_elements(p_preguntas) LOOP
    v_numero := (v_pregunta->>'numero')::integer;
    v_codigo := COALESCE(NULLIF(v_pregunta->>'codigo',''),'pregunta_'||gen_random_uuid()::text);
    IF v_numero<1 OR NULLIF(btrim(v_pregunta->>'texto'),'') IS NULL THEN
      RAISE EXCEPTION 'Cada pregunta requiere número y texto.';
    END IF;
    IF COALESCE(v_pregunta->>'tipo','') NOT IN ('seleccion_unica','seleccion_multiple','escala','texto') THEN
      RAISE EXCEPTION 'Tipo de pregunta no válido.';
    END IF;
    IF v_pregunta->>'tipo' IN ('seleccion_unica','seleccion_multiple')
      AND jsonb_array_length(COALESCE(v_pregunta->'opciones','[]'::jsonb))<1 THEN
      RAISE EXCEPTION 'La pregunta % necesita opciones.',v_numero;
    END IF;
    INSERT INTO public.cuestionario_preguntas
      (version_id,codigo,numero,bloque,texto,tipo,obligatoria,configuracion)
    VALUES (v_version_id,v_codigo,v_numero,COALESCE(NULLIF(v_pregunta->>'bloque',''),'general'),
      btrim(v_pregunta->>'texto'),v_pregunta->>'tipo',
      COALESCE((v_pregunta->>'obligatoria')::boolean,true),
      COALESCE(v_pregunta->'configuracion','{}'::jsonb))
    RETURNING id INTO v_pregunta_id;
    FOR v_opcion IN SELECT value FROM jsonb_array_elements(COALESCE(v_pregunta->'opciones','[]'::jsonb)) LOOP
      INSERT INTO public.cuestionario_opciones
        (pregunta_id,codigo,texto,orden,puntuaciones,activa)
      VALUES (v_pregunta_id,COALESCE(NULLIF(v_opcion->>'codigo',''),'opcion_'||gen_random_uuid()::text),
        btrim(COALESCE(v_opcion->>'texto','')),(v_opcion->>'orden')::smallint,
        COALESCE(v_opcion->'puntuaciones','{}'::jsonb),COALESCE((v_opcion->>'activa')::boolean,true));
    END LOOP;
  END LOOP;
  UPDATE public.cuestionario_versiones SET estado='retirada',publicada_en=COALESCE(publicada_en,now())
    WHERE estado='publicada' AND organizacion_id IS NULL;
  UPDATE public.cuestionario_versiones SET estado='publicada',publicada_en=now() WHERE id=v_version_id;
  RETURN v_version_num;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_publicar_cuestionario(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_publicar_cuestionario(jsonb) TO authenticated;

-- Los miembros pueden consultar solo la versión publicada global o la de su Coral.
DROP POLICY IF EXISTS cuestionario_versiones_lectura ON public.cuestionario_versiones;
CREATE POLICY cuestionario_versiones_lectura ON public.cuestionario_versiones
FOR SELECT TO authenticated USING (
  (estado='publicada' AND organizacion_id IS NULL)
  OR (estado='publicada' AND public.coral_es_miembro_activo(organizacion_id))
  OR EXISTS (
    SELECT 1 FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
    WHERE e.version_id=cuestionario_versiones.id
      AND m.usuario_id=(SELECT auth.uid())
  )
  OR EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id=(SELECT auth.uid()) AND rg.rol='dueno_global' AND rg.estado='activo'
  )
  OR (organizacion_id IS NOT NULL AND public.coral_es_primer_lider_org(organizacion_id))
);

DROP POLICY IF EXISTS cuestionario_preguntas_lectura ON public.cuestionario_preguntas;
CREATE POLICY cuestionario_preguntas_lectura ON public.cuestionario_preguntas
FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.cuestionario_versiones v
    WHERE v.id=cuestionario_preguntas.version_id AND v.estado='publicada'
      AND (v.organizacion_id IS NULL OR public.coral_es_miembro_activo(v.organizacion_id))
  )
  OR EXISTS (
    SELECT 1 FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
    WHERE e.version_id=cuestionario_preguntas.version_id AND m.usuario_id=(SELECT auth.uid())
  )
  OR EXISTS (
    SELECT 1 FROM public.roles_globales rg WHERE rg.usuario_id=(SELECT auth.uid())
      AND rg.rol='dueno_global' AND rg.estado='activo'
  )
  OR EXISTS (
    SELECT 1 FROM public.cuestionario_versiones v
    WHERE v.id=cuestionario_preguntas.version_id AND v.organizacion_id IS NOT NULL
      AND public.coral_es_primer_lider_org(v.organizacion_id)
  )
);

DROP POLICY IF EXISTS cuestionario_opciones_lectura ON public.cuestionario_opciones;
CREATE POLICY cuestionario_opciones_lectura ON public.cuestionario_opciones
FOR SELECT TO authenticated USING (
  (activa=true AND EXISTS (
    SELECT 1 FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_versiones v ON v.id=p.version_id
    WHERE p.id=cuestionario_opciones.pregunta_id AND v.estado='publicada'
      AND (v.organizacion_id IS NULL OR public.coral_es_miembro_activo(v.organizacion_id))
  ))
  OR EXISTS (
    SELECT 1 FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_versiones v ON v.id=p.version_id
    WHERE p.id=cuestionario_opciones.pregunta_id AND v.organizacion_id IS NOT NULL
      AND public.coral_es_primer_lider_org(v.organizacion_id)
  )
  OR EXISTS (
    SELECT 1 FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_evaluaciones e ON e.version_id=p.version_id
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
    WHERE p.id=cuestionario_opciones.pregunta_id
      AND m.usuario_id=(SELECT auth.uid())
  )
  OR EXISTS (
    SELECT 1 FROM public.roles_globales rg
    JOIN public.cuestionario_preguntas p ON p.id=cuestionario_opciones.pregunta_id
    JOIN public.cuestionario_versiones v ON v.id=p.version_id
    WHERE rg.usuario_id=(SELECT auth.uid()) AND rg.rol='dueno_global' AND rg.estado='activo'
      AND v.organizacion_id IS NULL
  )
);

NOTIFY pgrst, 'reload schema';
COMMIT;
