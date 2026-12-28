-- Elimina la pantalla genérica de áreas de servicio. Los titulares acceden
-- al módulo desde su cargo asignado en la mesa directiva.
DROP FUNCTION IF EXISTS public.coral_puede_ver_area_servicio_modulo(uuid, text);

-- El módulo interno del coral no se hereda por ser propietario.
-- Para abrirlo se requiere titularidad en un cargo con permiso de coral.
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
  SELECT CASE
    WHEN lower(btrim(COALESCE(p_modulo, ''))) = 'coro' THEN EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id = c.asignado_miembro_id
       AND m.organizacion_id = c.organizacion_id
      WHERE c.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
        AND 'coro' = ANY(COALESCE(c.permisos, ARRAY[]::text[]))
    )
    ELSE public.coral_es_admin_organizacion(p_organizacion_id)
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
  END;
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_modulo(uuid, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_modulo(uuid, text)
  TO authenticated;

-- La Secretaría también queda reservada a sus titulares designados.
CREATE OR REPLACE FUNCTION public.coral_puede_ver_secretaria(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_puede_gestionar_secretaria(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_secretaria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_secretaria(uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
