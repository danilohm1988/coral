-- Permite al dueño global de Coral revisar y editar la versión publicada.
-- La app ya valida el rol; estas políticas aplican la misma restricción en la BD.

CREATE POLICY "cuestionario_preguntas_dueno_global_update"
ON public.cuestionario_preguntas
FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = auth.uid()
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = auth.uid()
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
);

CREATE POLICY "cuestionario_opciones_dueno_global_read"
ON public.cuestionario_opciones
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_versiones v ON v.id = p.version_id
    JOIN public.roles_globales rg ON rg.usuario_id = auth.uid()
    WHERE p.id = cuestionario_opciones.pregunta_id
      AND v.estado = 'publicada'
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
);

CREATE POLICY "cuestionario_opciones_dueno_global_update"
ON public.cuestionario_opciones
FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_versiones v ON v.id = p.version_id
    JOIN public.roles_globales rg ON rg.usuario_id = auth.uid()
    WHERE p.id = cuestionario_opciones.pregunta_id
      AND v.estado = 'publicada'
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.cuestionario_preguntas p
    JOIN public.cuestionario_versiones v ON v.id = p.version_id
    JOIN public.roles_globales rg ON rg.usuario_id = auth.uid()
    WHERE p.id = cuestionario_opciones.pregunta_id
      AND v.estado = 'publicada'
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  )
);

GRANT UPDATE ON public.cuestionario_preguntas TO authenticated;
GRANT UPDATE ON public.cuestionario_opciones TO authenticated;
