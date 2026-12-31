-- Equipo permanente de Redes Sociales: configuración inicial y cambios aprobados
-- exclusivamente por el propietario/primer líder de la organización.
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

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_equipo_exclusiones (
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  organizacion_miembro_id uuid NOT NULL,
  excluido_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  excluido_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (organizacion_id, cargo_id, organizacion_miembro_id),
  FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id) ON DELETE CASCADE,
  FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_equipo_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  solicitada_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  accion text NOT NULL CHECK (accion IN ('agregar','quitar')),
  motivo text NOT NULL CHECK (length(btrim(motivo)) BETWEEN 3 AND 1200),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aprobada','rechazada')),
  respuesta text NOT NULL DEFAULT '' CHECK (length(respuesta) <= 1200),
  resuelta_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  creada_en timestamptz NOT NULL DEFAULT now(),
  resuelta_en timestamptz,
  FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id) ON DELETE CASCADE,
  FOREIGN KEY (miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS redes_sociales_equipo_solicitudes_org_estado_idx
  ON public.organizacion_redes_sociales_equipo_solicitudes(organizacion_id, estado, creada_en DESC);
CREATE UNIQUE INDEX IF NOT EXISTS redes_sociales_equipo_solicitud_pendiente_unica
  ON public.organizacion_redes_sociales_equipo_solicitudes(cargo_id, miembro_id)
  WHERE estado='pendiente';

ALTER TABLE public.organizacion_redes_sociales_equipo_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_redes_sociales_equipo_exclusiones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_redes_sociales_equipo_solicitudes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_redes_sociales_equipo_config FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_redes_sociales_equipo_exclusiones FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_redes_sociales_equipo_solicitudes FROM PUBLIC, anon, authenticated;

-- Las exclusiones aprobadas evitan que la sincronización de afinidad vuelva
-- a agregar automáticamente a una persona que el propietario retiró.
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
      organizacion_id, cargo_id, organizacion_miembro_id,
      permisos, creado_por, asignacion_origen
    )
    SELECT p_organizacion_id, v_cargo.id, m.id, '{}'::text[],
      v_cargo.creado_por, 'afinidad'
    FROM public.organizacion_miembros m
    JOIN LATERAL (
      SELECT e.id FROM public.cuestionario_evaluaciones e
      WHERE e.organizacion_miembro_id=m.id
        AND e.organizacion_id=m.organizacion_id
        AND e.estado='completada'
      ORDER BY e.completada_en DESC NULLS LAST LIMIT 1
    ) evaluacion ON true
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=evaluacion.id
     AND r.afinidad_codigo=v_cargo.afinidad_codigo
     AND r.puntuacion>0
    WHERE m.organizacion_id=p_organizacion_id
      AND m.estado='activo'
      AND (v_cargo.asignado_miembro_id IS NULL OR m.id<>v_cargo.asignado_miembro_id)
      AND NOT EXISTS (
        SELECT 1 FROM public.cuestionario_resultados rr
        WHERE rr.evaluacion_id=evaluacion.id AND rr.puntuacion>r.puntuacion
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.organizacion_redes_sociales_equipo_exclusiones x
        JOIN public.organizacion_cargos_directiva cargo_excluido
          ON cargo_excluido.id=x.cargo_id AND cargo_excluido.organizacion_id=x.organizacion_id
        WHERE x.organizacion_id=p_organizacion_id
          AND x.cargo_id=v_cargo.id
          AND x.organizacion_miembro_id=m.id
          AND translate(lower(btrim(cargo_excluido.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
      )
    ON CONFLICT (cargo_id, organizacion_miembro_id) DO NOTHING;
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
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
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
    ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id AND m.estado='activo'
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
      SELECT 1 FROM public.organizacion_redes_sociales_equipo_config cfg
      JOIN public.organizacion_cargos_directiva c
        ON c.id=cfg.cargo_id AND c.organizacion_id=cfg.organizacion_id
      WHERE cfg.organizacion_id=p_organizacion_id
        AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    );
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_equipo_configurado(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_equipo_configurado(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_listar_cambios_equipo(
  p_organizacion_id uuid
) RETURNS TABLE (
  id uuid,
  miembro_id uuid,
  miembro_nombre text,
  accion text,
  motivo text,
  estado text,
  respuesta text,
  creada_en timestamptz,
  resuelta_en timestamptz
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_es_primer_lider_org(p_organizacion_id)
     AND NOT public.coral_redes_sociales_es_equipo(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes acceso a estas solicitudes de equipo.';
  END IF;
  RETURN QUERY
  SELECT s.id, s.miembro_id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización')::text,
    s.accion, s.motivo, s.estado, s.respuesta, s.creada_en, s.resuelta_en
  FROM public.organizacion_redes_sociales_equipo_solicitudes s
  JOIN public.organizacion_cargos_directiva c
    ON c.id=s.cargo_id AND c.organizacion_id=s.organizacion_id
  LEFT JOIN public.organizacion_miembros m
    ON m.id=s.miembro_id AND m.organizacion_id=s.organizacion_id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE s.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  ORDER BY (s.estado='pendiente') DESC, s.creada_en DESC;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_listar_cambios_equipo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_listar_cambios_equipo(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(
  p_organizacion_id uuid,
  p_miembros_manuales uuid[] DEFAULT '{}'
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cargo_id uuid; v_titular_id uuid; v_miembro uuid;
BEGIN
  SELECT c.id, c.asignado_miembro_id INTO v_cargo_id, v_titular_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  LIMIT 1;
  IF v_cargo_id IS NULL THEN RAISE EXCEPTION 'Solo la persona titular de Redes Sociales puede configurar su equipo.'; END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(COALESCE(p_miembros_manuales,'{}'::uuid[])) x(id)
    WHERE x.id=v_titular_id OR NOT EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=x.id AND m.organizacion_id=p_organizacion_id AND m.estado='activo'
    )
  ) THEN RAISE EXCEPTION 'El equipo manual solo puede incluir a otros miembros activos de la organización.'; END IF;
  PERFORM public.coral_actualizar_apoyos_automaticos(p_organizacion_id);
  DELETE FROM public.organizacion_cargo_apoyos ca
  WHERE ca.cargo_id=v_cargo_id AND ca.organizacion_id=p_organizacion_id
    AND ca.asignacion_origen='manual'
    AND NOT (ca.organizacion_miembro_id=ANY(COALESCE(p_miembros_manuales,'{}'::uuid[])));
  FOREACH v_miembro IN ARRAY COALESCE(p_miembros_manuales,'{}'::uuid[]) LOOP
    INSERT INTO public.organizacion_cargo_apoyos(
      organizacion_id,cargo_id,organizacion_miembro_id,permisos,creado_por,asignacion_origen
    ) VALUES (p_organizacion_id,v_cargo_id,v_miembro,'{}'::text[],(SELECT auth.uid()),'manual')
    ON CONFLICT (cargo_id,organizacion_miembro_id) DO NOTHING;
  END LOOP;
  INSERT INTO public.organizacion_redes_sociales_equipo_config(
    organizacion_id,cargo_id,configurado_por
  ) VALUES (p_organizacion_id,v_cargo_id,(SELECT auth.uid()))
  ON CONFLICT (organizacion_id,cargo_id) DO UPDATE
  SET configurado_por=EXCLUDED.configurado_por,configurado_en=now();
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(uuid,uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_configurar_equipo_inicial(uuid,uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_solicitar_cambio_equipo(
  p_organizacion_id uuid,
  p_miembro_id uuid,
  p_accion text,
  p_motivo text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cargo_id uuid; v_titular uuid; v_solicitud uuid;
BEGIN
  SELECT c.id, c.asignado_miembro_id INTO v_cargo_id, v_titular
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  LIMIT 1;
  IF v_cargo_id IS NULL THEN RAISE EXCEPTION 'Solo la persona titular de Redes Sociales puede solicitar cambios.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.organizacion_redes_sociales_equipo_config cfg WHERE cfg.cargo_id=v_cargo_id) THEN
    RAISE EXCEPTION 'Primero guarda el equipo inicial.';
  END IF;
  IF p_accion IS NULL OR p_accion NOT IN ('agregar','quitar')
     OR length(btrim(COALESCE(p_motivo,''))) NOT BETWEEN 3 AND 1200 THEN
    RAISE EXCEPTION 'Indica si quieres agregar o quitar a la persona y explica el motivo.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=p_miembro_id AND m.organizacion_id=p_organizacion_id AND m.estado='activo'
      AND m.id<>v_titular
  ) THEN RAISE EXCEPTION 'Elige un miembro activo distinto de la persona titular.'; END IF;
  IF p_accion='agregar' AND EXISTS (
    SELECT 1 FROM public.organizacion_cargo_apoyos ca
    WHERE ca.cargo_id=v_cargo_id AND ca.organizacion_miembro_id=p_miembro_id
  ) THEN RAISE EXCEPTION 'Esa persona ya pertenece al equipo.'; END IF;
  IF p_accion='quitar' AND NOT EXISTS (
    SELECT 1 FROM public.organizacion_cargo_apoyos ca
    WHERE ca.cargo_id=v_cargo_id AND ca.organizacion_miembro_id=p_miembro_id
  ) THEN RAISE EXCEPTION 'Esa persona no forma parte del equipo.'; END IF;
  INSERT INTO public.organizacion_redes_sociales_equipo_solicitudes(
    organizacion_id,cargo_id,miembro_id,solicitada_por,accion,motivo
  ) VALUES (p_organizacion_id,v_cargo_id,p_miembro_id,(SELECT auth.uid()),p_accion,btrim(p_motivo))
  RETURNING id INTO v_solicitud;
  INSERT INTO public.coral_notificaciones(
    organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
  )
  SELECT p_organizacion_id,m.usuario_id,'mensaje_organizacion',
    'Solicitud de cambio en el equipo de Redes Sociales',
    left(CASE WHEN p_accion='agregar' THEN 'Se solicita agregar a ' ELSE 'Se solicita retirar a ' END ||
      COALESCE(NULLIF(btrim(pm.nombre_completo),''),'un miembro') || ': ' || btrim(p_motivo),2000),
    '/organizacion/' || p_organizacion_id::text || '/redes-sociales-equipo-aprobaciones',v_solicitud
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo' AND m.rol='propietario'
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN v_solicitud;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_solicitar_cambio_equipo(uuid,uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_solicitar_cambio_equipo(uuid,uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_responder_cambio_equipo(
  p_solicitud_id uuid,
  p_aprobar boolean,
  p_respuesta text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.organizacion_redes_sociales_equipo_solicitudes%ROWTYPE;
  v_miembro_usuario uuid;
  v_cargo_nombre text;
BEGIN
  SELECT * INTO v_solicitud
  FROM public.organizacion_redes_sociales_equipo_solicitudes
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_es_primer_lider_org(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el propietario/primer líder de la organización puede responder.';
  END IF;
  IF v_solicitud.estado<>'pendiente' OR length(COALESCE(p_respuesta,''))>1200 THEN
    RAISE EXCEPTION 'La solicitud ya fue respondida o la respuesta es demasiado larga.';
  END IF;
  SELECT c.nombre INTO v_cargo_nombre FROM public.organizacion_cargos_directiva c
  WHERE c.id=v_solicitud.cargo_id AND c.organizacion_id=v_solicitud.organizacion_id;
  IF p_aprobar THEN
    IF v_solicitud.accion='agregar' THEN
      DELETE FROM public.organizacion_redes_sociales_equipo_exclusiones x
      WHERE x.cargo_id=v_solicitud.cargo_id AND x.organizacion_id=v_solicitud.organizacion_id
        AND x.organizacion_miembro_id=v_solicitud.miembro_id;
      INSERT INTO public.organizacion_cargo_apoyos(
        organizacion_id,cargo_id,organizacion_miembro_id,permisos,creado_por,asignacion_origen
      ) VALUES (v_solicitud.organizacion_id,v_solicitud.cargo_id,v_solicitud.miembro_id,
        '{}'::text[],(SELECT auth.uid()),'manual')
      ON CONFLICT (cargo_id,organizacion_miembro_id) DO NOTHING;
    ELSE
      DELETE FROM public.organizacion_cargo_apoyos ca
      WHERE ca.cargo_id=v_solicitud.cargo_id AND ca.organizacion_id=v_solicitud.organizacion_id
        AND ca.organizacion_miembro_id=v_solicitud.miembro_id;
      INSERT INTO public.organizacion_redes_sociales_equipo_exclusiones(
        organizacion_id,cargo_id,organizacion_miembro_id,excluido_por
      ) VALUES (v_solicitud.organizacion_id,v_solicitud.cargo_id,v_solicitud.miembro_id,(SELECT auth.uid()))
      ON CONFLICT (organizacion_id,cargo_id,organizacion_miembro_id)
      DO UPDATE SET excluido_por=EXCLUDED.excluido_por, excluido_en=now();
    END IF;
  END IF;
  UPDATE public.organizacion_redes_sociales_equipo_solicitudes
  SET estado=CASE WHEN p_aprobar THEN 'aprobada' ELSE 'rechazada' END,
      respuesta=btrim(COALESCE(p_respuesta,'')),resuelta_por=(SELECT auth.uid()),resuelta_en=now()
  WHERE id=p_solicitud_id;
  v_miembro_usuario := v_solicitud.solicitada_por;
  IF v_miembro_usuario IS NOT NULL THEN
    INSERT INTO public.coral_notificaciones(
      organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
    ) VALUES (
      v_solicitud.organizacion_id,v_miembro_usuario,'mensaje_organizacion',
      CASE WHEN p_aprobar THEN 'Cambio de equipo aprobado' ELSE 'Cambio de equipo rechazado' END,
      left(CASE WHEN p_aprobar THEN 'El propietario aprobó la solicitud.' ELSE 'El propietario rechazó la solicitud.' END ||
        CASE WHEN btrim(COALESCE(p_respuesta,''))='' THEN '' ELSE ' ' || btrim(p_respuesta) END,2000),
      '/organizacion/' || v_solicitud.organizacion_id::text || '/redes-sociales?cargo=' || v_solicitud.cargo_id::text,
      v_solicitud.id
    ) ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
      titulo=EXCLUDED.titulo,mensaje=EXCLUDED.mensaje,ruta=EXCLUDED.ruta,
      creada_en=now(),leida_en=NULL,push_enviado_en=NULL;
  END IF;
  IF p_aprobar THEN
    SELECT m.usuario_id INTO v_miembro_usuario
    FROM public.organizacion_miembros m WHERE m.id=v_solicitud.miembro_id;
    IF v_miembro_usuario IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
      ) VALUES (
        v_solicitud.organizacion_id,v_miembro_usuario,'mensaje_organizacion',
        CASE WHEN v_solicitud.accion='agregar' THEN 'Te añadieron al equipo de Redes Sociales' ELSE 'Cambio en tu equipo de Redes Sociales' END,
        CASE WHEN v_solicitud.accion='agregar' THEN 'El propietario aprobó que formes parte del equipo.' ELSE 'El propietario aprobó tu salida del equipo de Redes Sociales.' END,
        '/organizacion/' || v_solicitud.organizacion_id::text || '/redes-sociales?cargo=' || v_solicitud.cargo_id::text,
        v_solicitud.id
      ) ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
    END IF;
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_responder_cambio_equipo(uuid,boolean,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_responder_cambio_equipo(uuid,boolean,text) TO authenticated;

-- La afinidad automática respeta las exclusiones aprobadas por el propietario.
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
      'ADM') codigo
  ), evaluacion_reciente AS (
    SELECT DISTINCT ON (e.organizacion_miembro_id) e.id,e.organizacion_miembro_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id AND m.estado='activo'
    WHERE e.organizacion_id=p_organizacion_id AND e.estado='completada'
    ORDER BY e.organizacion_miembro_id,e.completada_en DESC NULLS LAST,e.id DESC
  ), resultados AS (
    SELECT er.organizacion_miembro_id,r.puntuacion
    FROM evaluacion_reciente er CROSS JOIN codigo_area ca
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=er.id AND r.afinidad_codigo=ca.codigo AND r.puntuacion>0
    WHERE r.puntuacion >= ALL (
      SELECT rr.puntuacion FROM public.cuestionario_resultados rr WHERE rr.evaluacion_id=er.id
    )
  )
  SELECT m.id,COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),r.puntuacion
  FROM resultados r
  JOIN public.organizacion_miembros m
    ON m.id=r.organizacion_miembro_id AND m.organizacion_id=p_organizacion_id AND m.estado='activo'
  JOIN public.organizacion_cargos_directiva c
    ON c.organizacion_id=p_organizacion_id
   AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE public.coral_redes_sociales_es_equipo(p_organizacion_id)
    AND NOT EXISTS (
      SELECT 1 FROM public.organizacion_redes_sociales_equipo_exclusiones x
      WHERE x.organizacion_id=p_organizacion_id AND x.cargo_id=c.id
        AND x.organizacion_miembro_id=m.id
    )
  ORDER BY r.puntuacion DESC,pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_sugerencias_afinidad(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
