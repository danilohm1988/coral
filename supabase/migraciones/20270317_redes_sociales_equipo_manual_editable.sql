-- Redes Sociales: el titular guarda y edita directamente su equipo manual.
-- Los integrantes por afinidad se conservan como asignaciones automáticas.
BEGIN;

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_equipo_config (
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  configurado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  configurado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organizacion_id, cargo_id),
  FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id) ON DELETE CASCADE
);
ALTER TABLE public.organizacion_redes_sociales_equipo_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_redes_sociales_equipo_config
  FROM PUBLIC, anon, authenticated;

-- Mantener el algoritmo general por afinidad sin exclusiones administrativas.
CREATE OR REPLACE FUNCTION public.coral_actualizar_apoyos_automaticos(
  p_organizacion_id uuid
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo record;
  v_insertados integer := 0;
  v_filas integer := 0;
BEGIN
  FOR v_cargo IN
    SELECT c.id, c.afinidad_codigo, c.asignado_miembro_id, c.creado_por
    FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=p_organizacion_id
      AND c.equipo_apoyo_automatico
      AND c.afinidad_codigo IS NOT NULL
  LOOP
    INSERT INTO public.organizacion_cargo_apoyos(
      organizacion_id,cargo_id,organizacion_miembro_id,
      permisos,creado_por,asignacion_origen
    )
    SELECT p_organizacion_id,v_cargo.id,m.id,'{}'::text[],v_cargo.creado_por,'afinidad'
    FROM public.organizacion_miembros m
    JOIN LATERAL (
      SELECT e.id
      FROM public.cuestionario_evaluaciones e
      WHERE e.organizacion_miembro_id=m.id
        AND e.organizacion_id=m.organizacion_id
        AND e.estado='completada'
      ORDER BY e.completada_en DESC NULLS LAST
      LIMIT 1
    ) evaluacion ON true
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=evaluacion.id
     AND r.afinidad_codigo=v_cargo.afinidad_codigo
     AND r.puntuacion>0
    WHERE m.organizacion_id=p_organizacion_id
      AND m.estado='activo'
      AND (v_cargo.asignado_miembro_id IS NULL OR m.id<>v_cargo.asignado_miembro_id)
      AND NOT EXISTS (
        SELECT 1
        FROM public.cuestionario_resultados rr
        WHERE rr.evaluacion_id=evaluacion.id AND rr.puntuacion>r.puntuacion
      )
    ON CONFLICT (cargo_id,organizacion_miembro_id) DO NOTHING;
    GET DIAGNOSTICS v_filas = ROW_COUNT;
    v_insertados := v_insertados + v_filas;
  END LOOP;
  RETURN v_insertados;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_actualizar_apoyos_automaticos(uuid) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_equipo_info(
  p_organizacion_id uuid
) RETURNS TABLE (
  miembro_id uuid,
  nombre text,
  asignacion_origen text,
  es_titular boolean
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),
    'titular'::text,
    true
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id
   AND m.organizacion_id=c.organizacion_id
   AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    AND public.coral_redes_sociales_es_equipo(p_organizacion_id)
  UNION ALL
  SELECT m.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),
    ca.asignacion_origen,
    false
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_cargo_apoyos ca
    ON ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
  JOIN public.organizacion_miembros m
    ON m.id=ca.organizacion_miembro_id
   AND m.organizacion_id=ca.organizacion_id
   AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    AND public.coral_redes_sociales_es_equipo(p_organizacion_id)
  ORDER BY 3 DESC, 2;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_equipo_info(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_equipo_info(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_equipo_configurado(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_redes_sociales_es_equipo(p_organizacion_id)
    AND EXISTS (
      SELECT 1
      FROM public.organizacion_redes_sociales_equipo_config cfg
      JOIN public.organizacion_cargos_directiva c
        ON c.id=cfg.cargo_id AND c.organizacion_id=cfg.organizacion_id
      WHERE cfg.organizacion_id=p_organizacion_id
        AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    );
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_equipo_configurado(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_equipo_configurado(uuid)
  TO authenticated;

-- Restaurar la lista de afinidad completa, sin exclusiones de aprobación.
CREATE OR REPLACE FUNCTION public.coral_redes_sociales_sugerencias_afinidad(
  p_organizacion_id uuid
) RETURNS TABLE (miembro_id uuid,nombre text,puntuacion numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH codigo_area AS (
    SELECT COALESCE(
      (SELECT c.afinidad_codigo FROM public.organizacion_cargos_directiva c
       WHERE c.organizacion_id=p_organizacion_id
         AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
         AND c.afinidad_codigo IS NOT NULL LIMIT 1),
      (SELECT a.codigo FROM public.cuestionario_areas_servicio a
       WHERE a.organizacion_id=p_organizacion_id AND a.activo
         AND translate(lower(btrim(a.nombre)),'áéíóúü','aeiouu')='redes sociales' LIMIT 1),
      'ADM'
    ) codigo
  ), evaluacion_reciente AS (
    SELECT DISTINCT ON (e.organizacion_miembro_id) e.id,e.organizacion_miembro_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
     AND m.estado='activo'
    WHERE e.organizacion_id=p_organizacion_id AND e.estado='completada'
    ORDER BY e.organizacion_miembro_id,e.completada_en DESC NULLS LAST,e.id DESC
  ), resultados AS (
    SELECT er.organizacion_miembro_id,r.puntuacion
    FROM evaluacion_reciente er CROSS JOIN codigo_area ca
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=er.id AND r.afinidad_codigo=ca.codigo
    WHERE r.puntuacion>0
      AND r.puntuacion >= ALL (
        SELECT rr.puntuacion FROM public.cuestionario_resultados rr
        WHERE rr.evaluacion_id=er.id
      )
  )
  SELECT m.id,COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),r.puntuacion
  FROM resultados r
  JOIN public.organizacion_miembros m
    ON m.id=r.organizacion_miembro_id AND m.organizacion_id=p_organizacion_id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE public.coral_redes_sociales_es_equipo(p_organizacion_id)
  ORDER BY r.puntuacion DESC,pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(
  p_organizacion_id uuid,
  p_miembros_manuales uuid[] DEFAULT '{}'
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo_id uuid;
  v_titular_id uuid;
  v_miembro uuid;
BEGIN
  SELECT c.id, c.asignado_miembro_id
    INTO v_cargo_id, v_titular_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id
   AND m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid())
   AND m.estado='activo'
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  LIMIT 1;

  IF v_cargo_id IS NULL THEN
    RAISE EXCEPTION 'Solo la persona titular de Redes Sociales puede guardar su equipo.';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(COALESCE(p_miembros_manuales,'{}'::uuid[])) x(id)
    WHERE x.id=v_titular_id OR NOT EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=x.id
        AND m.organizacion_id=p_organizacion_id
        AND m.estado='activo'
    )
  ) THEN
    RAISE EXCEPTION 'El equipo manual solo puede incluir otros miembros activos de la organización.';
  END IF;

  -- Mantener sincronizadas las personas que califican por afinidad.
  PERFORM public.coral_actualizar_apoyos_automaticos(p_organizacion_id);

  -- Reemplazar solo la selección manual; las asignaciones por afinidad quedan intactas.
  DELETE FROM public.organizacion_cargo_apoyos ca
  WHERE ca.cargo_id=v_cargo_id
    AND ca.organizacion_id=p_organizacion_id
    AND ca.asignacion_origen='manual'
    AND NOT (ca.organizacion_miembro_id=ANY(COALESCE(p_miembros_manuales,'{}'::uuid[])));

  FOREACH v_miembro IN ARRAY COALESCE(p_miembros_manuales,'{}'::uuid[]) LOOP
    INSERT INTO public.organizacion_cargo_apoyos(
      organizacion_id,cargo_id,organizacion_miembro_id,
      permisos,creado_por,asignacion_origen
    ) VALUES (
      p_organizacion_id,v_cargo_id,v_miembro,
      '{}'::text[],(SELECT auth.uid()),'manual'
    )
    ON CONFLICT (cargo_id,organizacion_miembro_id) DO NOTHING;
  END LOOP;

  INSERT INTO public.organizacion_redes_sociales_equipo_config(
    organizacion_id,cargo_id,configurado_por
  ) VALUES (p_organizacion_id,v_cargo_id,(SELECT auth.uid()))
  ON CONFLICT (organizacion_id,cargo_id) DO UPDATE
    SET configurado_por=EXCLUDED.configurado_por,
        configurado_en=now();
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(uuid,uuid[])
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(uuid,uuid[])
  TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
