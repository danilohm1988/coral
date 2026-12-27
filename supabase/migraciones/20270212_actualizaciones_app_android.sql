BEGIN;

CREATE TABLE IF NOT EXISTS public.coral_versiones_app (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  plataforma text NOT NULL CHECK (plataforma IN ('android', 'ios', 'web')),
  version_nombre text NOT NULL,
  version_codigo integer NOT NULL CHECK (version_codigo > 0),
  enlace_descarga text,
  notas text NOT NULL DEFAULT '',
  activa boolean NOT NULL DEFAULT true,
  publicada_en timestamptz NOT NULL DEFAULT now(),
  UNIQUE (plataforma, version_codigo)
);

CREATE INDEX IF NOT EXISTS coral_versiones_app_publicadas_idx
  ON public.coral_versiones_app (plataforma, activa, version_codigo DESC);

ALTER TABLE public.coral_versiones_app ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coral_versiones_app FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.coral_versiones_app TO authenticated;

DROP POLICY IF EXISTS coral_versiones_app_leer ON public.coral_versiones_app;
CREATE POLICY coral_versiones_app_leer
ON public.coral_versiones_app
FOR SELECT TO authenticated
USING (activa);

INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
) VALUES (
  'coral_actualizaciones',
  'coral_actualizaciones',
  true,
  104857600,
  ARRAY['application/vnd.android.package-archive']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 104857600,
  allowed_mime_types = ARRAY['application/vnd.android.package-archive'];

NOTIFY pgrst, 'reload schema';
COMMIT;
