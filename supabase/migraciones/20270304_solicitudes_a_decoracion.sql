-- Solicitudes de apoyo de cualquier cartera a Decoración y ambientación.
BEGIN;

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check CHECK (tipo IN (
    'tarea_asignada', 'mensaje_organizacion', 'informe_secretaria',
    'actividad_calendario', 'coro_dos_ausencias',
    'coro_justificacion_pendiente', 'coro_respuesta_justificacion',
    'coro_cancion_publicada', 'coro_cancion_musicos',
    'culto_familiar', 'comision_culto', 'refrigerio_solicitud',
    'logistica_solicitud', 'decoracion_solicitud'
  ));

CREATE OR REPLACE FUNCTION public.coral_decoracion_es_equipo(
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
          'encargado de decoracion y ambientacion'
      AND (
        c.asignado_miembro_id=m.id
        OR EXISTS (
          SELECT 1
          FROM public.organizacion_cargo_apoyos ca
          WHERE ca.cargo_id=c.id
            AND ca.organizacion_id=c.organizacion_id
            AND ca.organizacion_miembro_id=m.id
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_decoracion_es_equipo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_decoracion_es_equipo(uuid) TO authenticated;

CREATE TABLE IF NOT EXISTS public.organizacion_decoracion_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  actividad_nombre text NOT NULL CHECK (length(btrim(actividad_nombre)) BETWEEN 3 AND 160),
  solicitante_miembro_id uuid NOT NULL,
  solicitante_cargo_id uuid NOT NULL REFERENCES public.organizacion_cargos_directiva(id) ON DELETE RESTRICT,
  cargo_solicitante_nombre text NOT NULL CHECK (length(btrim(cargo_solicitante_nombre)) BETWEEN 2 AND 120),
  solicitante_nombre text NOT NULL CHECK (length(btrim(solicitante_nombre)) BETWEEN 2 AND 160),
  empieza_en timestamptz NOT NULL,
  lugar text NOT NULL CHECK (length(btrim(lugar)) BETWEEN 2 AND 500),
  apoyo_solicitado text NOT NULL CHECK (length(btrim(apoyo_solicitado)) BETWEEN 3 AND 500),
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle) <= 2000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aceptada','rechazada','completada')),
  respuesta text NOT NULL DEFAULT '' CHECK (length(respuesta) <= 2000),
  respondida_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  respondida_en timestamptz,
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT decoracion_solicitud_miembro_org_fk
    FOREIGN KEY (solicitante_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS organizacion_decoracion_solicitudes_org_estado_idx
  ON public.organizacion_decoracion_solicitudes(organizacion_id, estado, empieza_en);
CREATE INDEX IF NOT EXISTS organizacion_decoracion_solicitudes_cargo_idx
  ON public.organizacion_decoracion_solicitudes(solicitante_cargo_id, creada_en DESC);

ALTER TABLE public.organizacion_decoracion_solicitudes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_decoracion_solicitudes FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organizacion_decoracion_solicitudes TO authenticated;

DROP POLICY IF EXISTS organizacion_decoracion_solicitudes_leer
  ON public.organizacion_decoracion_solicitudes;
CREATE POLICY organizacion_decoracion_solicitudes_leer
ON public.organizacion_decoracion_solicitudes FOR SELECT TO authenticated
USING (
  public.coral_decoracion_es_equipo(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=organizacion_decoracion_solicitudes.solicitante_miembro_id
      AND m.organizacion_id=organizacion_decoracion_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_decoracion_crear_solicitud(
  p_cargo_id uuid,
  p_actividad_id uuid,
  p_actividad_nombre text,
  p_empieza_en timestamptz,
  p_lugar text,
  p_apoyo_solicitado text,
  p_detalle text DEFAULT ''
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_actividad_nombre text;
  v_empieza_en timestamptz;
  v_lugar text;
  v_solicitante_nombre text;
  v_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para solicitar apoyo.';
  END IF;
  SELECT c.nombre INTO v_cargo_nombre
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.organizacion_id=c.organizacion_id
   AND m.usuario_id=(SELECT auth.uid())
   AND m.estado='activo'
  WHERE c.id=p_cargo_id
    AND (
      c.asignado_miembro_id=m.id
      OR EXISTS (
        SELECT 1 FROM public.organizacion_cargo_apoyos ca
        WHERE ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
          AND ca.organizacion_miembro_id=m.id
      )
    );
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Solo una persona asignada a esta cartera puede solicitar apoyo.';
  END IF;

  SELECT * INTO v_miembro
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=(
      SELECT c.organizacion_id FROM public.organizacion_cargos_directiva c
      WHERE c.id=p_cargo_id
    )
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Se requiere membresía activa en la organización.';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id
     AND m.organizacion_id=c.organizacion_id
     AND m.estado='activo'
    WHERE c.organizacion_id=v_miembro.organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu') =
          'encargado de decoracion y ambientacion'
  ) THEN
    RAISE EXCEPTION 'Decoración no tiene una persona titular activa asignada.';
  END IF;

  IF p_actividad_id IS NOT NULL THEN
    SELECT a.titulo, a.empieza_en, a.lugar
      INTO v_actividad_nombre, v_empieza_en, v_lugar
    FROM public.organizacion_calendario_actividades a
    WHERE a.id=p_actividad_id
      AND a.organizacion_id=v_miembro.organizacion_id
      AND a.estado='programada'
      AND a.empieza_en >= now();
    IF NOT FOUND THEN
      RAISE EXCEPTION 'La actividad fue cancelada o ya pasó. Actualiza la lista y elige una actividad futura.';
    END IF;
    IF btrim(COALESCE(v_lugar,''))='' THEN
      v_lugar := btrim(COALESCE(p_lugar,''));
    END IF;
  ELSE
    v_actividad_nombre := btrim(COALESCE(p_actividad_nombre,''));
    v_empieza_en := p_empieza_en;
    v_lugar := btrim(COALESCE(p_lugar,''));
  END IF;

  IF length(v_actividad_nombre) NOT BETWEEN 3 AND 160
     OR v_empieza_en IS NULL OR v_empieza_en < now()
     OR length(v_lugar) NOT BETWEEN 2 AND 500
     OR length(btrim(COALESCE(p_apoyo_solicitado,''))) NOT BETWEEN 3 AND 500
     OR length(COALESCE(p_detalle,'')) > 2000 THEN
    RAISE EXCEPTION 'Completa actividad, fecha futura, lugar y apoyo solicitado.';
  END IF;

  SELECT COALESCE(NULLIF(btrim(p.nombre_completo),''),'Miembro de la organización')
    INTO v_solicitante_nombre
  FROM public.perfiles_miembros p
  WHERE p.usuario_id=(SELECT auth.uid());
  v_solicitante_nombre := COALESCE(v_solicitante_nombre,'Miembro de la organización');

  INSERT INTO public.organizacion_decoracion_solicitudes(
    organizacion_id, actividad_id, actividad_nombre, solicitante_miembro_id,
    solicitante_cargo_id, cargo_solicitante_nombre, solicitante_nombre,
    empieza_en, lugar, apoyo_solicitado, detalle
  ) VALUES (
    v_miembro.organizacion_id, p_actividad_id, v_actividad_nombre,
    v_miembro.id, p_cargo_id, v_cargo_nombre, v_solicitante_nombre,
    v_empieza_en, v_lugar, btrim(p_apoyo_solicitado), btrim(COALESCE(p_detalle,''))
  ) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_decoracion_crear_solicitud(
  uuid,uuid,text,timestamptz,text,text,text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_decoracion_crear_solicitud(
  uuid,uuid,text,timestamptz,text,text,text
) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_decoracion_responder_solicitud(
  p_solicitud_id uuid,
  p_estado text,
  p_respuesta text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.organizacion_decoracion_solicitudes%ROWTYPE;
BEGIN
  SELECT * INTO v_solicitud
  FROM public.organizacion_decoracion_solicitudes
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_decoracion_es_equipo(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo asignado a Decoración puede responder.';
  END IF;
  IF (v_solicitud.estado='pendiente' AND p_estado NOT IN ('aceptada','rechazada'))
     OR (v_solicitud.estado='aceptada' AND p_estado <> 'completada')
     OR v_solicitud.estado IN ('rechazada','completada') THEN
    RAISE EXCEPTION 'La solicitud ya no admite ese cambio de estado.';
  END IF;
  IF length(COALESCE(p_respuesta,''))>2000 THEN
    RAISE EXCEPTION 'La respuesta no puede superar 2000 caracteres.';
  END IF;
  UPDATE public.organizacion_decoracion_solicitudes
  SET estado=p_estado, respuesta=btrim(COALESCE(p_respuesta,'')),
      respondida_por=(SELECT auth.uid()), respondida_en=now(), actualizada_en=now()
  WHERE id=p_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_decoracion_responder_solicitud(uuid,text,text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_decoracion_responder_solicitud(uuid,text,text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_decoracion_notificar_solicitud()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo_decoracion public.organizacion_cargos_directiva%ROWTYPE;
  v_usuario_solicitante uuid;
BEGIN
  IF TG_OP='INSERT' THEN
    SELECT c.* INTO v_cargo_decoracion
    FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=NEW.organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu') =
          'encargado de decoracion y ambientacion'
    LIMIT 1;
    INSERT INTO public.coral_notificaciones(
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    )
    SELECT NEW.organizacion_id, equipo.usuario_id, 'decoracion_solicitud',
      'Nueva solicitud para Decoración',
      left(NEW.cargo_solicitante_nombre || ' solicita apoyo para ' ||
        NEW.actividad_nombre || ': ' || NEW.apoyo_solicitado, 2000),
      '/organizacion/' || NEW.organizacion_id::text || '/decoracion-solicitudes?cargo=' ||
        v_cargo_decoracion.id::text,
      NEW.id
    FROM (
      SELECT m.usuario_id
      FROM public.organizacion_miembros m
      WHERE m.id=v_cargo_decoracion.asignado_miembro_id
        AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
      UNION
      SELECT m.usuario_id
      FROM public.organizacion_cargo_apoyos ca
      JOIN public.organizacion_miembros m
        ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id
      WHERE ca.cargo_id=v_cargo_decoracion.id
        AND ca.organizacion_id=NEW.organizacion_id AND m.estado='activo'
    ) equipo
    ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  ELSIF OLD.estado IS DISTINCT FROM NEW.estado
     OR OLD.respuesta IS DISTINCT FROM NEW.respuesta THEN
    SELECT m.usuario_id INTO v_usuario_solicitante
    FROM public.organizacion_miembros m
    WHERE m.id=NEW.solicitante_miembro_id
      AND m.organizacion_id=NEW.organizacion_id;
    IF v_usuario_solicitante IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      ) VALUES (
        NEW.organizacion_id, v_usuario_solicitante, 'mensaje_organizacion',
        'Decoración respondió a tu solicitud',
        left('Solicitud para ' || NEW.actividad_nombre || ': ' || NEW.estado ||
          CASE WHEN btrim(NEW.respuesta)='' THEN '' ELSE '. ' || NEW.respuesta END, 2000),
        '/organizacion/' || NEW.organizacion_id::text ||
          '/decoracion-solicitudes?cargo=' || NEW.solicitante_cargo_id::text,
        NEW.id
      ) ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
        titulo=EXCLUDED.titulo,
        mensaje=EXCLUDED.mensaje,
        ruta=EXCLUDED.ruta,
        creada_en=now(),
        leida_en=NULL,
        push_enviado_en=NULL;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_decoracion_notificar_solicitud() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_decoracion_notificar_solicitud
  ON public.organizacion_decoracion_solicitudes;
CREATE TRIGGER coral_decoracion_notificar_solicitud
AFTER INSERT OR UPDATE OF estado,respuesta
ON public.organizacion_decoracion_solicitudes FOR EACH ROW
EXECUTE FUNCTION public.coral_decoracion_notificar_solicitud();

NOTIFY pgrst, 'reload schema';
COMMIT;
