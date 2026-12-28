-- Revertir el acceso operativo por afinidad al área.
-- Conserva el resultado del cuestionario y el cargo fijo de la directiva;
-- solo el titular activo del cargo puede abrir el módulo.
CREATE OR REPLACE FUNCTION public.coral_puede_ver_area_servicio_modulo(
  p_organizacion_id uuid,
  p_codigo text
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
        AND (
          upper(btrim(COALESCE(c.afinidad_codigo, ''))) = upper(btrim(p_codigo))
          OR (
            upper(btrim(p_codigo)) = 'ENS'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') IN (
              'encargado de discipulado',
              'encargado de consolidacion y nuevos convertidos'
            )
          )
          OR (
            upper(btrim(p_codigo)) = 'AYV'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') IN (
              'encargado de ayunos y vigilias',
              'encargado de ayuno y vigilia'
            )
          )
          OR (
            upper(btrim(p_codigo)) = 'INT'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de intercesion'
          )
          OR (
            upper(btrim(p_codigo)) = 'EVA'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de evangelismo'
          )
          OR (
            upper(btrim(p_codigo)) = 'LOG'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de logistica'
          )
          OR (
            upper(btrim(p_codigo)) = 'ADM'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de redes sociales'
          )
          OR (
            upper(btrim(p_codigo)) = 'DEC'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de decoracion y ambientacion'
          )
          OR (
            upper(btrim(p_codigo)) = 'MUL'
            AND translate(lower(btrim(c.nombre)), 'áéíóú', 'aeiou') =
              'encargado de multimedia y proyeccion'
          )
        )
    );
$$;

REVOKE ALL ON FUNCTION public.coral_puede_ver_area_servicio_modulo(uuid, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_area_servicio_modulo(uuid, text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
