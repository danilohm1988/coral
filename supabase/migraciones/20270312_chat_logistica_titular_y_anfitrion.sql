-- El chat privado del culto queda reservado al anfitrión y al titular actual
-- de Logística. Ser integrante de la comisión o encargado del culto no concede
-- acceso por sí solo.
CREATE OR REPLACE FUNCTION public.coral_culto_puede_chatear_logistica(
  p_organizacion_id uuid,
  p_evento_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.cultos_familiares_eventos e
    JOIN public.organizacion_miembros anfitrion
      ON anfitrion.id=e.anfitrion_miembro_id
     AND anfitrion.organizacion_id=e.organizacion_id
    WHERE e.id=p_evento_id
      AND e.organizacion_id=p_organizacion_id
      AND anfitrion.usuario_id=(SELECT auth.uid())
      AND anfitrion.estado='activo'
  ) OR EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id
     AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND c.id IN (
        SELECT cc.cargo_id
        FROM public.cultos_familiares_comisiones cc
        WHERE cc.evento_id=p_evento_id
          AND cc.organizacion_id=p_organizacion_id
          AND cc.codigo='LOG'
      )
      AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou')='encargado de logistica'
      AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_puede_chatear_logistica(uuid,uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
