BEGIN;

ALTER TABLE public.cultos_familiares_eventos
  ADD COLUMN IF NOT EXISTS tipo_evento text NOT NULL DEFAULT 'familiar';
ALTER TABLE public.cultos_familiares_eventos
  DROP CONSTRAINT IF EXISTS cultos_familiares_eventos_tipo_evento_check;
ALTER TABLE public.cultos_familiares_eventos
  ADD CONSTRAINT cultos_familiares_eventos_tipo_evento_check
  CHECK (tipo_evento IN ('familiar','aire_libre'));

CREATE OR REPLACE FUNCTION public.coral_es_titular_evangelismo(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id
     AND m.organizacion_id=c.organizacion_id
     AND m.usuario_id=(SELECT auth.uid())
     AND m.estado='activo'
    WHERE c.organizacion_id=p_organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de evangelismo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_es_titular_evangelismo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_titular_evangelismo(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_culto_validar_fecha_disponible()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_fecha_local date;
BEGIN
  IF NEW.estado<>'programado' THEN RETURN NEW; END IF;
  v_fecha_local := (NEW.empieza_en AT TIME ZONE 'America/La_Paz')::date;
  IF EXISTS (
    SELECT 1 FROM public.cultos_familiares_eventos otro
    WHERE otro.organizacion_id=NEW.organizacion_id
      AND otro.id IS DISTINCT FROM NEW.id
      AND otro.estado='programado'
      AND (otro.empieza_en AT TIME ZONE 'America/La_Paz')::date=v_fecha_local
  ) THEN
    RAISE EXCEPTION 'Ya existe otro culto programado para ese día. Elige una fecha disponible.';
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_culto_validar_limite_reprogramacion()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF OLD.empieza_en IS NOT DISTINCT FROM NEW.empieza_en THEN RETURN NEW; END IF;
  IF OLD.estado<>'programado' THEN
    RAISE EXCEPTION 'Solo se puede reprogramar una actividad que sigue programada.';
  END IF;
  IF OLD.reprogramaciones>=1 THEN
    RAISE EXCEPTION 'Esta actividad ya se reprogramó una vez.';
  END IF;
  IF statement_timestamp()>OLD.empieza_en-interval '7 days' THEN
    RAISE EXCEPTION 'El plazo para reprogramar cerró una semana antes de la actividad.';
  END IF;
  IF NEW.empieza_en<statement_timestamp()+interval '7 days' THEN
    RAISE EXCEPTION 'La nueva fecha debe quedar al menos una semana adelante.';
  END IF;
  NEW.reprogramaciones:=OLD.reprogramaciones+1;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_culto_puede_chatear_logistica(
  p_organizacion_id uuid,
  p_evento_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.cultos_familiares_eventos e
    WHERE e.id=p_evento_id AND e.organizacion_id=p_organizacion_id
      AND e.tipo_evento='familiar'
      AND (
        EXISTS (
          SELECT 1
          FROM public.organizacion_miembros anfitrion
          WHERE anfitrion.id=e.anfitrion_miembro_id
            AND anfitrion.organizacion_id=e.organizacion_id
            AND anfitrion.usuario_id=(SELECT auth.uid())
            AND anfitrion.estado='activo'
        )
        OR EXISTS (
          SELECT 1
          FROM public.cultos_familiares_comisiones cc
          JOIN public.organizacion_cargos_directiva c
            ON c.id=cc.cargo_id AND c.organizacion_id=cc.organizacion_id
          JOIN public.organizacion_miembros m
            ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
          WHERE cc.evento_id=e.id AND cc.organizacion_id=e.organizacion_id
            AND cc.codigo='LOG'
            AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou')='encargado de logistica'
            AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid)
  TO authenticated;

DROP POLICY IF EXISTS cultos_eventos_insertar
  ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_insertar
ON public.cultos_familiares_eventos
FOR INSERT TO authenticated
WITH CHECK (
  creado_por=(SELECT auth.uid())
  AND (
    (
      tipo_evento='familiar'
      AND public.coral_es_titular_cultos_familiares(organizacion_id)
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
          AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de cultos familiares'
          AND (c.asignado_miembro_id=encargado_miembro_id OR EXISTS (
            SELECT 1 FROM public.organizacion_cargo_apoyos a
            WHERE a.cargo_id=c.id AND a.organizacion_id=c.organizacion_id
              AND a.organizacion_miembro_id=encargado_miembro_id
              AND a.asignacion_origen='manual'
          ))
      )
    )
    OR
    (
      tipo_evento='aire_libre'
      AND public.coral_es_titular_evangelismo(organizacion_id)
      AND anfitrion_miembro_id=encargado_miembro_id
      AND EXISTS (
        SELECT 1 FROM public.organizacion_miembros responsable
        WHERE responsable.id=encargado_miembro_id
          AND responsable.organizacion_id=cultos_familiares_eventos.organizacion_id
          AND responsable.usuario_id=(SELECT auth.uid())
          AND responsable.estado='activo'
      )
      AND (predicador_miembro_id IS NULL OR EXISTS (
        SELECT 1 FROM public.organizacion_miembros predicador
        WHERE predicador.id=predicador_miembro_id
          AND predicador.organizacion_id=cultos_familiares_eventos.organizacion_id
          AND predicador.estado='activo'
      ))
    )
  )
);

DROP POLICY IF EXISTS cultos_eventos_actualizar
  ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_actualizar
ON public.cultos_familiares_eventos
FOR UPDATE TO authenticated
USING (
  (tipo_evento='familiar' AND public.coral_es_titular_cultos_familiares(organizacion_id))
  OR (tipo_evento='aire_libre' AND public.coral_es_titular_evangelismo(organizacion_id))
  OR (tipo_evento='familiar' AND EXISTS (
    SELECT 1 FROM public.organizacion_miembros anfitrion
    WHERE anfitrion.id=cultos_familiares_eventos.anfitrion_miembro_id
      AND anfitrion.organizacion_id=cultos_familiares_eventos.organizacion_id
      AND anfitrion.usuario_id=(SELECT auth.uid())
      AND anfitrion.estado='activo'
  ))
)
WITH CHECK (
  (tipo_evento='familiar' AND public.coral_es_titular_cultos_familiares(organizacion_id))
  OR (tipo_evento='aire_libre' AND public.coral_es_titular_evangelismo(organizacion_id))
  OR (tipo_evento='familiar' AND EXISTS (
    SELECT 1 FROM public.organizacion_miembros anfitrion
    WHERE anfitrion.id=cultos_familiares_eventos.anfitrion_miembro_id
      AND anfitrion.organizacion_id=cultos_familiares_eventos.organizacion_id
      AND anfitrion.usuario_id=(SELECT auth.uid())
      AND anfitrion.estado='activo'
  ))
);

CREATE OR REPLACE FUNCTION public.coral_culto_familiar_reflejar_calendario()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_nombre text;
  v_tipo text;
BEGIN
  v_tipo := CASE WHEN NEW.tipo_evento='aire_libre'
    THEN 'Culto al aire libre' ELSE 'Cultos familiares' END;
  SELECT COALESCE(NULLIF(btrim(pm.nombre_completo),''), u.nombre, v_tipo)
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
      CASE WHEN NEW.tipo_evento='aire_libre'
        THEN 'Culto al aire libre programado. Revisa el cronograma y las comisiones en Evangelismo.'
        ELSE 'Culto familiar programado. Revisa el detalle en el módulo de Cultos familiares.'
      END,
      NEW.lugar, v_tipo, NEW.empieza_en, NULL,
      NEW.creado_por, COALESCE(v_nombre,v_tipo)
    ) RETURNING id INTO NEW.calendario_id;
  ELSE
    UPDATE public.organizacion_calendario_actividades
    SET titulo=NEW.titulo, lugar=NEW.lugar, empieza_en=NEW.empieza_en,
        area_responsable=v_tipo,
        descripcion=CASE WHEN NEW.tipo_evento='aire_libre'
          THEN 'Culto al aire libre programado. Revisa el cronograma y las comisiones en Evangelismo.'
          ELSE 'Culto familiar programado. Revisa el detalle en el módulo de Cultos familiares.'
        END,
        termina_en=NULL,
        estado=CASE WHEN NEW.estado='cancelado' THEN 'cancelada' ELSE 'programada' END,
        updated_at=now()
    WHERE id=NEW.calendario_id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_anfitrion()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_usuario_id uuid;
  v_es_aire_libre boolean;
  v_mensaje text;
BEGIN
  v_es_aire_libre := NEW.tipo_evento='aire_libre';
  SELECT m.usuario_id INTO v_usuario_id
  FROM public.organizacion_miembros m
  WHERE m.id=NEW.anfitrion_miembro_id
    AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo';
  IF v_usuario_id IS NULL THEN RETURN NEW; END IF;
  v_mensaje := concat_ws(E'\n',
    CASE WHEN v_es_aire_libre
      THEN 'El culto al aire libre fue programado.'
      ELSE 'El culto familiar fue programado en tu casa.' END,
    'Actividad: ' || NEW.titulo,
    'Fecha y hora: ' || to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz','DD/MM/YYYY HH24:MI'),
    CASE WHEN NULLIF(btrim(NEW.lugar),'') IS NOT NULL THEN 'Dirección: ' || NEW.lugar END,
    CASE WHEN NULLIF(btrim(NEW.maps_url),'') IS NOT NULL THEN 'Google Maps: ' || NEW.maps_url END,
    CASE WHEN NULLIF(btrim(NEW.lineas_micro),'') IS NOT NULL THEN 'Líneas de micro: ' || NEW.lineas_micro END
  );
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  ) VALUES (
    NEW.organizacion_id, v_usuario_id, 'culto_familiar',
    CASE WHEN v_es_aire_libre THEN 'Culto al aire libre programado'
      ELSE 'El culto familiar será en tu casa' END,
    left(v_mensaje,2000),
    '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?' ||
      CASE WHEN v_es_aire_libre THEN 'modo=aire-libre&' ELSE '' END || 'evento=' || NEW.id::text,
    NEW.id
  ) ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_asignacion_comision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro_id uuid;
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_modo text;
  v_nombre_evento text;
BEGIN
  SELECT * INTO v_evento
  FROM public.cultos_familiares_eventos e WHERE e.id=NEW.evento_id;
  v_modo := CASE WHEN v_evento.tipo_evento='aire_libre' THEN 'modo=aire-libre&' ELSE '' END;
  v_nombre_evento := CASE WHEN v_evento.tipo_evento='aire_libre'
    THEN 'culto al aire libre' ELSE 'culto familiar' END;
  FOREACH v_miembro_id IN ARRAY NEW.asignados_miembro_ids LOOP
    IF NOT (v_miembro_id = ANY(COALESCE(OLD.asignados_miembro_ids, '{}'::uuid[]))) THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      )
      SELECT NEW.organizacion_id, m.usuario_id, 'comision_culto',
        'Te asignaron a un ' || v_nombre_evento,
        left('Fuiste asignado a la comisión ' || NEW.codigo || ' para: ' || v_evento.titulo, 2000),
        '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?' || v_modo || 'evento=' || NEW.evento_id::text,
        NEW.id
      FROM public.organizacion_miembros m
      WHERE m.id=v_miembro_id AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
      ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
        titulo=EXCLUDED.titulo,mensaje=EXCLUDED.mensaje,ruta=EXCLUDED.ruta,
        creada_en=now(),leida_en=NULL,push_enviado_en=NULL;
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_culto_aire_libre_ajustar_notificaciones()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_ruta text;
BEGIN
  IF NEW.tipo_evento<>'aire_libre' THEN RETURN NEW; END IF;
  v_ruta := '/organizacion/' || NEW.organizacion_id::text ||
    '/cultos-familiares?modo=aire-libre&evento=' || NEW.id::text;
  UPDATE public.coral_notificaciones n
  SET titulo='Solicitud para un culto al aire libre', ruta=v_ruta
  WHERE n.organizacion_id=NEW.organizacion_id
    AND n.tipo='comision_culto'
    AND n.referencia_id IN (
      SELECT c.id FROM public.cultos_familiares_comisiones c WHERE c.evento_id=NEW.id
    );
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS zz_culto_aire_libre_ajustar_notificaciones
  ON public.cultos_familiares_eventos;
