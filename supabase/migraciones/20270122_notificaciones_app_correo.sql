-- Bandeja personal para tareas y avisos de la organización.
ALTER TABLE public.organizacion_acta_acuerdos
  ADD COLUMN IF NOT EXISTS responsable_miembro_ids uuid[] NOT NULL DEFAULT '{}'::uuid[];

CREATE TABLE IF NOT EXISTS public.coral_notificaciones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tipo text NOT NULL CHECK (tipo IN ('tarea_asignada','mensaje_organizacion')),
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 2 AND 160),
  mensaje text NOT NULL CHECK (length(btrim(mensaje)) BETWEEN 2 AND 2000),
  ruta text NOT NULL CHECK (left(ruta, 1)='/'),
  referencia_id uuid NOT NULL,
  creada_en timestamptz NOT NULL DEFAULT now(),
  leida_en timestamptz,
  push_enviado_en timestamptz,
  CONSTRAINT coral_notificaciones_unica UNIQUE (usuario_id, tipo, referencia_id)
);
CREATE INDEX IF NOT EXISTS coral_notificaciones_usuario_fecha_idx
  ON public.coral_notificaciones(usuario_id, creada_en DESC);
CREATE INDEX IF NOT EXISTS coral_notificaciones_pendientes_envio_idx
  ON public.coral_notificaciones(creada_en)
  WHERE push_enviado_en IS NULL;

ALTER TABLE public.coral_notificaciones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coral_notificaciones FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.coral_notificaciones TO authenticated;
GRANT UPDATE (leida_en) ON public.coral_notificaciones TO authenticated;
GRANT SELECT, UPDATE ON public.coral_notificaciones TO service_role;

DROP POLICY IF EXISTS coral_notificaciones_propias_leer
  ON public.coral_notificaciones;
CREATE POLICY coral_notificaciones_propias_leer
ON public.coral_notificaciones FOR SELECT TO authenticated
USING (usuario_id=(SELECT auth.uid()));

DROP POLICY IF EXISTS coral_notificaciones_propias_marcar
  ON public.coral_notificaciones;
CREATE POLICY coral_notificaciones_propias_marcar
ON public.coral_notificaciones FOR UPDATE TO authenticated
USING (usuario_id=(SELECT auth.uid()))
WITH CHECK (usuario_id=(SELECT auth.uid()));

CREATE OR REPLACE FUNCTION public.coral_crear_notificaciones_tarea()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_ids uuid[];
  v_miembro_id uuid;
  v_usuario_id uuid;
BEGIN
  IF TG_OP='UPDATE' THEN
    IF NEW.responsable_miembro_ids IS NOT DISTINCT FROM OLD.responsable_miembro_ids THEN
      RETURN NEW;
    END IF;
    SELECT COALESCE(array_agg(asignacion.miembro_id), '{}'::uuid[]) INTO v_ids
    FROM unnest(COALESCE(NEW.responsable_miembro_ids, '{}'::uuid[]))
      AS asignacion(miembro_id)
    WHERE NOT (asignacion.miembro_id = ANY(
      COALESCE(OLD.responsable_miembro_ids, '{}'::uuid[])
    ));
  ELSE
    v_ids := COALESCE(NEW.responsable_miembro_ids, '{}'::uuid[]);
  END IF;

  FOREACH v_miembro_id IN ARRAY v_ids LOOP
    SELECT m.usuario_id INTO v_usuario_id
    FROM public.organizacion_miembros m
    WHERE m.id=v_miembro_id
      AND m.organizacion_id=NEW.organizacion_id
      AND m.estado='activo';
    IF v_usuario_id IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      ) VALUES (
        NEW.organizacion_id,
        v_usuario_id,
        'tarea_asignada',
        'Tarea asignada',
        left('Te asignaron una tarea: ' || NEW.descripcion, 2000),
        '/organizacion/' || NEW.organizacion_id::text || '/secretaria/tareas',
        NEW.id
      ) ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_crear_notificaciones_tarea() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_notificar_tarea_asignada
  ON public.organizacion_acta_acuerdos;
CREATE TRIGGER coral_notificar_tarea_asignada
AFTER INSERT OR UPDATE ON public.organizacion_acta_acuerdos
FOR EACH ROW EXECUTE FUNCTION public.coral_crear_notificaciones_tarea();

CREATE OR REPLACE FUNCTION public.coral_crear_notificaciones_aviso()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT NEW.organizacion_id,
         m.usuario_id,
         'mensaje_organizacion',
         NEW.titulo,
         NEW.mensaje,
         '/organizacion/' || NEW.organizacion_id::text || '/coro/avisos',
         NEW.id
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=NEW.organizacion_id
    AND m.estado='activo'
    AND m.usuario_id<>NEW.creado_por
  ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_crear_notificaciones_aviso() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_notificar_aviso_publicado ON public.coro_avisos;
CREATE TRIGGER coral_notificar_aviso_publicado
AFTER INSERT ON public.coro_avisos
FOR EACH ROW EXECUTE FUNCTION public.coral_crear_notificaciones_aviso();

NOTIFY pgrst, 'reload schema';
