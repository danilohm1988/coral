-- Repertorio/cancionero por organización.

CREATE TABLE IF NOT EXISTS public.coro_canciones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 1 AND 160),
  autor text,
  tono_original text,
  letra text NOT NULL DEFAULT '',
  acordes text NOT NULL DEFAULT '',
  tonos_vocales jsonb NOT NULL DEFAULT '{}'::jsonb
    CHECK (jsonb_typeof(tonos_vocales) = 'object'),
  estado text NOT NULL DEFAULT 'en_ensayo'
    CHECK (estado IN ('en_ensayo', 'lista', 'archivada')),
  actualizado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS coro_canciones_organizacion_estado_idx
  ON public.coro_canciones (organizacion_id, estado, titulo);

ALTER TABLE public.coro_canciones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_canciones FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coro_canciones TO authenticated;

DROP POLICY IF EXISTS coro_canciones_leer ON public.coro_canciones;
CREATE POLICY coro_canciones_leer ON public.coro_canciones FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS coro_canciones_insertar ON public.coro_canciones;
CREATE POLICY coro_canciones_insertar ON public.coro_canciones FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_canciones_actualizar ON public.coro_canciones;
CREATE POLICY coro_canciones_actualizar ON public.coro_canciones FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_canciones_borrar ON public.coro_canciones;
CREATE POLICY coro_canciones_borrar ON public.coro_canciones FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id));