CREATE TRIGGER zz_culto_aire_libre_ajustar_notificaciones
AFTER INSERT ON public.cultos_familiares_eventos
FOR EACH ROW EXECUTE FUNCTION public.coral_culto_aire_libre_ajustar_notificaciones();

CREATE OR REPLACE FUNCTION public.coral_culto_aire_libre_ajustar_reprogramacion()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_ruta text;
BEGIN
  IF NEW.tipo_evento<>'aire_libre' OR OLD.empieza_en IS NOT DISTINCT FROM NEW.empieza_en THEN
    RETURN NEW;
  END IF;
  v_ruta := '/organizacion/' || NEW.organizacion_id::text ||
    '/cultos-familiares?modo=aire-libre&evento=' || NEW.id::text;
  UPDATE public.coral_notificaciones n
  SET titulo='Culto al aire libre reprogramado',
      mensaje=replace(n.mensaje,'El culto familiar fue reprogramado.','El culto al aire libre fue reprogramado.'),
      ruta=v_ruta,
      creada_en=now(),leida_en=NULL,push_enviado_en=NULL
  WHERE n.organizacion_id=NEW.organizacion_id
    AND ((n.tipo='culto_familiar' AND n.referencia_id=NEW.id)
      OR (n.tipo='comision_culto' AND n.referencia_id IN (
        SELECT c.id FROM public.cultos_familiares_comisiones c WHERE c.evento_id=NEW.id
      )));
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS zz_culto_aire_libre_ajustar_reprogramacion
  ON public.cultos_familiares_eventos;
CREATE TRIGGER zz_culto_aire_libre_ajustar_reprogramacion
AFTER UPDATE OF empieza_en ON public.cultos_familiares_eventos
FOR EACH ROW WHEN (OLD.empieza_en IS DISTINCT FROM NEW.empieza_en)
EXECUTE FUNCTION public.coral_culto_aire_libre_ajustar_reprogramacion();

NOTIFY pgrst, 'reload schema';
COMMIT;
