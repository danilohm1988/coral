-- El liderazgo también puede crear y editar tareas de actas en borrador.
DROP POLICY IF EXISTS organizacion_acta_acuerdos_lider_insertar
  ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_lider_insertar
ON public.organizacion_acta_acuerdos FOR INSERT TO authenticated
WITH CHECK (
  public.coral_es_lider_org(organizacion_id)
  AND creado_por=(SELECT auth.uid())
  AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_acuerdos.acta_id
      AND a.organizacion_id=organizacion_acta_acuerdos.organizacion_id
      AND a.estado='borrador'
  )
);

DROP POLICY IF EXISTS organizacion_acta_acuerdos_lider_actualizar
  ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_lider_actualizar
ON public.organizacion_acta_acuerdos FOR UPDATE TO authenticated
USING (public.coral_es_lider_org(organizacion_id))
WITH CHECK (
  public.coral_es_lider_org(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_acuerdos.acta_id
      AND a.organizacion_id=organizacion_acta_acuerdos.organizacion_id
  )
);

NOTIFY pgrst, 'reload schema';
