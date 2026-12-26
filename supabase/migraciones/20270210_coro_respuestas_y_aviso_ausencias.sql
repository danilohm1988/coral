BEGIN;

-- El miembro explica el motivo y una de las directoras responde por escrito.
ALTER TABLE public.coro_justificaciones_ensayo
  ADD COLUMN IF NOT EXISTS motivo text,
  ADD COLUMN IF NOT EXISTS respuesta_directora text,
  ADD COLUMN IF NOT EXISTS respondida_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS respondida_en timestamptz;

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check
  CHECK (tipo IN (
    'tarea_asignada',
    'mensaje_organizacion',
    'informe_secretaria',
    'actividad_calendario',
    'coro_dos_ausencias',
    'coro_justificacion_pendiente',
    'coro_respuesta_justificacion'
  ));

-- Una fila de asistencia en estado ausente genera el aviso al llegar a la
-- segunda ausencia registrada del miembro. La referencia estable evita repetir
-- el aviso por actualizaciones posteriores de la misma asistencia.
CREATE OR REPLACE FUNCTION public.coral_notificar_dos_ausencias_coro()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid;
  v_cantidad integer;
  v_segunda_ausencia_id uuid;
BEGIN
  IF NEW.estado <> 'ausente' THEN
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.estado = 'ausente' THEN
    RETURN NEW;
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      NEW.organizacion_id::text || ':' || NEW.organizacion_miembro_id::text,
      0
    )
  );

  SELECT m.usuario_id
  INTO v_usuario_id
  FROM public.organizacion_miembros m
  WHERE m.id = NEW.organizacion_miembro_id
    AND m.organizacion_id = NEW.organizacion_id
    AND m.estado = 'activo';

  IF v_usuario_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT count(*)::integer,
         (array_agg(a.id ORDER BY a.created_at, a.id))[2]
  INTO v_cantidad, v_segunda_ausencia_id
  FROM public.coro_asistencias a
  WHERE a.organizacion_id = NEW.organizacion_id
    AND a.organizacion_miembro_id = NEW.organizacion_miembro_id
    AND a.estado = 'ausente';

  IF v_cantidad >= 2 AND v_segunda_ausencia_id IS NOT NULL THEN
    INSERT INTO public.coral_notificaciones (
      organizacion_id,
      usuario_id,
      tipo,
      titulo,
      mensaje,
      ruta,
      referencia_id
    ) VALUES (
      NEW.organizacion_id,
      v_usuario_id,
      'coro_dos_ausencias',
      'Te extrañamos en los ensayos',
      'No te pierdas los ensayos del coral, estamos notando su ausencia.',
      '/organizacion/' || NEW.organizacion_id::text || '/coro/ensayos',
      v_segunda_ausencia_id
    )
    ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_notificar_dos_ausencias_coro() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_notificar_dos_ausencias_coro
  ON public.coro_asistencias;
CREATE TRIGGER coral_notificar_dos_ausencias_coro
AFTER INSERT OR UPDATE OF estado ON public.coro_asistencias
FOR EACH ROW
EXECUTE FUNCTION public.coral_notificar_dos_ausencias_coro();

