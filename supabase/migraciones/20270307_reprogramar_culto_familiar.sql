BEGIN;

-- El anfitrión y el titular del módulo solo pueden cambiar la fecha/hora.
REVOKE UPDATE ON public.cultos_familiares_eventos FROM authenticated;
GRANT UPDATE (empieza_en)
  ON public.cultos_familiares_eventos TO authenticated;

DROP POLICY IF EXISTS cultos_eventos_actualizar
  ON public.cultos_familiares_eventos;
CREATE POLICY cultos_eventos_actualizar
ON public.cultos_familiares_eventos
FOR UPDATE TO authenticated
USING (
  public.coral_es_titular_cultos_familiares(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_miembros anfitrion
    WHERE anfitrion.id = cultos_familiares_eventos.anfitrion_miembro_id
      AND anfitrion.organizacion_id = cultos_familiares_eventos.organizacion_id
      AND anfitrion.usuario_id = (SELECT auth.uid())
      AND anfitrion.estado = 'activo'
  )
)
WITH CHECK (
  public.coral_es_titular_cultos_familiares(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_miembros anfitrion
    WHERE anfitrion.id = cultos_familiares_eventos.anfitrion_miembro_id
      AND anfitrion.organizacion_id = cultos_familiares_eventos.organizacion_id
      AND anfitrion.usuario_id = (SELECT auth.uid())
      AND anfitrion.estado = 'activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_culto_notificar_reprogramacion()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_anfitrion_usuario_id uuid;
  v_mensaje text;
BEGIN
  IF OLD.empieza_en IS NOT DISTINCT FROM NEW.empieza_en THEN
    RETURN NEW;
  END IF;

  v_mensaje := concat_ws(E'\n',
    'El culto familiar fue reprogramado.',
    'Actividad: ' || NEW.titulo,
    'Nueva fecha y hora: ' || to_char(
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

  SELECT m.usuario_id
  INTO v_anfitrion_usuario_id
  FROM public.organizacion_miembros m
  WHERE m.id = NEW.anfitrion_miembro_id
    AND m.organizacion_id = NEW.organizacion_id
    AND m.estado = 'activo';

  IF v_anfitrion_usuario_id IS NOT NULL THEN
    INSERT INTO public.coral_notificaciones(
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    ) VALUES (
      NEW.organizacion_id,
      v_anfitrion_usuario_id,
      'culto_familiar',
      'Cambió la fecha del culto familiar en tu casa',
      left(v_mensaje, 2000),
      '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.id::text,
      NEW.id
    )
    ON CONFLICT (usuario_id, tipo, referencia_id) DO UPDATE
      SET titulo = EXCLUDED.titulo,
          mensaje = EXCLUDED.mensaje,
          ruta = EXCLUDED.ruta,
          creada_en = now(),
          leida_en = NULL,
          push_enviado_en = NULL;
  END IF;

  WITH destinatarios AS (
    SELECT c.id AS comision_id, miembro.usuario_id
    FROM public.cultos_familiares_comisiones c
    JOIN public.organizacion_cargos_directiva cargo
      ON cargo.id = c.cargo_id
     AND cargo.organizacion_id = c.organizacion_id
    JOIN public.organizacion_miembros miembro
      ON miembro.id = cargo.asignado_miembro_id
     AND miembro.organizacion_id = c.organizacion_id
     AND miembro.estado = 'activo'
    WHERE c.evento_id = NEW.id

    UNION

    SELECT c.id AS comision_id, miembro.usuario_id
    FROM public.cultos_familiares_comisiones c
    CROSS JOIN LATERAL unnest(c.asignados_miembro_ids) AS asignado(miembro_id)
    JOIN public.organizacion_miembros miembro
      ON miembro.id = asignado.miembro_id
     AND miembro.organizacion_id = c.organizacion_id
     AND miembro.estado = 'activo'
    WHERE c.evento_id = NEW.id
  )
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT NEW.organizacion_id,
    destinatario.usuario_id,
    'comision_culto',
    'Culto familiar reprogramado',
    left(v_mensaje, 2000),
    '/organizacion/' || NEW.organizacion_id::text || '/cultos-familiares?evento=' || NEW.id::text,
    destinatario.comision_id
  FROM destinatarios destinatario
  ON CONFLICT (usuario_id, tipo, referencia_id) DO UPDATE
    SET titulo = EXCLUDED.titulo,
        mensaje = EXCLUDED.mensaje,
        ruta = EXCLUDED.ruta,
        creada_en = now(),
        leida_en = NULL,
        push_enviado_en = NULL;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_culto_notificar_reprogramacion()
  FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_culto_notificar_reprogramacion
  ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_culto_notificar_reprogramacion
AFTER UPDATE OF empieza_en ON public.cultos_familiares_eventos
FOR EACH ROW
WHEN (OLD.empieza_en IS DISTINCT FROM NEW.empieza_en)
EXECUTE FUNCTION public.coral_culto_notificar_reprogramacion();

NOTIFY pgrst, 'reload schema';
COMMIT;
