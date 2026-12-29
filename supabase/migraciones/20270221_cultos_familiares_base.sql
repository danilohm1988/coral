-- Base del flujo de Cultos familiares: solicitud de miembros, programación,
-- selección del anfitrión y encargado. El final del evento es opcional porque
-- el culto se agenda con hora de inicio y no tiene duración definida.
BEGIN;

ALTER TABLE public.organizacion_calendario_actividades
  ALTER COLUMN termina_en DROP NOT NULL;
ALTER TABLE public.organizacion_calendario_actividades
  DROP CONSTRAINT IF EXISTS organizacion_calendario_horario_check;
ALTER TABLE public.organizacion_calendario_actividades
  ADD CONSTRAINT organizacion_calendario_horario_check
  CHECK (termina_en IS NULL OR termina_en > empieza_en);

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check CHECK (tipo IN (
    'tarea_asignada', 'mensaje_organizacion', 'informe_secretaria',
    'actividad_calendario', 'coro_dos_ausencias',
    'coro_justificacion_pendiente', 'coro_respuesta_justificacion',
    'coro_cancion_publicada', 'coro_cancion_musicos',
    'culto_familiar', 'comision_culto'
  ));

CREATE TABLE IF NOT EXISTS public.cultos_familiares_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  solicitante_miembro_id uuid NOT NULL REFERENCES public.organizacion_miembros(id) ON DELETE CASCADE,
  mensaje text NOT NULL DEFAULT '' CHECK (length(mensaje) <= 2000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente', 'en_revision', 'programada', 'cerrada')),
  revisada_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  evento_id uuid,
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT culto_solicitud_miembro_org_fk FOREIGN KEY (solicitante_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS cultos_familiares_solicitudes_org_estado_idx
  ON public.cultos_familiares_solicitudes(organizacion_id, estado, creada_en DESC);

CREATE TABLE IF NOT EXISTS public.cultos_familiares_eventos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 3 AND 160),
  empieza_en timestamptz NOT NULL,
  anfitrion_miembro_id uuid NOT NULL,
  predicador_miembro_id uuid,
  predicador_externo text,
  lugar text NOT NULL DEFAULT '' CHECK (length(lugar) <= 500),
  lineas_micro text NOT NULL DEFAULT '' CHECK (length(lineas_micro) <= 1000),
  encargado_miembro_id uuid NOT NULL,
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  calendario_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  estado text NOT NULL DEFAULT 'programado'
    CHECK (estado IN ('programado', 'realizado', 'cancelado')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT cultos_evento_id_org_unique UNIQUE (id, organizacion_id),
  CONSTRAINT culto_anfitrion_org_fk FOREIGN KEY (anfitrion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE RESTRICT,
  CONSTRAINT culto_predicador_org_fk FOREIGN KEY (predicador_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE RESTRICT,
  CONSTRAINT culto_encargado_org_fk FOREIGN KEY (encargado_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE RESTRICT,
  CONSTRAINT culto_predicador_exclusivo CHECK (
    predicador_miembro_id IS NULL OR predicador_externo IS NULL
  )
);
CREATE INDEX IF NOT EXISTS cultos_familiares_eventos_org_fecha_idx
  ON public.cultos_familiares_eventos(organizacion_id, empieza_en);
ALTER TABLE public.cultos_familiares_solicitudes
  DROP CONSTRAINT IF EXISTS cultos_solicitud_evento_fk;
ALTER TABLE public.cultos_familiares_solicitudes
  ADD CONSTRAINT cultos_solicitud_evento_fk FOREIGN KEY (evento_id)
  REFERENCES public.cultos_familiares_eventos(id) ON DELETE SET NULL;

CREATE OR REPLACE FUNCTION public.coral_es_titular_cultos_familiares(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND lower(btrim(c.nombre))='encargado de cultos familiares'
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_es_titular_cultos_familiares(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_titular_cultos_familiares(uuid) TO authenticated;

ALTER TABLE public.cultos_familiares_solicitudes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cultos_familiares_eventos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cultos_familiares_solicitudes FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.cultos_familiares_eventos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.cultos_familiares_solicitudes TO authenticated;
GRANT UPDATE (estado, revisada_por, evento_id, actualizada_en)
  ON public.cultos_familiares_solicitudes TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.cultos_familiares_eventos TO authenticated;

DROP POLICY IF EXISTS cultos_solicitudes_leer ON public.cultos_familiares_solicitudes;
CREATE POLICY cultos_solicitudes_leer ON public.cultos_familiares_solicitudes
FOR SELECT TO authenticated USING (
  public.coral_es_miembro_activo(organizacion_id)
  AND (solicitante_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.organizacion_id=cultos_familiares_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid())
  ) OR public.coral_es_titular_cultos_familiares(organizacion_id))
);
DROP POLICY IF EXISTS cultos_solicitudes_insertar ON public.cultos_familiares_solicitudes;
CREATE POLICY cultos_solicitudes_insertar ON public.cultos_familiares_solicitudes
FOR INSERT TO authenticated WITH CHECK (
  public.coral_es_miembro_activo(organizacion_id)
  AND solicitante_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.organizacion_id=cultos_familiares_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);
DROP POLICY IF EXISTS cultos_solicitudes_actualizar ON public.cultos_familiares_solicitudes;
CREATE POLICY cultos_solicitudes_actualizar ON public.cultos_familiares_solicitudes
FOR UPDATE TO authenticated USING (public.coral_es_titular_cultos_familiares(organizacion_id))
WITH CHECK (public.coral_es_titular_cultos_familiares(organizacion_id));

DROP POLICY IF EXISTS cultos_eventos_leer ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_leer ON public.cultos_familiares_eventos
FOR SELECT TO authenticated USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS cultos_eventos_insertar ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_insertar ON public.cultos_familiares_eventos
FOR INSERT TO authenticated WITH CHECK (
  public.coral_es_titular_cultos_familiares(organizacion_id)
  AND creado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_miembros anfitrion
    WHERE anfitrion.id=anfitrion_miembro_id
      AND anfitrion.organizacion_id=cultos_familiares_eventos.organizacion_id
      AND anfitrion.estado='activo'
  )
  AND (predicador_miembro_id IS NULL OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros predicador
    WHERE predicador.id=predicador_miembro_id
      AND predicador.organizacion_id=cultos_familiares_eventos.organizacion_id
      AND predicador.estado='activo'
  ))
  AND EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=cultos_familiares_eventos.organizacion_id
      AND lower(btrim(c.nombre))='encargado de cultos familiares'
      AND (c.asignado_miembro_id=encargado_miembro_id OR EXISTS (
        SELECT 1 FROM public.organizacion_cargo_apoyos a
        WHERE a.cargo_id=c.id AND a.organizacion_id=c.organizacion_id
          AND a.organizacion_miembro_id=encargado_miembro_id
          AND a.asignacion_origen='manual'
      ))
  )
);
DROP POLICY IF EXISTS cultos_eventos_actualizar ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_actualizar ON public.cultos_familiares_eventos
FOR UPDATE TO authenticated USING (public.coral_es_titular_cultos_familiares(organizacion_id))
WITH CHECK (public.coral_es_titular_cultos_familiares(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_culto_familiar_reflejar_calendario()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_nombre text;
BEGIN
  SELECT COALESCE(NULLIF(btrim(pm.nombre_completo),''), u.nombre, 'Encargado de cultos familiares')
    INTO v_nombre
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  WHERE m.id=NEW.encargado_miembro_id;

  IF NEW.calendario_id IS NULL THEN
    INSERT INTO public.organizacion_calendario_actividades(
      organizacion_id, titulo, descripcion, lugar, area_responsable,
      empieza_en, termina_en, creado_por, creado_por_nombre
    ) VALUES (
      NEW.organizacion_id, NEW.titulo,
      'Culto familiar programado. Revisa el detalle en el módulo de Cultos familiares.',
      NEW.lugar, 'Cultos familiares', NEW.empieza_en, NULL,
      NEW.creado_por, COALESCE(v_nombre,'Encargado de cultos familiares')
    ) RETURNING id INTO NEW.calendario_id;
  ELSE
    UPDATE public.organizacion_calendario_actividades
    SET titulo=NEW.titulo, lugar=NEW.lugar, empieza_en=NEW.empieza_en,
        termina_en=NULL, estado=CASE WHEN NEW.estado='cancelado' THEN 'cancelada' ELSE 'programada' END,
        updated_at=now()
    WHERE id=NEW.calendario_id;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_familiar_reflejar_calendario() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_familiar_calendario ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_familiar_calendario
BEFORE INSERT OR UPDATE OF titulo, empieza_en, lugar, estado, calendario_id
ON public.cultos_familiares_eventos FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_familiar_reflejar_calendario();

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_solicitud()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT NEW.organizacion_id, titular.usuario_id, 'culto_familiar',
    'Nueva solicitud de culto familiar',
    left('Un miembro solicitó un culto familiar. ' || COALESCE(NEW.mensaje,''),2000),
    '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares', NEW.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros titular
    ON titular.id=c.asignado_miembro_id AND titular.organizacion_id=c.organizacion_id
  WHERE c.organizacion_id=NEW.organizacion_id
    AND lower(btrim(c.nombre))='encargado de cultos familiares'
    AND titular.estado='activo';
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_notificar_solicitud() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_notificar_solicitud
  ON public.cultos_familiares_solicitudes;
CREATE TRIGGER coral_culto_notificar_solicitud AFTER INSERT
ON public.cultos_familiares_solicitudes FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_notificar_solicitud();

-- Comisiones que reciben solicitudes al crear un culto. Música y Alabanza
-- forman parte del cronograma; las seis comisiones acordadas gestionan apoyo.
CREATE TABLE IF NOT EXISTS public.cultos_familiares_comisiones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  evento_id uuid NOT NULL REFERENCES public.cultos_familiares_eventos(id) ON DELETE CASCADE,
  codigo text NOT NULL CHECK (codigo IN ('LOG','MUS','ALB','REF','SOC','INT','CON','EVA')),
  cargo_id uuid REFERENCES public.organizacion_cargos_directiva(id) ON DELETE SET NULL,
  asignados_miembro_ids uuid[] NOT NULL DEFAULT '{}'::uuid[],
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle) <= 3000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','respondida','sin_equipo')),
  actualizada_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  actualizada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT cultos_comision_evento_codigo_unique UNIQUE (evento_id, codigo),
  CONSTRAINT cultos_comision_evento_org_fk FOREIGN KEY (evento_id, organizacion_id)
    REFERENCES public.cultos_familiares_eventos(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS cultos_familiares_comisiones_org_evento_idx
  ON public.cultos_familiares_comisiones(organizacion_id, evento_id);

CREATE TABLE IF NOT EXISTS public.cultos_familiares_programa (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  evento_id uuid NOT NULL REFERENCES public.cultos_familiares_eventos(id) ON DELETE CASCADE,
  seccion text NOT NULL CHECK (seccion IN ('inicio','alabanza','lectura_central','participaciones','adoracion','mensaje')),
  orden smallint NOT NULL,
  asignados_miembro_ids uuid[] NOT NULL DEFAULT '{}'::uuid[],
  texto_externo text,
  CONSTRAINT cultos_programa_evento_org_fk FOREIGN KEY (evento_id, organizacion_id)
    REFERENCES public.cultos_familiares_eventos(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT cultos_programa_evento_seccion_unique UNIQUE (evento_id, seccion)
);

-- Validar que las personas elegidas para una comisión sean miembros activos
-- de la misma organización.
CREATE OR REPLACE FUNCTION public.coral_culto_validar_asignados_comision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_miembro uuid;
BEGIN
  FOREACH v_miembro IN ARRAY NEW.asignados_miembro_ids LOOP
    IF NOT EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=v_miembro AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
    ) THEN
      RAISE EXCEPTION 'Cada persona asignada debe ser miembro activo de esta organización.';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_validar_asignados_comision() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_validar_asignados_comision
  ON public.cultos_familiares_comisiones;
CREATE TRIGGER coral_culto_validar_asignados_comision
BEFORE INSERT OR UPDATE OF asignados_miembro_ids, organizacion_id
ON public.cultos_familiares_comisiones FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_validar_asignados_comision();

ALTER TABLE public.cultos_familiares_comisiones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cultos_familiares_programa ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cultos_familiares_comisiones FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.cultos_familiares_programa FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE (asignados_miembro_ids, detalle, estado, actualizada_por, actualizada_en)
  ON public.cultos_familiares_comisiones TO authenticated;
GRANT SELECT ON public.cultos_familiares_programa TO authenticated;

DROP POLICY IF EXISTS cultos_comisiones_leer ON public.cultos_familiares_comisiones;
CREATE POLICY cultos_comisiones_leer ON public.cultos_familiares_comisiones
FOR SELECT TO authenticated USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS cultos_comisiones_actualizar ON public.cultos_familiares_comisiones;
CREATE POLICY cultos_comisiones_actualizar ON public.cultos_familiares_comisiones
FOR UPDATE TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
  WHERE c.id=cultos_familiares_comisiones.cargo_id
    AND c.organizacion_id=cultos_familiares_comisiones.organizacion_id
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
))
WITH CHECK (EXISTS (
  SELECT 1 FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
  WHERE c.id=cultos_familiares_comisiones.cargo_id
    AND c.organizacion_id=cultos_familiares_comisiones.organizacion_id
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
));
DROP POLICY IF EXISTS cultos_programa_leer ON public.cultos_familiares_programa;
CREATE POLICY cultos_programa_leer ON public.cultos_familiares_programa
FOR SELECT TO authenticated USING (public.coral_es_miembro_activo(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_culto_crear_comisiones()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_comision record;
  v_comision_id uuid;
  v_asignados uuid[];
  v_asignado uuid;
  v_usuario_asignado uuid;
BEGIN
  FOR v_comision IN
    SELECT x.codigo, x.nombre_cargo, c.id AS cargo_id, c.asignado_miembro_id, m.usuario_id
    FROM (VALUES
      ('LOG','Encargado de logística'),
      ('MUS','1er líder de músicos'),
      ('ALB','1er líder de alabanza'),
      ('REF','Encargado de refrigerio'),
      ('SOC','Encargado de redes sociales'),
      ('INT','Encargado de intercesión'),
      ('CON','Encargado de consolidación y nuevos convertidos'),
      ('EVA','Encargado de evangelismo')
    ) AS x(codigo,nombre_cargo)
    LEFT JOIN public.organizacion_cargos_directiva c
      ON c.organizacion_id=NEW.organizacion_id
     AND lower(btrim(c.nombre))=lower(x.nombre_cargo)
    LEFT JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
  LOOP
    v_asignados := '{}'::uuid[];
    IF v_comision.codigo='REF' AND v_comision.cargo_id IS NOT NULL THEN
      SELECT COALESCE(array_agg(a.organizacion_miembro_id), '{}'::uuid[])
      INTO v_asignados
      FROM public.organizacion_cargo_apoyos a
      JOIN public.organizacion_miembros m
        ON m.id=a.organizacion_miembro_id AND m.organizacion_id=a.organizacion_id
      WHERE a.cargo_id=v_comision.cargo_id AND a.organizacion_id=NEW.organizacion_id
        AND m.estado='activo';
    END IF;
    INSERT INTO public.cultos_familiares_comisiones(
      organizacion_id, evento_id, codigo, cargo_id,
      asignados_miembro_ids, estado
    ) VALUES (
      NEW.organizacion_id, NEW.id, v_comision.codigo, v_comision.cargo_id,
      v_asignados, CASE WHEN v_comision.cargo_id IS NULL THEN 'sin_equipo' ELSE 'pendiente' END
    ) RETURNING id INTO v_comision_id;
    IF v_comision.usuario_id IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      ) VALUES (
        NEW.organizacion_id, v_comision.usuario_id, 'comision_culto',
        'Solicitud para un culto familiar',
        left('Tu área debe preparar su participación en: ' || NEW.titulo, 2000),
        '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.id::text,
        v_comision_id
      ) ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
    END IF;
    IF v_comision.codigo='REF' THEN
      FOREACH v_asignado IN ARRAY v_asignados LOOP
        SELECT m.usuario_id INTO v_usuario_asignado
        FROM public.organizacion_miembros m
        WHERE m.id=v_asignado AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo';
        IF v_usuario_asignado IS NOT NULL THEN
          INSERT INTO public.coral_notificaciones(
            organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
          ) VALUES (
            NEW.organizacion_id, v_usuario_asignado, 'comision_culto',
            'Participación de Refrigerio',
            left('Fuiste incluido en el equipo de Refrigerio para: ' || NEW.titulo,2000),
            '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.id::text,
            v_comision_id
          ) ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
        END IF;
      END LOOP;
    END IF;
  END LOOP;
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids
  ) VALUES (NEW.organizacion_id, NEW.id, 'inicio', 1, ARRAY[NEW.encargado_miembro_id]);
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids
  ) VALUES (NEW.organizacion_id, NEW.id, 'alabanza', 2, '{}'::uuid[]);
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids
  ) VALUES (NEW.organizacion_id, NEW.id, 'lectura_central', 3, ARRAY(
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
      AND m.id<>NEW.anfitrion_miembro_id
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_programa p
        WHERE p.organizacion_id=NEW.organizacion_id AND p.seccion='lectura_central'
          AND m.id=ANY(p.asignados_miembro_ids)
      )
    ORDER BY random() LIMIT 1
  ));
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids
  ) VALUES (NEW.organizacion_id, NEW.id, 'participaciones', 4, ARRAY[NEW.anfitrion_miembro_id]);
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids
  ) VALUES (NEW.organizacion_id, NEW.id, 'adoracion', 5, '{}'::uuid[]);
  INSERT INTO public.cultos_familiares_programa(
    organizacion_id, evento_id, seccion, orden, asignados_miembro_ids,
    texto_externo
  ) VALUES (NEW.organizacion_id, NEW.id, 'mensaje', 6,
    CASE WHEN NEW.predicador_miembro_id IS NULL THEN '{}'::uuid[] ELSE ARRAY[NEW.predicador_miembro_id] END,
    NEW.predicador_externo);
  UPDATE public.cultos_familiares_comisiones
  SET asignados_miembro_ids=asignados_miembro_ids
  WHERE evento_id=NEW.id;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_crear_comisiones() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_crear_comisiones ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_crear_comisiones AFTER INSERT
