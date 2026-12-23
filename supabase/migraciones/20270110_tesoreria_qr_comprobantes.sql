-- Forma de pago y comprobantes privados para ingresos y gastos por QR.
ALTER TABLE public.tesoreria_movimientos
  ADD COLUMN IF NOT EXISTS forma_pago text NOT NULL DEFAULT 'efectivo';
ALTER TABLE public.tesoreria_movimientos
  ADD COLUMN IF NOT EXISTS comprobante_path text;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_movimientos'::regclass
      AND conname='tesoreria_movimientos_forma_pago_check'
  ) THEN
    ALTER TABLE public.tesoreria_movimientos
      ADD CONSTRAINT tesoreria_movimientos_forma_pago_check
      CHECK (forma_pago IN ('efectivo','qr'));
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_movimientos'::regclass
      AND conname='tesoreria_movimientos_comprobante_qr_check'
  ) THEN
    ALTER TABLE public.tesoreria_movimientos
      ADD CONSTRAINT tesoreria_movimientos_comprobante_qr_check
      CHECK (
        (forma_pago='efectivo' AND comprobante_path IS NULL)
        OR (forma_pago='qr' AND comprobante_path IS NOT NULL)
      );
  END IF;
END $$;

GRANT INSERT (forma_pago, comprobante_path)
  ON public.tesoreria_movimientos TO authenticated;
GRANT UPDATE (forma_pago, comprobante_path)
  ON public.tesoreria_movimientos TO authenticated;

CREATE TABLE IF NOT EXISTS public.tesoreria_configuracion (
  organizacion_id uuid PRIMARY KEY
    REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  qr_recepcion_path text,
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tesoreria_configuracion ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_configuracion FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.tesoreria_configuracion TO authenticated;
DROP POLICY IF EXISTS tesoreria_configuracion_leer ON public.tesoreria_configuracion;
CREATE POLICY tesoreria_configuracion_leer ON public.tesoreria_configuracion
FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS tesoreria_configuracion_insertar ON public.tesoreria_configuracion;
CREATE POLICY tesoreria_configuracion_insertar ON public.tesoreria_configuracion
FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_tesoreria(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
);
DROP POLICY IF EXISTS tesoreria_configuracion_actualizar ON public.tesoreria_configuracion;
CREATE POLICY tesoreria_configuracion_actualizar ON public.tesoreria_configuracion
FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_tesoreria(organizacion_id))
WITH CHECK (
  public.coral_puede_gestionar_tesoreria(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
);

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'tesoreria_comprobantes',
  'tesoreria_comprobantes',
  false,
  8388608,
  ARRAY['image/jpeg','image/png','image/webp']::text[]
)
ON CONFLICT (id) DO UPDATE SET
  public=false,
  file_size_limit=EXCLUDED.file_size_limit,
  allowed_mime_types=EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS tesoreria_comprobantes_leer ON storage.objects;
CREATE POLICY tesoreria_comprobantes_leer ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id='tesoreria_comprobantes'
  AND (
    public.coral_puede_ver_tesoreria(split_part(name,'/',1)::uuid)
    OR (
      split_part(name,'/',2)='qr_recepcion'
      AND public.coral_es_miembro_activo(split_part(name,'/',1)::uuid)
    )
  )
);

DROP POLICY IF EXISTS tesoreria_comprobantes_subir ON storage.objects;
CREATE POLICY tesoreria_comprobantes_subir ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id='tesoreria_comprobantes'
  AND public.coral_puede_gestionar_tesoreria(split_part(name,'/',1)::uuid)
);

DROP POLICY IF EXISTS tesoreria_comprobantes_actualizar ON storage.objects;
CREATE POLICY tesoreria_comprobantes_actualizar ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id='tesoreria_comprobantes'
  AND public.coral_puede_gestionar_tesoreria(split_part(name,'/',1)::uuid)
)
WITH CHECK (
  bucket_id='tesoreria_comprobantes'
  AND public.coral_puede_gestionar_tesoreria(split_part(name,'/',1)::uuid)
);

DROP POLICY IF EXISTS tesoreria_comprobantes_eliminar ON storage.objects;
CREATE POLICY tesoreria_comprobantes_eliminar ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id='tesoreria_comprobantes'
  AND public.coral_puede_gestionar_tesoreria(split_part(name,'/',1)::uuid)
);
