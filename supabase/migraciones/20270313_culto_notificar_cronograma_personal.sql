BEGIN;

-- Cuando se asigna una persona directamente a un punto del programa (por
-- ejemplo, lectura central o predicación), avísale y abre el culto exacto.
-- Las personas asignadas por una comisión ya reciben su aviso propio desde
-- coral_culto_notificar_asignacion_comision.
CREATE OR REPLACE FUNCTION public.coral_culto_notificar_asignacion_programa()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_miembro_id uuid;
  v_usuario_id uuid;
  v_nuevos uuid[];
  v_titulo text;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.asignados_miembro_ids IS NOT DISTINCT FROM OLD.asignados_miembro_ids THEN
      RETURN NEW;
    END IF;

    SELECT COALESCE(array_agg(persona.miembro_id), '{}'::uuid[])
    INTO v_nuevos
    FROM unnest(COALESCE(NEW.asignados_miembro_ids, '{}'::uuid[]))
      AS persona(miembro_id)
    WHERE NOT (persona.miembro_id = ANY(
      COALESCE(OLD.asignados_miembro_ids, '{}'::uuid[])
    ));
  ELSE
    v_nuevos := COALESCE(NEW.asignados_miembro_ids, '{}'::uuid[]);
  END IF;

  SELECT e.titulo INTO v_titulo
  FROM public.cultos_familiares_eventos e
  WHERE e.id = NEW.evento_id
    AND e.organizacion_id = NEW.organizacion_id;

  FOREACH v_miembro_id IN ARRAY v_nuevos LOOP
    -- La persona ya recibirá el aviso de la comisión que hizo la asignación.
    IF EXISTS (
      SELECT 1
      FROM public.cultos_familiares_comisiones c
      WHERE c.evento_id = NEW.evento_id
        AND c.organizacion_id = NEW.organizacion_id
        AND v_miembro_id = ANY(c.asignados_miembro_ids)
    ) THEN
      CONTINUE;
    END IF;

    SELECT m.usuario_id INTO v_usuario_id
    FROM public.organizacion_miembros m
    WHERE m.id = v_miembro_id
      AND m.organizacion_id = NEW.organizacion_id
      AND m.estado = 'activo';

    IF v_usuario_id IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
      ) VALUES (
        NEW.organizacion_id,
        v_usuario_id,
        'culto_familiar',
        'Cronograma de culto familiar',
        left('Tienes una participación en "' || COALESCE(v_titulo, 'Culto familiar') ||
          '". Abre el culto para ver el cronograma y las personas asignadas.', 2000),
        '/organizacion/' || NEW.organizacion_id::text ||
          '/cultos-familiares?evento=' || NEW.evento_id::text,
        NEW.evento_id
      ) ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
    END IF;
  END LOOP;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_culto_notificar_asignacion_programa()
  FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_culto_programa_notificar_asignados
  ON public.cultos_familiares_programa;
CREATE TRIGGER coral_culto_programa_notificar_asignados
AFTER INSERT OR UPDATE OF asignados_miembro_ids
ON public.cultos_familiares_programa
FOR EACH ROW
EXECUTE FUNCTION public.coral_culto_notificar_asignacion_programa();

NOTIFY pgrst, 'reload schema';
COMMIT;
