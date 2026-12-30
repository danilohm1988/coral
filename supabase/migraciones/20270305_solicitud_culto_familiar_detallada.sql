BEGIN;

ALTER TABLE public.cultos_familiares_solicitudes
  ADD COLUMN IF NOT EXISTS fecha_solicitada date,
  ADD COLUMN IF NOT EXISTS lugar text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS maps_url text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS lineas_micro text NOT NULL DEFAULT '';

ALTER TABLE public.cultos_familiares_solicitudes
  DROP CONSTRAINT IF EXISTS cultos_familiares_solicitud_lugar_check,
  ADD CONSTRAINT cultos_familiares_solicitud_lugar_check
    CHECK (length(lugar) <= 500),
  DROP CONSTRAINT IF EXISTS cultos_familiares_solicitud_maps_url_check,
  ADD CONSTRAINT cultos_familiares_solicitud_maps_url_check
    CHECK (length(maps_url) <= 2000),
  DROP CONSTRAINT IF EXISTS cultos_familiares_solicitud_lineas_micro_check,
  ADD CONSTRAINT cultos_familiares_solicitud_lineas_micro_check
    CHECK (length(lineas_micro) <= 1000);

ALTER TABLE public.cultos_familiares_eventos
  ADD COLUMN IF NOT EXISTS maps_url text NOT NULL DEFAULT '';

ALTER TABLE public.cultos_familiares_eventos
  DROP CONSTRAINT IF EXISTS cultos_familiares_evento_maps_url_check,
  ADD CONSTRAINT cultos_familiares_evento_maps_url_check
    CHECK (length(maps_url) <= 2000);

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_solicitud()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_detalle text;
BEGIN
  v_detalle := concat_ws(E'\n',
    'Un miembro solicitó un culto familiar.',
    CASE WHEN NEW.fecha_solicitada IS NOT NULL
      THEN 'Fecha propuesta: ' || to_char(NEW.fecha_solicitada, 'DD/MM/YYYY') END,
    CASE WHEN NULLIF(btrim(NEW.lugar), '') IS NOT NULL
      THEN 'Lugar: ' || NEW.lugar END,
    CASE WHEN NULLIF(btrim(NEW.maps_url), '') IS NOT NULL
      THEN 'Google Maps: ' || NEW.maps_url END,
    CASE WHEN NULLIF(btrim(NEW.lineas_micro), '') IS NOT NULL
      THEN 'Líneas de micro: ' || NEW.lineas_micro END,
    CASE WHEN NULLIF(btrim(NEW.mensaje), '') IS NOT NULL
      THEN 'Nota: ' || NEW.mensaje END
  );

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT NEW.organizacion_id, titular.usuario_id, 'culto_familiar',
    'Nueva solicitud de culto familiar', left(v_detalle, 2000),
    '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares', NEW.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros titular
    ON titular.id = c.asignado_miembro_id
   AND titular.organizacion_id = c.organizacion_id
  WHERE c.organizacion_id = NEW.organizacion_id
    AND lower(btrim(c.nombre)) = 'encargado de cultos familiares'
    AND titular.estado = 'activo';

  RETURN NEW;
END;
$$;

NOTIFY pgrst, 'reload schema';
COMMIT;
