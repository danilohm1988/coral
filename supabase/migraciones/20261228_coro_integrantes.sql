-- Primer bloque del módulo de coro: registro y seguimiento de la voz.

CREATE TABLE IF NOT EXISTS public.coro_integrantes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  organizacion_miembro_id uuid NOT NULL REFERENCES public.organizacion_miembros(id) ON DELETE CASCADE,
  voz text NOT NULL DEFAULT 'pendiente'
    CHECK (voz IN ('soprano', 'contralto', 'tenor', 'bajo', 'pendiente')),
  actualizado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organizacion_miembro_id),
  UNIQUE (organizacion_id, organizacion_miembro_id),
  CONSTRAINT coro_integrantes_membresia_organizacion_fk
    FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

ALTER TABLE public.coro_integrantes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_integrantes FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.coro_integrantes TO authenticated;

DROP POLICY IF EXISTS coro_integrantes_leer ON public.coro_integrantes;
CREATE POLICY coro_integrantes_leer ON public.coro_integrantes FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  ) OR public.coral_puede_gestionar_asignaciones(organizacion_id)
);

DROP POLICY IF EXISTS coro_integrantes_insertar ON public.coro_integrantes;
CREATE POLICY coro_integrantes_insertar ON public.coro_integrantes FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  ) OR public.coral_puede_gestionar_asignaciones(organizacion_id)
);

DROP POLICY IF EXISTS coro_integrantes_actualizar ON public.coro_integrantes;
CREATE POLICY coro_integrantes_actualizar ON public.coro_integrantes FOR UPDATE TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  ) OR public.coral_puede_gestionar_asignaciones(organizacion_id)
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  ) OR public.coral_puede_gestionar_asignaciones(organizacion_id)
);

CREATE INDEX IF NOT EXISTS coro_integrantes_organizacion_voz_idx
  ON public.coro_integrantes (organizacion_id, voz);
