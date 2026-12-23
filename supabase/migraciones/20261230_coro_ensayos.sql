-- Calendario básico de ensayos del coro.

CREATE TABLE IF NOT EXISTS public.coro_ensayos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL DEFAULT 'Ensayo del coro'
    CHECK (length(btrim(titulo)) BETWEEN 2 AND 120),
  inicia_en timestamptz NOT NULL,
  termina_en timestamptz NOT NULL,
  lugar text NOT NULL CHECK (length(btrim(lugar)) BETWEEN 2 AND 240),
  notas text,
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT coro_ensayos_horario_check CHECK (termina_en > inicia_en)
);

CREATE INDEX IF NOT EXISTS coro_ensayos_organizacion_fecha_idx
  ON public.coro_ensayos (organizacion_id, inicia_en);

ALTER TABLE public.coro_ensayos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_ensayos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coro_ensayos TO authenticated;

DROP POLICY IF EXISTS coro_ensayos_leer ON public.coro_ensayos;
CREATE POLICY coro_ensayos_leer ON public.coro_ensayos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS coro_ensayos_insertar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_insertar ON public.coro_ensayos FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND creado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_ensayos_actualizar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_actualizar ON public.coro_ensayos FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (public.coral_puede_gestionar_asignaciones(organizacion_id));

DROP POLICY IF EXISTS coro_ensayos_borrar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_borrar ON public.coro_ensayos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id));
