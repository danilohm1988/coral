-- Notifica a los miembros activos al crear, reprogramar o cancelar actividades.
ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check
  CHECK (tipo IN (
    'tarea_asignada',
    'mensaje_organizacion',
    'informe_secretaria',
    'actividad_calendario'
  ));

CREATE OR REPLACE FUNCTION public.coral_notificar_actividad_calendario()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_titulo text;
  v_mensaje text;
BEGIN
  IF TG_OP='INSERT' THEN
    v_titulo := 'Nueva actividad en el calendario';
    v_mensaje := left(
      NEW.titulo || ' · ' || NEW.area_responsable || ' · ' ||
      to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz', 'DD/MM/YYYY HH24:MI'),
      2000
    );
  ELSIF NEW.estado='cancelada' AND OLD.estado IS DISTINCT FROM 'cancelada' THEN
    v_titulo := 'Actividad cancelada';
    v_mensaje := left(
      NEW.titulo || ' · ' || NEW.area_responsable || ' · ' ||
      to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz', 'DD/MM/YYYY HH24:MI'),
      2000
    );
  ELSIF NEW.empieza_en IS DISTINCT FROM OLD.empieza_en
     OR NEW.termina_en IS DISTINCT FROM OLD.termina_en THEN
    v_titulo := 'Actividad reprogramada';
    v_mensaje := left(
      NEW.titulo || ' · Nueva fecha: ' ||
      to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz', 'DD/MM/YYYY HH24:MI'),
      2000
    );
  ELSE
    RETURN NEW;
  END IF;

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT NEW.organizacion_id,
         m.usuario_id,
         'actividad_calendario',
         v_titulo,
         v_mensaje,
         '/organizacion/' || NEW.organizacion_id::text ||
           '/calendario?evento=' || NEW.id::text,
         NEW.id
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=NEW.organizacion_id
    AND m.estado='activo'
    AND m.usuario_id<>NEW.creado_por
  ON CONFLICT (usuario_id, tipo, referencia_id) DO UPDATE
    SET titulo=EXCLUDED.titulo,
        mensaje=EXCLUDED.mensaje,
        ruta=EXCLUDED.ruta,
        creada_en=now(),
        leida_en=NULL,
        push_enviado_en=NULL;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_notificar_actividad_calendario() FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_notificar_actividad_calendario
  ON public.organizacion_calendario_actividades;
CREATE TRIGGER coral_notificar_actividad_calendario
AFTER INSERT OR UPDATE ON public.organizacion_calendario_actividades
FOR EACH ROW EXECUTE FUNCTION public.coral_notificar_actividad_calendario();

NOTIFY pgrst, 'reload schema';
