-- Conserva la tercera directora del coral y elimina el cargo masculino
-- duplicado, si existe, en las organizaciones.
BEGIN;

DELETE FROM public.organizacion_cargos_directiva
WHERE translate(lower(btrim(nombre)), 'áéíóúü', 'aeiouu') = ANY (ARRAY[
  '3er director del coral',
  '3ero director del coral',
  'tercer director del coral',
  'tercero director del coral'
]);

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_integrantes_coro(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_puede_gestionar_modulo(p_organizacion_id, 'coro')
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
          'coro_integrantes' = ANY(COALESCE(c.permisos, ARRAY[]::text[]))
          OR translate(lower(btrim(c.nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
            '3era directora del coral',
            '3ra directora del coral',
            '3er directora del coral',
            'tercera directora del coral',
            'tercer directora del coral'
          ])
        )
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_integrantes_coro(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_integrantes_coro(uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