ON public.cultos_familiares_eventos FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_crear_comisiones();

-- Cuando las carteras responden, refleja músicos, alabanza y dos participaciones
-- aleatorias entre las personas ya asignadas, además del anfitrión.
CREATE OR REPLACE FUNCTION public.coral_culto_actualizar_programa()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_participantes uuid[];
  v_lectura uuid;
BEGIN
  SELECT * INTO v_evento FROM public.cultos_familiares_eventos WHERE id=NEW.evento_id;
  IF NEW.codigo IN ('MUS','ALB') THEN
    UPDATE public.cultos_familiares_programa p
    SET asignados_miembro_ids=ARRAY(
      SELECT DISTINCT persona.miembro_id
      FROM public.cultos_familiares_comisiones c
      CROSS JOIN LATERAL unnest(c.asignados_miembro_ids) AS persona(miembro_id)
      WHERE c.evento_id=NEW.evento_id AND c.codigo IN ('MUS','ALB')
    )
    WHERE p.evento_id=NEW.evento_id AND p.seccion IN ('alabanza','adoracion');
  END IF;
  SELECT COALESCE(array_agg(DISTINCT persona.miembro_id), '{}'::uuid[]) INTO v_participantes
  FROM public.cultos_familiares_comisiones c
  CROSS JOIN LATERAL unnest(c.asignados_miembro_ids) AS persona(miembro_id)
  WHERE c.evento_id=NEW.evento_id;
  SELECT m.id INTO v_lectura
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
    AND m.id NOT IN (v_evento.anfitrion_miembro_id, v_evento.encargado_miembro_id)
    AND (v_evento.predicador_miembro_id IS NULL OR m.id<>v_evento.predicador_miembro_id)
    AND NOT EXISTS (
      SELECT 1 FROM public.cultos_familiares_comisiones c
      WHERE c.evento_id=NEW.evento_id AND m.id=ANY(c.asignados_miembro_ids)
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.cultos_familiares_programa anterior
      WHERE anterior.organizacion_id=NEW.organizacion_id
        AND anterior.seccion='lectura_central' AND anterior.evento_id<>NEW.evento_id
        AND m.id=ANY(anterior.asignados_miembro_ids)
    )
  ORDER BY random() LIMIT 1;
  IF v_lectura IS NULL THEN
    -- Si ya todos leyeron antes, vuelve a sortear entre quienes no están
    -- asignados a este culto, evitando responsable, anfitrión y predicador.
    SELECT m.id INTO v_lectura
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
      AND m.id NOT IN (v_evento.anfitrion_miembro_id, v_evento.encargado_miembro_id)
      AND (v_evento.predicador_miembro_id IS NULL OR m.id<>v_evento.predicador_miembro_id)
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_comisiones c
        WHERE c.evento_id=NEW.evento_id AND m.id=ANY(c.asignados_miembro_ids)
      )
    ORDER BY random() LIMIT 1;
  END IF;
  UPDATE public.cultos_familiares_programa
  SET asignados_miembro_ids=CASE WHEN v_lectura IS NULL THEN '{}'::uuid[] ELSE ARRAY[v_lectura] END
  WHERE evento_id=NEW.evento_id AND seccion='lectura_central';
  SELECT COALESCE(array_agg(persona.miembro_id), '{}'::uuid[]) INTO v_participantes
  FROM (
    SELECT candidatas.miembro_id
    FROM (
      SELECT DISTINCT integrante.miembro_id
      FROM (
        SELECT unnest(p.asignados_miembro_ids) AS miembro_id
        FROM public.cultos_familiares_programa p
        WHERE p.evento_id=NEW.evento_id AND p.seccion<>'participaciones'
        UNION
        SELECT unnest(c.asignados_miembro_ids) AS miembro_id
        FROM public.cultos_familiares_comisiones c
        WHERE c.evento_id=NEW.evento_id
      ) integrante
      WHERE integrante.miembro_id<>v_evento.anfitrion_miembro_id
    ) candidatas
    ORDER BY random()
    LIMIT 2
  ) persona;
  UPDATE public.cultos_familiares_programa
  SET asignados_miembro_ids=array_append(v_participantes,v_evento.anfitrion_miembro_id)
  WHERE evento_id=NEW.evento_id AND seccion='participaciones';
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_actualizar_programa() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_actualizar_programa ON public.cultos_familiares_comisiones;
CREATE TRIGGER coral_culto_actualizar_programa AFTER INSERT OR UPDATE OF asignados_miembro_ids
ON public.cultos_familiares_comisiones FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_actualizar_programa();

