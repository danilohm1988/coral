BEGIN;

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_anfitrion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid;
  v_mensaje text;
BEGIN
  SELECT m.usuario_id
  INTO v_usuario_id
  FROM public.organizacion_miembros m
  WHERE m.id = NEW.anfitrion_miembro_id
    AND m.organizacion_id = NEW.organizacion_id
    AND m.estado = 'activo';

  IF v_usuario_id IS NULL THEN
    RETURN NEW;
  END IF;

  v_mensaje := concat_ws(E'\n',
    'El culto familiar fue programado en tu casa.',
    'Actividad: ' || NEW.titulo,
    'Fecha y hora: ' || to_char(
      NEW.empieza_en AT TIME ZONE 'America/La_Paz',
      'DD/MM/YYYY HH24:MI'
    ),
    CASE WHEN NULLIF(btrim(NEW.lugar), '') IS NOT NULL
      THEN 'Dirección: ' || NEW.lugar END,
    CASE WHEN NULLIF(btrim(NEW.maps_url), '') IS NOT NULL
      THEN 'Google Maps: ' || NEW.maps_url END,
    CASE WHEN NULLIF(btrim(NEW.lineas_micro), '') IS NOT NULL
      THEN 'Líneas de micro: ' || NEW.lineas_micro END
  );

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  ) VALUES (
    NEW.organizacion_id,
    v_usuario_id,
    'culto_familiar',
    'El culto familiar será en tu casa',
    left(v_mensaje, 2000),
    '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.id::text,
    NEW.id
  )
  ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_culto_notificar_anfitrion() FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_culto_notificar_anfitrion
  ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_notificar_anfitrion
AFTER INSERT ON public.cultos_familiares_eventos
FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_notificar_anfitrion();

NOTIFY pgrst, 'reload schema';
COMMIT;
