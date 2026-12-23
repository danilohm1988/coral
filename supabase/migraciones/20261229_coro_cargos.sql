-- Asignación de director y subdirector dentro de cada organización.

ALTER TABLE public.coro_integrantes
  ADD COLUMN IF NOT EXISTS cargo text NOT NULL DEFAULT 'integrante';

ALTER TABLE public.coro_integrantes
  DROP CONSTRAINT IF EXISTS coro_integrantes_cargo_check;
ALTER TABLE public.coro_integrantes
  ADD CONSTRAINT coro_integrantes_cargo_check
  CHECK (cargo IN ('integrante', 'director', 'subdirector'));

CREATE UNIQUE INDEX IF NOT EXISTS coro_un_director_por_organizacion
  ON public.coro_integrantes (organizacion_id)
  WHERE cargo = 'director';

CREATE UNIQUE INDEX IF NOT EXISTS coro_un_subdirector_por_organizacion
  ON public.coro_integrantes (organizacion_id)
  WHERE cargo = 'subdirector';

CREATE OR REPLACE FUNCTION public.coral_asignar_cargo_coro(
  p_organizacion_id uuid,
  p_organizacion_miembro_id uuid,
  p_cargo text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;
  IF p_cargo IS NULL OR p_cargo NOT IN ('integrante', 'director', 'subdirector') THEN
    RAISE EXCEPTION 'El cargo seleccionado no es válido.';
  END IF;
  IF NOT public.coral_puede_gestionar_asignaciones(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para asignar cargos del coro.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = p_organizacion_miembro_id
      AND m.organizacion_id = p_organizacion_id
      AND m.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'El integrante no pertenece a esta organización o no está activo.';
  END IF;

  -- Liberar primero el cargo anterior para respetar los índices únicos.
  IF p_cargo IN ('director', 'subdirector') THEN
    UPDATE public.coro_integrantes
    SET cargo = 'integrante', updated_at = now(), actualizado_por = (SELECT auth.uid())
    WHERE organizacion_id = p_organizacion_id
      AND cargo = p_cargo
      AND organizacion_miembro_id <> p_organizacion_miembro_id;
  END IF;

  INSERT INTO public.coro_integrantes
    (organizacion_id, organizacion_miembro_id, cargo, actualizado_por, updated_at)
  VALUES
    (p_organizacion_id, p_organizacion_miembro_id, p_cargo, (SELECT auth.uid()), now())
  ON CONFLICT (organizacion_miembro_id) DO UPDATE SET
    cargo = EXCLUDED.cargo,
    actualizado_por = EXCLUDED.actualizado_por,
    updated_at = EXCLUDED.updated_at;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_asignar_cargo_coro(uuid, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_asignar_cargo_coro(uuid, uuid, text) TO authenticated;
