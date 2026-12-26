BEGIN;

ALTER TABLE public.coro_canciones
  ADD COLUMN IF NOT EXISTS archivo_pdf_path text,
  ADD COLUMN IF NOT EXISTS archivo_pdf_nombre text;

INSERT INTO storage.buckets
  (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('coro_partituras', 'coro_partituras', false, 20971520, ARRAY['application/pdf'])
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = 20971520,
    allowed_mime_types = ARRAY['application/pdf'];

DROP POLICY IF EXISTS coro_partituras_leer ON storage.objects;
CREATE POLICY coro_partituras_leer
ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'coro_partituras'
  AND public.coral_es_miembro_activo(((storage.foldername(name))[1])::uuid)
);

DROP POLICY IF EXISTS coro_partituras_subir ON storage.objects;
CREATE POLICY coro_partituras_subir
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'coro_partituras'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

DROP POLICY IF EXISTS coro_partituras_actualizar ON storage.objects;
CREATE POLICY coro_partituras_actualizar
ON storage.objects FOR UPDATE TO authenticated
USING (
  bucket_id = 'coro_partituras'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
)
WITH CHECK (
  bucket_id = 'coro_partituras'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

DROP POLICY IF EXISTS coro_partituras_eliminar ON storage.objects;
CREATE POLICY coro_partituras_eliminar
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'coro_partituras'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

NOTIFY pgrst, 'reload schema';
COMMIT;
