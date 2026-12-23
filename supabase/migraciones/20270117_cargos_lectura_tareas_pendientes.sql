-- Todos los titulares de cargos y sus apoyos pueden consultar las tareas.
CREATE OR REPLACE FUNCTION public.coral_puede_ver_tareas(p_organizacion_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_puede_ver_secretaria(p_organizacion_id)
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_miembros m
      WHERE m.organizacion_id=p_organizacion_id
        AND m.usuario_id=(SELECT auth.uid())
        AND m.estado='activo'
        AND (
          EXISTS (
            SELECT 1 FROM public.organizacion_cargos_directiva c
            WHERE c.organizacion_id=p_organizacion_id
              AND c.asignado_miembro_id=m.id
          )
          OR EXISTS (
            SELECT 1 FROM public.organizacion_cargo_apoyos ca
            WHERE ca.organizacion_id=p_organizacion_id
              AND ca.organizacion_miembro_id=m.id
          )
        )
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_tareas(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_tareas(uuid) TO authenticated;

DROP POLICY IF EXISTS organizacion_acta_acuerdos_cargos_leer
  ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_cargos_leer
ON public.organizacion_acta_acuerdos FOR SELECT TO authenticated
USING (public.coral_puede_ver_tareas(organizacion_id));

-- Devuelve la tarea y el título/fecha del acta sin conceder a cargos acceso
-- general a todo el contenido de las actas.
CREATE OR REPLACE FUNCTION public.coral_secretaria_lista_tareas(
  p_organizacion_id uuid
) RETURNS TABLE (
  id uuid,
  acta_id uuid,
  acta_titulo text,
  acta_fecha date,
  descripcion text,
  responsable text,
  fecha_limite date,
  estado text,
  created_at timestamptz
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_ver_tareas(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para consultar las tareas de esta organización.';
  END IF;

  RETURN QUERY
  SELECT t.id, t.acta_id, a.titulo, a.fecha_reunion,
         t.descripcion, t.responsable, t.fecha_limite, t.estado, t.created_at
  FROM public.organizacion_acta_acuerdos t
  JOIN public.organizacion_actas a ON a.id=t.acta_id
  WHERE t.organizacion_id=p_organizacion_id
  ORDER BY (t.estado='pendiente') DESC, t.fecha_limite NULLS LAST, t.created_at DESC;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_lista_tareas(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_lista_tareas(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