-- Sustituye la versión anterior para que toda solicitud incluya su motivo.
DROP FUNCTION IF EXISTS public.coral_justificar_ausencia_ensayo(uuid, uuid);
CREATE OR REPLACE FUNCTION public.coral_justificar_ausencia_ensayo(
  p_organizacion_id uuid,
  p_ensayo_id uuid,
  p_motivo text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := (SELECT auth.uid());
  v_miembro_id uuid;
  v_inicia_en timestamptz;
  v_anio_local integer;
  v_estado_existente text;
  v_justificaciones integer;
  v_estado_nuevo text;
  v_justificacion_id uuid;
BEGIN
  IF v_usuario_id IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para justificar la ausencia.'
      USING ERRCODE = '42501';
  END IF;
  IF length(btrim(COALESCE(p_motivo, ''))) < 5
     OR length(btrim(p_motivo)) > 1500 THEN
    RAISE EXCEPTION 'Escribe un motivo de entre 5 y 1500 caracteres.'
      USING ERRCODE = '22023';
  END IF;

  SELECT m.id
  INTO v_miembro_id
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id = p_organizacion_id
    AND m.usuario_id = v_usuario_id
    AND m.estado = 'activo'
  LIMIT 1;
  IF v_miembro_id IS NULL THEN
    RAISE EXCEPTION 'Se requiere una membresía activa en esta organización.'
      USING ERRCODE = '42501';
  END IF;

  SELECT e.inicia_en
  INTO v_inicia_en
  FROM public.coro_ensayos e
  WHERE e.id = p_ensayo_id
    AND e.organizacion_id = p_organizacion_id;
  IF v_inicia_en IS NULL THEN
    RAISE EXCEPTION 'No se encontró el ensayo.' USING ERRCODE = 'P0002';
  END IF;
  IF v_inicia_en <= now() THEN
    RAISE EXCEPTION 'Solo puedes justificar un ensayo que todavía no comenzó.'
      USING ERRCODE = '22023';
  END IF;

  v_anio_local := EXTRACT(
    YEAR FROM v_inicia_en AT TIME ZONE 'America/La_Paz'
  )::integer;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      p_organizacion_id::text || ':' || v_miembro_id::text,
      0
    )
  );

  SELECT j.estado
  INTO v_estado_existente
  FROM public.coro_justificaciones_ensayo j
  WHERE j.ensayo_id = p_ensayo_id
    AND j.organizacion_id = p_organizacion_id
    AND j.organizacion_miembro_id = v_miembro_id;
  IF v_estado_existente IS NOT NULL THEN
    RETURN v_estado_existente;
  END IF;

  SELECT count(*)::integer
  INTO v_justificaciones
  FROM public.coro_justificaciones_ensayo j
  JOIN public.coro_ensayos e
    ON e.id = j.ensayo_id
   AND e.organizacion_id = j.organizacion_id
  WHERE j.organizacion_id = p_organizacion_id
    AND j.organizacion_miembro_id = v_miembro_id
    AND j.estado = 'justificada'
    AND EXTRACT(
      YEAR FROM e.inicia_en AT TIME ZONE 'America/La_Paz'
    )::integer = v_anio_local;

  v_estado_nuevo := CASE
    WHEN v_justificaciones >= 2 THEN 'ausente_por_limite'
    ELSE 'justificada'
  END;

  INSERT INTO public.coro_justificaciones_ensayo (
    organizacion_id,
    ensayo_id,
    organizacion_miembro_id,
    estado,
    solicitada_por,
    motivo
  ) VALUES (
    p_organizacion_id,
    p_ensayo_id,
    v_miembro_id,
    v_estado_nuevo,
    v_usuario_id,
    btrim(p_motivo)
  )
  RETURNING id INTO v_justificacion_id;

  INSERT INTO public.coral_notificaciones (
    organizacion_id,
    usuario_id,
    tipo,
    titulo,
    mensaje,
    ruta,
    referencia_id
  )
  SELECT DISTINCT
    p_organizacion_id,
    m.usuario_id,
    'coro_justificacion_pendiente',
    'Justificación de ausencia pendiente',
    left('Un integrante envió el motivo para el ensayo "' || e.titulo || '": ' || btrim(p_motivo), 2000),
    '/organizacion/' || p_organizacion_id::text || '/coro/ensayos/' || p_ensayo_id::text || '/asistencia',
    v_justificacion_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id = c.asignado_miembro_id
   AND m.organizacion_id = c.organizacion_id
   AND m.estado = 'activo'
  JOIN public.coro_ensayos e
    ON e.id = p_ensayo_id
   AND e.organizacion_id = p_organizacion_id
  WHERE c.organizacion_id = p_organizacion_id
    AND lower(btrim(c.nombre)) = ANY (ARRAY[
      '1ra directora del coral',
      '1er directora del coral',
      'primera directora del coral',
      'primer directora del coral',
      '2da directora del coral',
      '2do directora del coral',
      'segunda directora del coral',
      'segundo directora del coral'
    ])
    AND m.usuario_id <> v_usuario_id
  ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;

  INSERT INTO public.coro_asistencias (
    organizacion_id,
    ensayo_id,
    organizacion_miembro_id,
    estado,
    origen,
    marcado_por
  ) VALUES (
    p_organizacion_id,
    p_ensayo_id,
    v_miembro_id,
    CASE
      WHEN v_estado_nuevo = 'justificada' THEN 'justificado'
      ELSE 'ausente'
    END,
    'manual',
    v_usuario_id
  )
  ON CONFLICT (ensayo_id, organizacion_miembro_id) DO UPDATE SET
    estado = EXCLUDED.estado,
    origen = 'manual',
    marcado_por = EXCLUDED.marcado_por,
    updated_at = now();

  RETURN v_estado_nuevo;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_justificar_ausencia_ensayo(uuid, uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_justificar_ausencia_ensayo(uuid, uuid, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_responder_justificacion_ensayo(
  p_justificacion_id uuid,
  p_respuesta text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := (SELECT auth.uid());
  v_organizacion_id uuid;
  v_miembro_usuario_id uuid;
  v_ensayo_titulo text;
  v_actualizada uuid;
BEGIN
  IF v_usuario_id IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para responder.' USING ERRCODE = '42501';
  END IF;
  IF length(btrim(COALESCE(p_respuesta, ''))) < 2
     OR length(btrim(p_respuesta)) > 1500 THEN
    RAISE EXCEPTION 'Escribe una respuesta de entre 2 y 1500 caracteres.'
      USING ERRCODE = '22023';
  END IF;

  SELECT j.organizacion_id, m.usuario_id, e.titulo
  INTO v_organizacion_id, v_miembro_usuario_id, v_ensayo_titulo
  FROM public.coro_justificaciones_ensayo j
  JOIN public.organizacion_miembros m
    ON m.id = j.organizacion_miembro_id
   AND m.organizacion_id = j.organizacion_id
  JOIN public.coro_ensayos e
    ON e.id = j.ensayo_id
   AND e.organizacion_id = j.organizacion_id
  WHERE j.id = p_justificacion_id
    AND m.estado = 'activo';

  IF v_organizacion_id IS NULL THEN
    RAISE EXCEPTION 'No se encontró la justificación.' USING ERRCODE = 'P0002';
  END IF;
  IF NOT public.coral_puede_pasar_asistencia_coro(v_organizacion_id) THEN
    RAISE EXCEPTION 'Solo la primera o segunda directora del coral puede responder.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.coro_justificaciones_ensayo
  SET respuesta_directora = btrim(p_respuesta),
      respondida_por = v_usuario_id,
      respondida_en = now()
  WHERE id = p_justificacion_id
    AND respuesta_directora IS NULL
  RETURNING id INTO v_actualizada;

  IF v_actualizada IS NULL THEN
    RAISE EXCEPTION 'Esta justificación ya tiene una respuesta.'
      USING ERRCODE = '23505';
  END IF;

  INSERT INTO public.coral_notificaciones (
    organizacion_id,
    usuario_id,
    tipo,
    titulo,
    mensaje,
    ruta,
    referencia_id
  ) VALUES (
    v_organizacion_id,
    v_miembro_usuario_id,
    'coro_respuesta_justificacion',
    'Respondieron tu justificación',
    left('Ensayo: ' || v_ensayo_titulo || '. Respuesta: ' || btrim(p_respuesta), 2000),
    '/organizacion/' || v_organizacion_id::text || '/coro/ensayos',
    p_justificacion_id
  )
  ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_responder_justificacion_ensayo(uuid, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_responder_justificacion_ensayo(uuid, text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
