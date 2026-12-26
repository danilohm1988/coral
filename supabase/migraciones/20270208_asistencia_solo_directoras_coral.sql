BEGIN;

CREATE OR REPLACE FUNCTION public.coral_puede_pasar_asistencia_coro(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_es_miembro_activo(p_organizacion_id)
    AND EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id = c.asignado_miembro_id
       AND m.organizacion_id = c.organizacion_id
      WHERE c.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
        AND lower(btrim(c.nombre)) = ANY (ARRAY[
          '1ra directora del coral',
          '1er directora del coral',
          'primera directora del coral',
          'primer directora del coral',
          '2da directora del coral',
          '2do directora del coral',
          'segunda directora del coral',
          'segundo directora del coral'
        ])
    );
$$;

REVOKE ALL ON FUNCTION public.coral_puede_pasar_asistencia_coro(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_pasar_asistencia_coro(uuid)
  TO authenticated;

DROP POLICY IF EXISTS coro_asistencias_leer ON public.coro_asistencias;
CREATE POLICY coro_asistencias_leer
ON public.coro_asistencias FOR SELECT TO authenticated
USING (
  public.coral_puede_pasar_asistencia_coro(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_miembros m
    WHERE m.id = coro_asistencias.organizacion_miembro_id
      AND m.organizacion_id = coro_asistencias.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

DROP POLICY IF EXISTS coro_asistencias_insertar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_insertar
ON public.coro_asistencias FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_pasar_asistencia_coro(organizacion_id)
  AND marcado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_asistencias_actualizar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_actualizar
ON public.coro_asistencias FOR UPDATE TO authenticated
USING (public.coral_puede_pasar_asistencia_coro(organizacion_id))
WITH CHECK (
  public.coral_puede_pasar_asistencia_coro(organizacion_id)
  AND marcado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_asistencias_borrar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_borrar
ON public.coro_asistencias FOR DELETE TO authenticated
USING (public.coral_puede_pasar_asistencia_coro(organizacion_id));

NOTIFY pgrst, 'reload schema';
COMMIT;
