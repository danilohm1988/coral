BEGIN;

CREATE OR REPLACE FUNCTION public.coral_culto_validar_fecha_disponible()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_fecha_local date;
BEGIN
  IF NEW.estado <> 'programado' THEN
    RETURN NEW;
  END IF;

  v_fecha_local := (NEW.empieza_en AT TIME ZONE 'America/La_Paz')::date;

  IF EXISTS (
    SELECT 1
    FROM public.cultos_familiares_eventos otro
    WHERE otro.organizacion_id = NEW.organizacion_id
      AND otro.id IS DISTINCT FROM NEW.id
      AND otro.estado = 'programado'
      AND (otro.empieza_en AT TIME ZONE 'America/La_Paz')::date = v_fecha_local
  ) THEN
    RAISE EXCEPTION
      'Ya existe otro culto familiar programado para ese día. Elige una fecha disponible.';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_culto_validar_fecha_disponible()
  FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_culto_validar_fecha_disponible
  ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_validar_fecha_disponible
BEFORE INSERT OR UPDATE OF empieza_en, estado
ON public.cultos_familiares_eventos
FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_validar_fecha_disponible();

NOTIFY pgrst, 'reload schema';
COMMIT;
