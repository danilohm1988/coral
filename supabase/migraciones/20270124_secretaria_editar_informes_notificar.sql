-- Permite corregir el contenido de un informe propio mientras su acta siga
-- en borrador y avisa a Secretaría cuando llega un informe nuevo.

GRANT UPDATE (contenido)
  ON public.organizacion_acta_informes_cargos TO authenticated;

DROP POLICY IF EXISTS organizacion_acta_informes_corregir
  ON public.organizacion_acta_informes_cargos;
CREATE POLICY organizacion_acta_informes_corregir
ON public.organizacion_acta_informes_cargos FOR UPDATE TO authenticated
USING (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.organizacion_actas a
    JOIN public.organizacion_cargos_directiva c
      ON c.id=organizacion_acta_informes_cargos.cargo_id
     AND c.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
    JOIN public.organizacion_miembros m
      ON m.id=organizacion_acta_informes_cargos.miembro_id
     AND m.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
    WHERE a.id=organizacion_acta_informes_cargos.acta_id
      AND a.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
      AND a.estado='borrador'
      AND c.asignado_miembro_id=m.id
      AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo'
  )
)
WITH CHECK (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.organizacion_actas a
    JOIN public.organizacion_cargos_directiva c
      ON c.id=organizacion_acta_informes_cargos.cargo_id
     AND c.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
    JOIN public.organizacion_miembros m
      ON m.id=organizacion_acta_informes_cargos.miembro_id
     AND m.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
    WHERE a.id=organizacion_acta_informes_cargos.acta_id
      AND a.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
      AND a.estado='borrador'
      AND c.asignado_miembro_id=m.id
      AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo'
  )
);

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check
  CHECK (tipo IN ('tarea_asignada','mensaje_organizacion','informe_secretaria'));

CREATE OR REPLACE FUNCTION public.coral_notificar_informe_secretaria()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT DISTINCT
         NEW.organizacion_id,
         m.usuario_id,
         'informe_secretaria',
         'Nuevo informe para Secretaría',
         left(
           'La cartera ' || NEW.cargo_nombre || ' envió su informe para el acta "' ||
           a.titulo || '".',
           2000
         ),
         '/organizacion/' || NEW.organizacion_id::text || '/secretaria',
         NEW.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id
   AND m.organizacion_id=c.organizacion_id
  JOIN public.organizacion_actas a
    ON a.id=NEW.acta_id
   AND a.organizacion_id=NEW.organizacion_id
  WHERE c.organizacion_id=NEW.organizacion_id
    AND m.estado='activo'
    AND m.usuario_id<>NEW.enviado_por
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'secretaria 1','secretaria 2','secretario 1','secretario 2'
    )
  ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_notificar_informe_secretaria() FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_notificar_informe_enviado
  ON public.organizacion_acta_informes_cargos;
CREATE TRIGGER coral_notificar_informe_enviado
AFTER INSERT ON public.organizacion_acta_informes_cargos
FOR EACH ROW EXECUTE FUNCTION public.coral_notificar_informe_secretaria();

NOTIFY pgrst, 'reload schema';
