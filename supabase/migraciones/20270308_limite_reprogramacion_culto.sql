BEGIN;

ALTER TABLE public.cultos_familiares_eventos
  ADD COLUMN IF NOT EXISTS reprogramaciones smallint NOT NULL DEFAULT 0;

ALTER TABLE public.cultos_familiares_eventos
  DROP CONSTRAINT IF EXISTS cultos_familiares_evento_reprogramaciones_check,
  ADD CONSTRAINT cultos_familiares_evento_reprogramaciones_check
    CHECK (reprogramaciones BETWEEN 0 AND 1);

CREATE OR REPLACE FUNCTION public.coral_culto_validar_limite_reprogramacion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF OLD.empieza_en IS NOT DISTINCT FROM NEW.empieza_en THEN
    RETURN NEW;
  END IF;

  IF OLD.estado <> 'programado' THEN
    RAISE EXCEPTION
      'Solo se puede reprogramar un culto que sigue programado.';
  END IF;

  IF OLD.reprogramaciones >= 1 THEN
    RAISE EXCEPTION
      'Este culto ya se reprogramó una vez. Coordina otro anfitrión.';
  END IF;

  IF statement_timestamp() > OLD.empieza_en - interval '7 days' THEN
    RAISE EXCEPTION
      'El plazo para reprogramar cerró una semana antes del culto. Coordina otro anfitrión.';
  END IF;

  IF NEW.empieza_en < statement_timestamp() + interval '7 days' THEN
    RAISE EXCEPTION
      'La nueva fecha debe quedar al menos una semana adelante.';
  END IF;

  NEW.reprogramaciones := OLD.reprogramaciones + 1;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_culto_validar_limite_reprogramacion()
  FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_culto_validar_limite_reprogramacion
  ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_validar_limite_reprogramacion
BEFORE UPDATE OF empieza_en ON public.cultos_familiares_eventos
FOR EACH ROW
WHEN (OLD.empieza_en IS DISTINCT FROM NEW.empieza_en)
EXECUTE FUNCTION public.coral_culto_validar_limite_reprogramacion();

NOTIFY pgrst, 'reload schema';
COMMIT;
