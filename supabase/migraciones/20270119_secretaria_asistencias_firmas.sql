-- Secretaría: registro de asistencia por cargo y firma electrónica autenticada.
CREATE TABLE IF NOT EXISTS public.organizacion_acta_asistencias (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  cargo_nombre text NOT NULL CHECK (length(btrim(cargo_nombre)) BETWEEN 2 AND 100),
  miembro_nombre text NOT NULL CHECK (length(btrim(miembro_nombre)) BETWEEN 2 AND 160),
  estado text NOT NULL DEFAULT 'sin_registro'
    CHECK (estado IN ('sin_registro','presente','ausente','justificada')),
  motivo text CHECK (motivo IS NULL OR length(motivo) <= 1000),
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_acta_asistencia_unica UNIQUE (acta_id, cargo_id),
  CONSTRAINT organizacion_acta_asistencia_motivo_check CHECK (
    estado <> 'justificada' OR length(btrim(COALESCE(motivo,''))) >= 3
  )
);
CREATE INDEX IF NOT EXISTS organizacion_acta_asistencias_acta_idx
  ON public.organizacion_acta_asistencias(acta_id, estado);

ALTER TABLE public.organizacion_acta_asistencias ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_acta_asistencias FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.organizacion_acta_asistencias TO authenticated;

DROP POLICY IF EXISTS organizacion_acta_asistencias_leer
  ON public.organizacion_acta_asistencias;
CREATE POLICY organizacion_acta_asistencias_leer
ON public.organizacion_acta_asistencias FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));

DROP POLICY IF EXISTS organizacion_acta_asistencias_escribir
  ON public.organizacion_acta_asistencias;
CREATE POLICY organizacion_acta_asistencias_escribir
ON public.organizacion_acta_asistencias FOR ALL TO authenticated
USING (
  public.coral_puede_gestionar_tareas(organizacion_id)
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_asistencias.acta_id
      AND a.organizacion_id=organizacion_acta_asistencias.organizacion_id
      AND a.estado='borrador'
  )
)
WITH CHECK (
  public.coral_puede_gestionar_tareas(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_asistencias.acta_id
      AND a.organizacion_id=organizacion_acta_asistencias.organizacion_id
      AND a.estado='borrador'
  )
  AND EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    WHERE c.id=organizacion_acta_asistencias.cargo_id
      AND c.organizacion_id=organizacion_acta_asistencias.organizacion_id
      AND c.asignado_miembro_id=organizacion_acta_asistencias.miembro_id
  )
);

-- La firma es una imagen manuscrita vinculada a una sesión autenticada y a
-- la versión aprobada del acta. Los registros no se pueden editar ni borrar.
CREATE TABLE IF NOT EXISTS public.organizacion_acta_firmas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  rol_firmante text NOT NULL CHECK (rol_firmante IN ('secretaria','lider')),
  firmante_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  nombre_firmante text NOT NULL CHECK (length(btrim(nombre_firmante)) BETWEEN 2 AND 160),
  storage_path text NOT NULL UNIQUE,
  firmada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_acta_firma_por_rol_unica UNIQUE (acta_id, rol_firmante)
);
CREATE INDEX IF NOT EXISTS organizacion_acta_firmas_acta_idx
  ON public.organizacion_acta_firmas(acta_id, firmada_en);

ALTER TABLE public.organizacion_acta_firmas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_acta_firmas FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.organizacion_acta_firmas TO authenticated;

DROP POLICY IF EXISTS organizacion_acta_firmas_leer
  ON public.organizacion_acta_firmas;
CREATE POLICY organizacion_acta_firmas_leer
ON public.organizacion_acta_firmas FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));

DROP POLICY IF EXISTS organizacion_acta_firmas_insertar
  ON public.organizacion_acta_firmas;
CREATE POLICY organizacion_acta_firmas_insertar
ON public.organizacion_acta_firmas FOR INSERT TO authenticated
WITH CHECK (
  firmante_id=(SELECT auth.uid())
  AND (
    (rol_firmante='secretaria'
      AND public.coral_puede_gestionar_secretaria(organizacion_id))
    OR (rol_firmante='lider'
      AND public.coral_es_primer_lider_org(organizacion_id))
  )
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_firmas.acta_id
      AND a.organizacion_id=organizacion_acta_firmas.organizacion_id
      AND a.estado='aprobada'
  )
  AND EXISTS (
    SELECT 1 FROM storage.objects o
    WHERE o.bucket_id='coral_firmas_actas'
      AND o.name=organizacion_acta_firmas.storage_path
  )
);

INSERT INTO storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
VALUES ('coral_firmas_actas','coral_firmas_actas',false,1048576,
  ARRAY['image/png']::text[])
ON CONFLICT (id) DO UPDATE SET public=false,file_size_limit=1048576,
  allowed_mime_types=ARRAY['image/png']::text[];

DROP POLICY IF EXISTS coral_firmas_actas_leer ON storage.objects;
CREATE POLICY coral_firmas_actas_leer ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id='coral_firmas_actas'
  AND public.coral_puede_ver_secretaria(split_part(name,'/',1)::uuid)
);

DROP POLICY IF EXISTS coral_firmas_actas_subir ON storage.objects;
CREATE POLICY coral_firmas_actas_subir ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id='coral_firmas_actas'
  AND split_part(name,'/',4)=(SELECT auth.uid())::text
  AND (
    (split_part(name,'/',3)='secretaria'
      AND public.coral_puede_gestionar_secretaria(split_part(name,'/',1)::uuid))
    OR (split_part(name,'/',3)='lider'
      AND public.coral_es_primer_lider_org(split_part(name,'/',1)::uuid))
  )
  AND EXISTS (
    SELECT 1 FROM public.organizacion_actas a
    WHERE a.id::text=split_part(name,'/',2)
      AND a.organizacion_id=split_part(name,'/',1)::uuid
      AND a.estado='aprobada'
  )
);

NOTIFY pgrst, 'reload schema';
