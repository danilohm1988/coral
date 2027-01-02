BEGIN;

-- El curso compartido solo muestra grupos donde el miembro está inscrito.
DROP POLICY IF EXISTS discipulado_grupos_leer ON public.discipulado_grupos;
CREATE POLICY discipulado_grupos_leer ON public.discipulado_grupos
FOR SELECT TO authenticated
USING (
  public.coral_discipulado_puede_gestionar(organizacion_id)
  OR public.coral_discipulado_es_participante(
    organizacion_id,id
  )
);

-- Solo el encargado/equipo asignado puede agregar o quitar personas de los grupos.
DROP POLICY IF EXISTS discipulado_grupo_unirse ON public.discipulado_grupo_miembros;
DROP POLICY IF EXISTS discipulado_grupo_salir ON public.discipulado_grupo_miembros;

DROP POLICY IF EXISTS discipulado_sesiones_leer ON public.discipulado_sesiones;
CREATE POLICY discipulado_sesiones_leer ON public.discipulado_sesiones
FOR SELECT TO authenticated
USING (
  public.coral_discipulado_puede_gestionar(organizacion_id)
  OR public.coral_discipulado_es_participante(organizacion_id,grupo_id)
);

DROP POLICY IF EXISTS discipulado_asistencias_leer ON public.discipulado_asistencias;
CREATE POLICY discipulado_asistencias_leer ON public.discipulado_asistencias
FOR SELECT TO authenticated
USING (
  public.coral_discipulado_puede_gestionar(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.discipulado_sesiones s
    WHERE s.id=discipulado_asistencias.sesion_id
      AND s.organizacion_id=discipulado_asistencias.organizacion_id
      AND public.coral_discipulado_es_participante(
        s.organizacion_id,s.grupo_id
      )
  )
);

DROP POLICY IF EXISTS discipulado_avances_leer ON public.discipulado_avances;
CREATE POLICY discipulado_avances_leer ON public.discipulado_avances
FOR SELECT TO authenticated
USING (
  public.coral_discipulado_puede_gestionar(organizacion_id)
  OR (
    EXISTS (
      SELECT 1
      FROM public.discipulado_grupo_miembros gm
      JOIN public.organizacion_miembros m
        ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id
      WHERE gm.organizacion_id=discipulado_avances.organizacion_id
        AND gm.grupo_id=discipulado_avances.grupo_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    )
    AND EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=discipulado_avances.miembro_id
        AND m.organizacion_id=discipulado_avances.organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    )
  )
);

COMMIT;

BEGIN;
CREATE OR REPLACE FUNCTION public.coral_discipulado_participantes_visibles(
  p_organizacion_id uuid
) RETURNS TABLE (grupo_id uuid,miembro_id uuid,nombre text,rol text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT gm.grupo_id,gm.miembro_id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro'),gm.rol
  FROM public.discipulado_grupo_miembros gm
  JOIN public.organizacion_miembros m
    ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE gm.organizacion_id=p_organizacion_id
    AND (
      public.coral_discipulado_puede_gestionar(p_organizacion_id)
      OR public.coral_discipulado_es_participante(p_organizacion_id,gm.grupo_id)
    )
  ORDER BY gm.grupo_id,pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_participantes_visibles(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_participantes_visibles(uuid) TO authenticated;

COMMIT;
