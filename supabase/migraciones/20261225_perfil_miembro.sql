-- Coral: perfil de miembro completado antes del cuestionario.

CREATE TABLE IF NOT EXISTS public.perfiles_miembros (
  usuario_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nombre_completo text NOT NULL,
  fecha_nacimiento date NOT NULL,
  celular text NOT NULL,
  whatsapp text NOT NULL,
  direccion text,
  barrio text,
  distancia_iglesia text NOT NULL CHECK (distancia_iglesia IN ('cerca', 'lejos')),
  contacto_emergencia_nombre text NOT NULL,
  contacto_emergencia_parentesco text NOT NULL,
  contacto_emergencia_telefono text NOT NULL,
  alergias_medicamentos text,
  bautizado boolean NOT NULL,
  bautizado_desde date,
  asiste_desde date NOT NULL,
  foto_path text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT perfiles_miembros_bautismo_fecha_check
    CHECK (bautizado OR bautizado_desde IS NULL)
);

ALTER TABLE public.perfiles_miembros
  ADD COLUMN IF NOT EXISTS celular text;
UPDATE public.perfiles_miembros
SET celular = COALESCE(celular, whatsapp, '')
WHERE celular IS NULL;
ALTER TABLE public.perfiles_miembros
  ALTER COLUMN celular SET NOT NULL;

ALTER TABLE public.perfiles_miembros ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.perfiles_miembros FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.perfiles_miembros TO authenticated;

DROP POLICY IF EXISTS coral_perfil_propio_leer ON public.perfiles_miembros;
CREATE POLICY coral_perfil_propio_leer
ON public.perfiles_miembros FOR SELECT TO authenticated
USING (usuario_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS coral_perfil_lider_leer ON public.perfiles_miembros;
CREATE POLICY coral_perfil_lider_leer
ON public.perfiles_miembros FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.usuario_id = perfiles_miembros.usuario_id
      AND m.estado = 'activo'
      AND public.coral_puede_gestionar_asignaciones(m.organizacion_id)
  )
);

DROP POLICY IF EXISTS coral_perfil_propio_insertar ON public.perfiles_miembros;
CREATE POLICY coral_perfil_propio_insertar
ON public.perfiles_miembros FOR INSERT TO authenticated
WITH CHECK (usuario_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS coral_perfil_propio_actualizar ON public.perfiles_miembros;
CREATE POLICY coral_perfil_propio_actualizar
ON public.perfiles_miembros FOR UPDATE TO authenticated
USING (usuario_id = (SELECT auth.uid()))
WITH CHECK (usuario_id = (SELECT auth.uid()));

INSERT INTO storage.buckets (id, name, public)
VALUES ('coral_fotos_miembros', 'coral_fotos_miembros', false)
ON CONFLICT (id) DO UPDATE SET public = false;

DROP POLICY IF EXISTS coral_foto_miembro_leer ON storage.objects;
CREATE POLICY coral_foto_miembro_leer
ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'coral_fotos_miembros'
  AND (
    split_part(name, '/', 1) = (SELECT auth.uid())::text
    OR EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.usuario_id::text = split_part(storage.objects.name, '/', 1)
        AND m.estado = 'activo'
        AND public.coral_puede_gestionar_asignaciones(m.organizacion_id)
    )
  )
);

DROP POLICY IF EXISTS coral_foto_miembro_insertar ON storage.objects;
CREATE POLICY coral_foto_miembro_insertar
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'coral_fotos_miembros'
  AND split_part(name, '/', 1) = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS coral_foto_miembro_actualizar ON storage.objects;
CREATE POLICY coral_foto_miembro_actualizar
ON storage.objects FOR UPDATE TO authenticated
USING (
  bucket_id = 'coral_fotos_miembros'
  AND split_part(name, '/', 1) = (SELECT auth.uid())::text
)
WITH CHECK (
  bucket_id = 'coral_fotos_miembros'
  AND split_part(name, '/', 1) = (SELECT auth.uid())::text
);

DROP POLICY IF EXISTS coral_foto_miembro_borrar ON storage.objects;
CREATE POLICY coral_foto_miembro_borrar
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'coral_fotos_miembros'
  AND split_part(name, '/', 1) = (SELECT auth.uid())::text
);