-- Avisa únicamente a las personas agregadas en la respuesta de cada cartera.
CREATE OR REPLACE FUNCTION public.coral_culto_notificar_asignacion_comision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro_id uuid;
  v_evento public.cultos_familiares_eventos%ROWTYPE;
BEGIN
  SELECT * INTO v_evento
  FROM public.cultos_familiares_eventos e WHERE e.id=NEW.evento_id;
  FOREACH v_miembro_id IN ARRAY NEW.asignados_miembro_ids LOOP
    IF NOT (v_miembro_id = ANY(COALESCE(OLD.asignados_miembro_ids, '{}'::uuid[]))) THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      )
      SELECT NEW.organizacion_id, m.usuario_id, 'comision_culto',
        'Te asignaron a un culto familiar',
        left('Fuiste asignado a la comisión ' || NEW.codigo || ' para: ' || v_evento.titulo, 2000),
        '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.evento_id::text,
        NEW.id
      FROM public.organizacion_miembros m
      WHERE m.id=v_miembro_id AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
      ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_notificar_asignacion_comision() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_culto_notificar_asignacion_comision
  ON public.cultos_familiares_comisiones;
CREATE TRIGGER coral_culto_notificar_asignacion_comision
AFTER UPDATE OF asignados_miembro_ids ON public.cultos_familiares_comisiones
FOR EACH ROW EXECUTE FUNCTION public.coral_culto_notificar_asignacion_comision();

