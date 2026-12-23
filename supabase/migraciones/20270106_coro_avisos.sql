-- Avisos visibles para todos los integrantes activos del coro.
CREATE TABLE IF NOT EXISTS public.coro_avisos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 2 AND 120),
  mensaje text NOT NULL CHECK (length(btrim(mensaje)) BETWEEN 2 AND 2000),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS coro_avisos_organizacion_fecha_idx
  ON public.coro_avisos (organizacion_id, created_at DESC);

ALTER TABLE public.coro_avisos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_avisos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.coro_avisos TO authenticated;

DROP POLICY IF EXISTS coro_avisos_leer ON public.coro_avisos;
CREATE POLICY coro_avisos_leer ON public.coro_avisos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS coro_avisos_publicar ON public.coro_avisos;
CREATE POLICY coro_avisos_publicar ON public.coro_avisos FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND creado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_avisos_borrar ON public.coro_avisos;
CREATE POLICY coro_avisos_borrar ON public.coro_avisos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id));
