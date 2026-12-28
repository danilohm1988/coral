-- Distingue al propietario/administrador principal de los líderes de cargo.
-- Solo propietario/administrador recibe acceso general; los demás acceden
-- a los módulos incluidos en sus cargos o apoyos asignados.
CREATE OR REPLACE FUNCTION public.coral_es_admin_organizacion(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_admin boolean := false;
  v_admin_legacy boolean := false;
BEGIN
  IF to_regclass('public.organizacion_miembro_roles') IS NOT NULL
     AND to_regclass('public.organizacion_roles') IS NOT NULL THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        JOIN public.organizacion_miembro_roles mr
          ON mr.organizacion_miembro_id = m.id
         AND mr.organizacion_id = m.organizacion_id
        JOIN public.organizacion_roles r ON r.id = mr.rol_id
        WHERE m.organizacion_id = $1
          AND m.usuario_id = $2
          AND m.estado = 'activo'
          AND r.codigo IN ('propietario', 'administrador')
      )
    $consulta$ INTO v_admin USING p_organizacion_id, (SELECT auth.uid());
  END IF;

  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'organizacion_miembros'
      AND column_name = 'rol'
  ) THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        WHERE m.organizacion_id = $1
          AND m.usuario_id = $2
          AND m.estado = 'activo'
          AND m.rol IN ('propietario', 'administrador')
      )
    $consulta$ INTO v_admin_legacy USING p_organizacion_id, (SELECT auth.uid());
  END IF;
  RETURN v_admin OR v_admin_legacy;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_es_admin_organizacion(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_admin_organizacion(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_modulo(
  p_organizacion_id uuid,
  p_modulo text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_es_admin_organizacion(p_organizacion_id)
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id = c.asignado_miembro_id
       AND m.organizacion_id = c.organizacion_id
      WHERE c.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
        AND p_modulo = ANY(COALESCE(c.permisos, ARRAY[]::text[]))
    )
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargo_apoyos a
      JOIN public.organizacion_miembros m
        ON m.id = a.organizacion_miembro_id
       AND m.organizacion_id = a.organizacion_id
      WHERE a.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
        AND p_modulo = ANY(COALESCE(a.permisos, ARRAY[]::text[]))
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_modulo(uuid, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_modulo(uuid, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_ver_secretaria(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_es_admin_organizacion(p_organizacion_id)
    OR public.coral_puede_gestionar_secretaria(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_secretaria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_secretaria(uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
