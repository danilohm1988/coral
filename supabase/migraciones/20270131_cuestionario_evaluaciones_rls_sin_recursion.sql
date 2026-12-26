-- Evita la recursión RLS: la política de versiones no debe consultar
-- cuestionario_evaluaciones, porque la política de INSERT de evaluaciones
-- consulta las versiones publicadas.
BEGIN;

DROP POLICY IF EXISTS cuestionario_versiones_lectura
  ON public.cuestionario_versiones;

CREATE POLICY cuestionario_versiones_lectura
ON public.cuestionario_versiones
FOR SELECT TO authenticated
USING (
  -- Las versiones base son solo contenido del cuestionario, sin datos privados.
  organizacion_id IS NULL
  -- Un miembro activo puede leer versiones de su propia organización,
  -- incluso una versión anterior ligada a una evaluación en curso.
  OR (
    organizacion_id IS NOT NULL
    AND public.coral_es_miembro_activo(organizacion_id)
  )
  OR (
    organizacion_id IS NOT NULL
    AND public.coral_es_primer_lider_org(organizacion_id)
  )
  OR EXISTS (
    SELECT 1
    FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
);

NOTIFY pgrst, 'reload schema';
COMMIT;
