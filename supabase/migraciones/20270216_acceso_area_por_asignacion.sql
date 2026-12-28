-- Permite abrir un área a su titular manual y a quien quedó asignado
-- oficialmente por afinidad en el cuestionario de su organización.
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
    )
    OR EXISTS (
      WITH reciente AS (
        SELECT e.id
        FROM public.cuestionario_evaluaciones e
        JOIN public.organizacion_miembros m
          ON m.id = e.organizacion_miembro_id
         AND m.organizacion_id = e.organizacion_id
        WHERE e.organizacion_id = p_organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
          AND e.estado = 'completada'
        ORDER BY e.completada_en DESC NULLS LAST
        LIMIT 1
      ), principal AS (
        SELECT r.afinidad_codigo
        FROM public.cuestionario_resultados r
        JOIN reciente e ON e.id = r.evaluacion_id
        ORDER BY r.puntuacion DESC, r.afinidad_codigo
        LIMIT 1
      )
      SELECT 1
      FROM reciente e
      JOIN public.cuestionario_resultados r ON r.evaluacion_id = e.id
      CROSS JOIN principal p
      LEFT JOIN public.cuestionario_asignaciones_manual manual
        ON manual.evaluacion_id = e.id
      WHERE r.afinidad_codigo = upper(btrim(p_codigo))
        AND r.afinidad_codigo = COALESCE(
          manual.afinidad_codigo,
          p.afinidad_codigo
        )
    );
$$;

REVOKE ALL ON FUNCTION public.coral_puede_ver_area_servicio_modulo(uuid, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_area_servicio_modulo(uuid, text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
