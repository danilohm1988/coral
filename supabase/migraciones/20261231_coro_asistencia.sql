-- Asistencia manual por ensayo. El origen también permite integrar QR después.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.coro_ensayos'::regclass
      AND conname = 'coro_ensayos_id_organizacion_key'
  ) AND to_regclass('public.coro_ensayos_id_organizacion_key') IS NULL THEN
    ALTER TABLE public.coro_ensayos
      ADD CONSTRAINT coro_ensayos_id_organizacion_key
      UNIQUE (id, organizacion_id);
  END IF;
END;
$$;

CREATE TABLE IF NOT EXISTS public.coro_asistencias (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL,
  ensayo_id uuid NOT NULL,
  organizacion_miembro_id uuid NOT NULL,
  estado text NOT NULL DEFAULT 'presente'
    CHECK (estado IN ('presente', 'ausente', 'justificado')),
  origen text NOT NULL DEFAULT 'manual'
    CHECK (origen IN ('manual', 'qr')),
  marcado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (ensayo_id, organizacion_miembro_id),
  CONSTRAINT coro_asistencias_ensayo_organizacion_fk
    FOREIGN KEY (ensayo_id, organizacion_id)
    REFERENCES public.coro_ensayos(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT coro_asistencias_membresia_organizacion_fk
    FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS coro_asistencias_organizacion_ensayo_idx
  ON public.coro_asistencias (organizacion_id, ensayo_id);

ALTER TABLE public.coro_asistencias ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_asistencias FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coro_asistencias TO authenticated;

DROP POLICY IF EXISTS coro_asistencias_leer ON public.coro_asistencias;
CREATE POLICY coro_asistencias_leer ON public.coro_asistencias FOR SELECT TO authenticated
USING (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_asistencias.organizacion_miembro_id
      AND m.organizacion_id = coro_asistencias.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

DROP POLICY IF EXISTS coro_asistencias_insertar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_insertar ON public.coro_asistencias FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND marcado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_asistencias_actualizar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_actualizar ON public.coro_asistencias FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND marcado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_asistencias_borrar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_borrar ON public.coro_asistencias FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id));
