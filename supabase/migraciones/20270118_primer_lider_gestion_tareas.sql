-- El primer líder es el miembro activo cuyo rol de organización es propietario.
CREATE OR REPLACE FUNCTION public.coral_es_primer_lider_org(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.organizacion_id=p_organizacion_id
      AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo'
      AND m.rol='propietario'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_es_primer_lider_org(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_primer_lider_org(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_tareas(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_puede_gestionar_secretaria(p_organizacion_id)
    OR public.coral_es_primer_lider_org(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_tareas(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_tareas(uuid) TO authenticated;

-- Reemplaza las políticas anteriores que permitían editar tareas a cualquier
-- rol de liderazgo general.
DROP POLICY IF EXISTS organizacion_acta_acuerdos_lider_insertar
  ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_lider_insertar
ON public.organizacion_acta_acuerdos FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_tareas(organizacion_id)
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
USING (public.coral_puede_gestionar_tareas(organizacion_id))
WITH CHECK (
  public.coral_puede_gestionar_tareas(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_acuerdos.acta_id
      AND a.organizacion_id=organizacion_acta_acuerdos.organizacion_id
  )
);

NOTIFY pgrst, 'reload schema';