-- Conversación privada entre Logística y la persona anfitriona.
CREATE TABLE IF NOT EXISTS public.cultos_familiares_logistica_chat (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  evento_id uuid NOT NULL REFERENCES public.cultos_familiares_eventos(id) ON DELETE CASCADE,
  autor_miembro_id uuid NOT NULL REFERENCES public.organizacion_miembros(id) ON DELETE CASCADE,
  mensaje text NOT NULL CHECK (length(btrim(mensaje)) BETWEEN 1 AND 3000),
  creada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT cultos_logistica_evento_org_fk FOREIGN KEY (evento_id, organizacion_id)
    REFERENCES public.cultos_familiares_eventos(id, organizacion_id) ON DELETE CASCADE
);
ALTER TABLE public.cultos_familiares_logistica_chat ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cultos_familiares_logistica_chat FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.cultos_familiares_logistica_chat TO authenticated;
CREATE OR REPLACE FUNCTION public.coral_culto_puede_chatear_logistica(
  p_organizacion_id uuid, p_evento_id uuid
) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cultos_familiares_eventos e
    JOIN public.organizacion_miembros anfitrion
      ON anfitrion.id=e.anfitrion_miembro_id AND anfitrion.organizacion_id=e.organizacion_id
    WHERE e.id=p_evento_id AND e.organizacion_id=p_organizacion_id
      AND anfitrion.usuario_id=(SELECT auth.uid()) AND anfitrion.estado='activo'
  ) OR EXISTS (
    SELECT 1
    FROM public.cultos_familiares_comisiones cc
    JOIN public.organizacion_miembros m
      ON m.organizacion_id=cc.organizacion_id AND m.id=ANY(cc.asignados_miembro_ids)
    WHERE cc.evento_id=p_evento_id AND cc.organizacion_id=p_organizacion_id
      AND cc.codigo='LOG' AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  ) OR EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND lower(btrim(c.nombre))='encargado de logistica'
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid) TO authenticated;
DROP POLICY IF EXISTS cultos_logistica_chat_leer ON public.cultos_familiares_logistica_chat;
CREATE POLICY cultos_logistica_chat_leer ON public.cultos_familiares_logistica_chat
FOR SELECT TO authenticated USING (
  public.coral_culto_puede_chatear_logistica(organizacion_id,evento_id)
);
DROP POLICY IF EXISTS cultos_logistica_chat_enviar ON public.cultos_familiares_logistica_chat;
CREATE POLICY cultos_logistica_chat_enviar ON public.cultos_familiares_logistica_chat
FOR INSERT TO authenticated WITH CHECK (
  public.coral_culto_puede_chatear_logistica(organizacion_id,evento_id)
  AND autor_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.organizacion_id=cultos_familiares_logistica_chat.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

-- El equipo de Refrigerio eleva una solicitud normal al circuito de Tesorería;
-- el gasto no se registra ni se paga hasta pasar por su aprobación habitual.
ALTER TABLE public.tesoreria_solicitudes_gasto
  ADD COLUMN IF NOT EXISTS culto_familiar_evento_id uuid
  REFERENCES public.cultos_familiares_eventos(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS tesoreria_solicitudes_culto_idx
  ON public.tesoreria_solicitudes_gasto(culto_familiar_evento_id)
  WHERE culto_familiar_evento_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.coral_culto_familiar_solicitar_compra(
  p_evento_id uuid,
  p_descripcion text,
  p_beneficiario text,
  p_monto numeric
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_solicitud_id uuid;
  v_miembro_id uuid;
BEGIN
  SELECT * INTO v_evento FROM public.cultos_familiares_eventos WHERE id=p_evento_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró el culto familiar.'; END IF;
  SELECT m.id INTO v_miembro_id FROM public.organizacion_miembros m
  WHERE m.organizacion_id=v_evento.organizacion_id
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF v_miembro_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=v_evento.organizacion_id
      AND lower(btrim(c.nombre))='encargado de refrigerio'
      AND (c.asignado_miembro_id=v_miembro_id OR EXISTS (
        SELECT 1 FROM public.organizacion_cargo_apoyos a
        WHERE a.cargo_id=c.id AND a.organizacion_id=c.organizacion_id
          AND a.organizacion_miembro_id=v_miembro_id
      ))
  ) THEN
    RAISE EXCEPTION 'Solo el equipo de Refrigerio puede solicitar esta compra.';
  END IF;
  IF NULLIF(btrim(p_descripcion),'') IS NULL OR length(btrim(p_descripcion))>1000
     OR NULLIF(btrim(p_beneficiario),'') IS NULL OR length(btrim(p_beneficiario))>160
     OR p_monto IS NULL OR p_monto<=0 THEN
    RAISE EXCEPTION 'Completa la descripción, el beneficiario y un monto mayor a cero.';
  END IF;
  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, culto_familiar_evento_id,
    categoria, descripcion, beneficiario, monto, solicitado_por
  ) VALUES (
    v_evento.organizacion_id, NULL, v_evento.id,
    'Refrigerio', left('Ingredientes para ' || v_evento.titulo || ': ' || btrim(p_descripcion),1000),
    btrim(p_beneficiario), p_monto, (SELECT auth.uid())
  ) RETURNING id INTO v_solicitud_id;

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT v_evento.organizacion_id, m.usuario_id, 'comision_culto',
    'Solicitud de compra para Refrigerio',
    left('Revisar la solicitud de ingredientes de ' || v_evento.titulo,2000),
    '/organizacion/' || v_evento.organizacion_id::text || '/tesoreria',
    v_solicitud_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
  WHERE c.organizacion_id=v_evento.organizacion_id
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'tesorero 1','tesorero 2','primer lider','segundo lider','tercer lider','lider 1','lider 2','lider 3'
    )
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN v_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_familiar_solicitar_compra(uuid,text,text,numeric) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_familiar_solicitar_compra(uuid,text,text,numeric) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
