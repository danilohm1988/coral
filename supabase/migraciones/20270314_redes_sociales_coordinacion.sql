-- Coordinación interna del cargo Encargado de redes sociales.
-- Las publicaciones se realizan fuera de Coral; aquí se organizan tareas y solicitudes.
BEGIN;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_es_equipo(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.organizacion_id=c.organizacion_id
     AND m.usuario_id=(SELECT auth.uid())
     AND m.estado='activo'
    WHERE c.organizacion_id=p_organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu') =
          'encargado de redes sociales'
      AND (
        c.asignado_miembro_id=m.id
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos ca
          WHERE ca.cargo_id=c.id
            AND ca.organizacion_id=c.organizacion_id
            AND ca.organizacion_miembro_id=m.id
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_es_equipo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_es_equipo(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_lista_equipo(
  p_organizacion_id uuid
) RETURNS TABLE (miembro_id uuid, nombre text, es_titular boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización'),
    c.asignado_miembro_id=m.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.organizacion_id=c.organizacion_id AND m.estado='activo'
   AND (c.asignado_miembro_id=m.id OR EXISTS (
     SELECT 1 FROM public.organizacion_cargo_apoyos ca
     WHERE ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
       AND ca.organizacion_miembro_id=m.id
   ))
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    AND public.coral_redes_sociales_es_equipo(p_organizacion_id)
  ORDER BY (c.asignado_miembro_id=m.id) DESC, pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_lista_equipo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_lista_equipo(uuid) TO authenticated;

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  actividad_nombre text NOT NULL CHECK (length(btrim(actividad_nombre)) BETWEEN 3 AND 160),
  tipo_trabajo text NOT NULL CHECK (tipo_trabajo IN (
    'anuncio','diseno','fotografia','video','transmision','podcast','otro'
  )),
  detalle text NOT NULL CHECK (length(btrim(detalle)) BETWEEN 3 AND 3000),
  solicitante_cargo_id uuid NOT NULL,
  solicitante_cargo_nombre text NOT NULL CHECK (length(btrim(solicitante_cargo_nombre)) BETWEEN 2 AND 120),
  solicitante_miembro_id uuid NOT NULL,
  solicitante_nombre text NOT NULL CHECK (length(btrim(solicitante_nombre)) BETWEEN 2 AND 160),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aceptada','rechazada','completada')),
  respuesta text NOT NULL DEFAULT '' CHECK (length(respuesta) <= 2000),
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT redes_sociales_solicitud_cargo_fk
    FOREIGN KEY (solicitante_cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT redes_sociales_solicitud_miembro_fk
    FOREIGN KEY (solicitante_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS organizacion_redes_solicitudes_estado_idx
  ON public.organizacion_redes_sociales_solicitudes(organizacion_id, estado, creada_en DESC);
CREATE INDEX IF NOT EXISTS organizacion_redes_solicitudes_cargo_idx
  ON public.organizacion_redes_sociales_solicitudes(solicitante_cargo_id, creada_en DESC);

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_tareas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  solicitud_id uuid UNIQUE REFERENCES public.organizacion_redes_sociales_solicitudes(id) ON DELETE SET NULL,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 3 AND 180),
  tipo_trabajo text NOT NULL CHECK (tipo_trabajo IN (
    'anuncio','diseno','fotografia','video','transmision','podcast','otro'
  )),
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle) <= 3000),
  fecha_limite timestamptz,
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','en_preparacion','lista','publicada','cancelada')),
  enlace_externo text NOT NULL DEFAULT '' CHECK (length(enlace_externo) <= 1000),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_en timestamptz NOT NULL DEFAULT now(),
  actualizado_en timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS organizacion_redes_tareas_estado_idx
  ON public.organizacion_redes_sociales_tareas(organizacion_id, estado, fecha_limite);
CREATE INDEX IF NOT EXISTS organizacion_redes_tareas_actividad_idx
  ON public.organizacion_redes_sociales_tareas(actividad_id);

CREATE TABLE IF NOT EXISTS public.organizacion_redes_sociales_tarea_personas (
  tarea_id uuid NOT NULL REFERENCES public.organizacion_redes_sociales_tareas(id) ON DELETE CASCADE,
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  organizacion_miembro_id uuid NOT NULL,
  asignado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (tarea_id, organizacion_miembro_id),
  CONSTRAINT redes_sociales_tarea_miembro_fk
    FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS organizacion_redes_tarea_personas_miembro_idx
  ON public.organizacion_redes_sociales_tarea_personas(organizacion_id, organizacion_miembro_id);

ALTER TABLE public.organizacion_redes_sociales_solicitudes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_redes_sociales_tareas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_redes_sociales_tarea_personas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_redes_sociales_solicitudes FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_redes_sociales_tareas FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_redes_sociales_tarea_personas FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organizacion_redes_sociales_solicitudes TO authenticated;
GRANT SELECT ON public.organizacion_redes_sociales_tareas TO authenticated;
GRANT SELECT ON public.organizacion_redes_sociales_tarea_personas TO authenticated;

DROP POLICY IF EXISTS redes_sociales_solicitudes_leer
  ON public.organizacion_redes_sociales_solicitudes;
CREATE POLICY redes_sociales_solicitudes_leer
ON public.organizacion_redes_sociales_solicitudes FOR SELECT TO authenticated
USING (
  public.coral_redes_sociales_es_equipo(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=solicitante_miembro_id
      AND m.organizacion_id=organizacion_redes_sociales_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

DROP POLICY IF EXISTS redes_sociales_tareas_leer
  ON public.organizacion_redes_sociales_tareas;
CREATE POLICY redes_sociales_tareas_leer
ON public.organizacion_redes_sociales_tareas FOR SELECT TO authenticated
USING (
  public.coral_redes_sociales_es_equipo(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_redes_sociales_tarea_personas tp
    JOIN public.organizacion_miembros m
      ON m.id=tp.organizacion_miembro_id AND m.organizacion_id=tp.organizacion_id
    WHERE tp.tarea_id=organizacion_redes_sociales_tareas.id
      AND tp.organizacion_id=organizacion_redes_sociales_tareas.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

DROP POLICY IF EXISTS redes_sociales_tarea_personas_leer
  ON public.organizacion_redes_sociales_tarea_personas;
CREATE POLICY redes_sociales_tarea_personas_leer
ON public.organizacion_redes_sociales_tarea_personas FOR SELECT TO authenticated
USING (
  public.coral_redes_sociales_es_equipo(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=organizacion_redes_sociales_tarea_personas.organizacion_miembro_id
      AND m.organizacion_id=organizacion_redes_sociales_tarea_personas.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_solicitar_apoyo(
  p_cargo_id uuid,
  p_actividad_id uuid,
  p_actividad_nombre text,
  p_tipo_trabajo text,
  p_detalle text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_organizacion_id uuid;
  v_cargo_nombre text;
  v_actividad text;
  v_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN RAISE EXCEPTION 'Inicia sesión para continuar.'; END IF;
  SELECT c.nombre, c.organizacion_id
    INTO v_cargo_nombre, v_organizacion_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  WHERE c.id=p_cargo_id AND c.asignado_miembro_id=m.id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Solo la persona titular del cargo puede solicitar apoyo.'; END IF;
  SELECT m.* INTO v_miembro
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=v_organizacion_id
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere una membresía activa en la organización.'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
    WHERE c.organizacion_id=v_miembro.organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  ) THEN RAISE EXCEPTION 'No hay una persona titular activa en Redes Sociales.'; END IF;
  IF p_actividad_id IS NOT NULL THEN
    SELECT a.titulo INTO v_actividad
    FROM public.organizacion_calendario_actividades a
    WHERE a.id=p_actividad_id AND a.organizacion_id=v_miembro.organizacion_id
      AND a.estado <> 'cancelada';
    IF NOT FOUND THEN RAISE EXCEPTION 'La actividad ya no está disponible.'; END IF;
  ELSE
    v_actividad := btrim(COALESCE(p_actividad_nombre,''));
  END IF;
  IF length(v_actividad) NOT BETWEEN 3 AND 160
     OR p_tipo_trabajo IS NULL
     OR p_tipo_trabajo NOT IN ('anuncio','diseno','fotografia','video','transmision','podcast','otro')
     OR length(btrim(COALESCE(p_detalle,''))) NOT BETWEEN 3 AND 3000 THEN
    RAISE EXCEPTION 'Completa la actividad, el tipo de trabajo y lo que necesitas.';
  END IF;
  INSERT INTO public.organizacion_redes_sociales_solicitudes(
    organizacion_id, actividad_id, actividad_nombre, tipo_trabajo, detalle,
    solicitante_cargo_id, solicitante_cargo_nombre, solicitante_miembro_id, solicitante_nombre
  )
  SELECT v_miembro.organizacion_id, p_actividad_id, v_actividad, p_tipo_trabajo,
    btrim(p_detalle), p_cargo_id, v_cargo_nombre, v_miembro.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro de la organización')
  FROM public.perfiles_miembros pm
  WHERE pm.usuario_id=(SELECT auth.uid())
  RETURNING id INTO v_id;
  IF v_id IS NULL THEN
    INSERT INTO public.organizacion_redes_sociales_solicitudes(
      organizacion_id, actividad_id, actividad_nombre, tipo_trabajo, detalle,
      solicitante_cargo_id, solicitante_cargo_nombre, solicitante_miembro_id, solicitante_nombre
    ) VALUES (v_miembro.organizacion_id, p_actividad_id, v_actividad, p_tipo_trabajo,
      btrim(p_detalle), p_cargo_id, v_cargo_nombre, v_miembro.id, 'Miembro de la organización')
    RETURNING id INTO v_id;
  END IF;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_solicitar_apoyo(uuid,uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_solicitar_apoyo(uuid,uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_responder_solicitud(
  p_solicitud_id uuid,
  p_estado text,
  p_respuesta text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_solicitud public.organizacion_redes_sociales_solicitudes%ROWTYPE;
BEGIN
  SELECT * INTO v_solicitud FROM public.organizacion_redes_sociales_solicitudes
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_redes_sociales_es_equipo(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo asignado a Redes Sociales puede responder.';
  END IF;
  IF v_solicitud.estado <> 'pendiente' OR p_estado NOT IN ('aceptada','rechazada')
     OR length(COALESCE(p_respuesta,'')) > 2000 THEN
    RAISE EXCEPTION 'La solicitud ya fue respondida o el estado no es válido.';
  END IF;
  UPDATE public.organizacion_redes_sociales_solicitudes
  SET estado=p_estado, respuesta=btrim(COALESCE(p_respuesta,'')), actualizada_en=now()
  WHERE id=p_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_responder_solicitud(uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_responder_solicitud(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_crear_tarea(
  p_actividad_id uuid,
  p_solicitud_id uuid,
  p_titulo text,
  p_tipo_trabajo text,
  p_detalle text,
  p_fecha_limite timestamptz,
  p_responsables uuid[] DEFAULT '{}'
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_organizacion_id uuid;
  v_tarea_id uuid;
  v_miembro_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN RAISE EXCEPTION 'Inicia sesión para continuar.'; END IF;
  SELECT c.organizacion_id INTO v_organizacion_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  WHERE translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  LIMIT 1;
  IF v_organizacion_id IS NULL OR NOT public.coral_redes_sociales_es_equipo(v_organizacion_id) THEN
    RAISE EXCEPTION 'Solo la persona titular de Redes Sociales puede crear tareas.';
  END IF;
  IF length(btrim(COALESCE(p_titulo,''))) NOT BETWEEN 3 AND 180
     OR p_tipo_trabajo IS NULL
     OR p_tipo_trabajo NOT IN ('anuncio','diseno','fotografia','video','transmision','podcast','otro')
     OR length(COALESCE(p_detalle,'')) > 3000 THEN
    RAISE EXCEPTION 'Revisa el título, tipo de trabajo y detalles.';
  END IF;
  IF p_actividad_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.organizacion_calendario_actividades a
    WHERE a.id=p_actividad_id AND a.organizacion_id=v_organizacion_id AND a.estado <> 'cancelada'
  ) THEN RAISE EXCEPTION 'La actividad ya no está disponible.'; END IF;
  IF p_solicitud_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.organizacion_redes_sociales_solicitudes s
    WHERE s.id=p_solicitud_id AND s.organizacion_id=v_organizacion_id AND s.estado='aceptada'
  ) THEN RAISE EXCEPTION 'La solicitud debe estar aceptada antes de crear la tarea.'; END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(COALESCE(p_responsables,'{}'::uuid[])) x(id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=x.id AND m.organizacion_id=v_organizacion_id AND m.estado='activo'
    )
  ) THEN RAISE EXCEPTION 'Todos los responsables deben ser miembros activos de esta organización.'; END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(COALESCE(p_responsables,'{}'::uuid[])) x(id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.organizacion_id=c.organizacion_id AND m.id=x.id AND m.estado='activo'
      WHERE c.organizacion_id=v_organizacion_id
        AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
        AND (c.asignado_miembro_id=m.id OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos ca
          WHERE ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
            AND ca.organizacion_miembro_id=m.id
        ))
    )
  ) THEN RAISE EXCEPTION 'Solo puedes asignar al titular o a colaboradores del equipo de Redes Sociales.'; END IF;

  INSERT INTO public.organizacion_redes_sociales_tareas(
    organizacion_id, actividad_id, solicitud_id, titulo, tipo_trabajo, detalle,
    fecha_limite, creado_por
  ) VALUES (
    v_organizacion_id, p_actividad_id, p_solicitud_id, btrim(p_titulo), p_tipo_trabajo,
    btrim(COALESCE(p_detalle,'')), p_fecha_limite, (SELECT auth.uid())
  ) RETURNING id INTO v_tarea_id;
  FOREACH v_miembro_id IN ARRAY COALESCE(p_responsables,'{}'::uuid[]) LOOP
    INSERT INTO public.organizacion_redes_sociales_tarea_personas(
      tarea_id, organizacion_id, organizacion_miembro_id
    ) VALUES (v_tarea_id, v_organizacion_id, v_miembro_id);
  END LOOP;
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT v_organizacion_id, m.usuario_id, 'mensaje_organizacion',
    'Nueva tarea de Redes Sociales',
    left('Te asignaron: ' || btrim(p_titulo), 2000),
    '/organizacion/' || v_organizacion_id::text || '/redes-sociales?cargo=' || c.id::text,
    v_tarea_id
  FROM public.organizacion_redes_sociales_tarea_personas tp
  JOIN public.organizacion_miembros m
    ON m.id=tp.organizacion_miembro_id AND m.organizacion_id=tp.organizacion_id
   AND m.estado='activo'
  JOIN public.organizacion_cargos_directiva c
    ON c.organizacion_id=v_organizacion_id
   AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  WHERE tp.tarea_id=v_tarea_id AND tp.organizacion_id=v_organizacion_id
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN v_tarea_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_crear_tarea(uuid,uuid,text,text,text,timestamptz,uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_crear_tarea(uuid,uuid,text,text,text,timestamptz,uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_actualizar_tarea(
  p_tarea_id uuid,
  p_estado text,
  p_enlace_externo text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_org uuid; v_es_titular boolean;
BEGIN
  SELECT organizacion_id INTO v_org FROM public.organizacion_redes_sociales_tareas
  WHERE id=p_tarea_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró la tarea.'; END IF;
  SELECT EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
     AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    WHERE c.organizacion_id=v_org
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
  ) INTO v_es_titular;
  IF NOT v_es_titular AND NOT EXISTS (
    SELECT 1 FROM public.organizacion_redes_sociales_tarea_personas tp
    JOIN public.organizacion_miembros m
      ON m.id=tp.organizacion_miembro_id AND m.organizacion_id=tp.organizacion_id
    WHERE tp.tarea_id=p_tarea_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  ) THEN RAISE EXCEPTION 'No tienes asignada esta tarea.'; END IF;
  IF p_estado NOT IN ('pendiente','en_preparacion','lista','publicada','cancelada')
     OR length(COALESCE(p_enlace_externo,'')) > 1000 THEN
    RAISE EXCEPTION 'Estado o enlace no válido.';
  END IF;
  IF p_estado='publicada' AND NOT v_es_titular THEN
    RAISE EXCEPTION 'Solo el equipo de Redes Sociales puede registrar la publicación externa.';
  END IF;
  UPDATE public.organizacion_redes_sociales_tareas
  SET estado=p_estado,
      enlace_externo=CASE WHEN p_estado='publicada' THEN btrim(COALESCE(p_enlace_externo,'')) ELSE enlace_externo END,
      actualizado_en=now()
  WHERE id=p_tarea_id;
  IF p_estado='publicada' THEN
    UPDATE public.organizacion_redes_sociales_solicitudes
    SET estado='completada', actualizada_en=now()
    WHERE id=(SELECT solicitud_id
      FROM public.organizacion_redes_sociales_tareas WHERE id=p_tarea_id);
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_actualizar_tarea(uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_redes_sociales_actualizar_tarea(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_redes_sociales_notificar_solicitud()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo_redes uuid;
  v_usuario_solicitante uuid;
BEGIN
  IF TG_OP='INSERT' THEN
    SELECT c.id INTO v_cargo_redes
    FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=NEW.organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de redes sociales'
    LIMIT 1;
    INSERT INTO public.coral_notificaciones(
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    )
    SELECT NEW.organizacion_id, equipo.usuario_id, 'mensaje_organizacion',
      'Nueva solicitud para Redes Sociales',
      left(NEW.solicitante_cargo_nombre || ' solicita apoyo para ' ||
        NEW.actividad_nombre || ' (' || NEW.tipo_trabajo || ').', 2000),
      '/organizacion/' || NEW.organizacion_id::text || '/redes-sociales?cargo=' ||
        v_cargo_redes::text,
      NEW.id
    FROM (
      SELECT m.usuario_id
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
       AND m.estado='activo'
      WHERE c.id=v_cargo_redes AND c.organizacion_id=NEW.organizacion_id
      UNION
      SELECT m.usuario_id
      FROM public.organizacion_cargo_apoyos ca
      JOIN public.organizacion_miembros m
        ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id
       AND m.estado='activo'
      WHERE ca.cargo_id=v_cargo_redes AND ca.organizacion_id=NEW.organizacion_id
    ) equipo
    ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  ELSIF OLD.estado IS DISTINCT FROM NEW.estado OR OLD.respuesta IS DISTINCT FROM NEW.respuesta THEN
    SELECT m.usuario_id INTO v_usuario_solicitante
    FROM public.organizacion_miembros m
    WHERE m.id=NEW.solicitante_miembro_id AND m.organizacion_id=NEW.organizacion_id;
    IF v_usuario_solicitante IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      ) VALUES (
        NEW.organizacion_id, v_usuario_solicitante, 'mensaje_organizacion',
        'Redes Sociales respondió a tu solicitud',
        left(NEW.actividad_nombre || ': ' || NEW.estado ||
          CASE WHEN btrim(NEW.respuesta)='' THEN '' ELSE '. ' || NEW.respuesta END, 2000),
        '/organizacion/' || NEW.organizacion_id::text || '/cartera/' ||
          NEW.solicitante_cargo_id::text,
        NEW.id
      ) ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
        titulo=EXCLUDED.titulo, mensaje=EXCLUDED.mensaje, ruta=EXCLUDED.ruta,
        creada_en=now(), leida_en=NULL, push_enviado_en=NULL;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_redes_sociales_notificar_solicitud() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_redes_sociales_notificar_solicitud
  ON public.organizacion_redes_sociales_solicitudes;
CREATE TRIGGER coral_redes_sociales_notificar_solicitud
AFTER INSERT OR UPDATE OF estado,respuesta
ON public.organizacion_redes_sociales_solicitudes FOR EACH ROW
EXECUTE FUNCTION public.coral_redes_sociales_notificar_solicitud();

NOTIFY pgrst, 'reload schema';
COMMIT;
