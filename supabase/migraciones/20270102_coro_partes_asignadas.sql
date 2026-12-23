-- Asignación de solistas/partes y estado de preparación para cada canción.

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.coro_canciones'::regclass
      AND conname = 'coro_canciones_id_organizacion_key'
  ) AND to_regclass('public.coro_canciones_id_organizacion_key') IS NULL THEN
    ALTER TABLE public.coro_canciones
      ADD CONSTRAINT coro_canciones_id_organizacion_key
      UNIQUE (id, organizacion_id);
  END IF;
END;
$$;

CREATE TABLE IF NOT EXISTS public.coro_cancion_partes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL,
  cancion_id uuid NOT NULL,
  organizacion_miembro_id uuid NOT NULL,
  parte text NOT NULL
    CHECK (parte IN ('solista', 'soprano', 'contralto', 'tenor', 'bajo', 'instrumento')),
  estado_preparacion text NOT NULL DEFAULT 'pendiente'
    CHECK (estado_preparacion IN ('pendiente', 'ensayando', 'lista')),
  nota text,
  actualizado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (cancion_id, organizacion_miembro_id),
  CONSTRAINT coro_cancion_partes_cancion_org_fk
    FOREIGN KEY (cancion_id, organizacion_id)
    REFERENCES public.coro_canciones(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT coro_cancion_partes_membresia_org_fk
    FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS coro_cancion_partes_organizacion_cancion_idx
  ON public.coro_cancion_partes (organizacion_id, cancion_id);

ALTER TABLE public.coro_cancion_partes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_cancion_partes FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coro_cancion_partes TO authenticated;

DROP POLICY IF EXISTS coro_cancion_partes_leer ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_leer ON public.coro_cancion_partes FOR SELECT TO authenticated
USING (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_cancion_partes.organizacion_miembro_id
      AND m.organizacion_id = coro_cancion_partes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

DROP POLICY IF EXISTS coro_cancion_partes_insertar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_insertar ON public.coro_cancion_partes FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_cancion_partes_actualizar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_actualizar ON public.coro_cancion_partes FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (
  public.coral_puede_gestionar_asignaciones(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_cancion_partes_borrar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_borrar ON public.coro_cancion_partes FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id));
