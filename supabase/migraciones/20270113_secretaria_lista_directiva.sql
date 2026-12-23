-- Carga de cargos y responsables para marcar asistencia en las actas.
CREATE OR REPLACE FUNCTION public.coral_secretaria_lista_directiva(p_organizacion_id uuid)
RETURNS TABLE (
  cargo_id uuid,
  cargo_nombre text,
  miembro_id uuid,
  persona_nombre text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_gestionar_secretaria(p_organizacion_id)
    AND NOT public.coral_es_lider_org(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para consultar la directiva.';
  END IF;

  RETURN QUERY
  SELECT
    c.id,
    c.nombre,
    m.id,
    COALESCE(
      NULLIF(btrim(pm.nombre_completo), ''),
      NULLIF(btrim(u.nombre), ''),
      NULLIF(btrim(u.usuario), ''),
      CASE
        WHEN m.id IS NULL THEN 'Vacante'
        ELSE 'Miembro sin nombre registrado'
      END
    )::text
  FROM public.organizacion_cargos_directiva c
  LEFT JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id
    AND m.organizacion_id=c.organizacion_id
    AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  WHERE c.organizacion_id=p_organizacion_id
  ORDER BY c.created_at, c.nombre;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_lista_directiva(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_lista_directiva(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
