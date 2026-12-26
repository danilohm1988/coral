BEGIN;

-- Cada miembro puede gastar hasta dos justificaciones por año calendario
-- (según la zona horaria de Bolivia). La tercera solicitud queda como ausente.
CREATE TABLE IF NOT EXISTS public.coro_justificaciones_ensayo (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  ensayo_id uuid NOT NULL,
  organizacion_miembro_id uuid NOT NULL,
  estado text NOT NULL CHECK (estado IN ('justificada', 'ausente_por_limite')),
  solicitada_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT coro_justificaciones_ensayo_unica
    UNIQUE (ensayo_id, organizacion_miembro_id),
  CONSTRAINT coro_justificaciones_ensayo_ensayo_fk
    FOREIGN KEY (ensayo_id, organizacion_id)
    REFERENCES public.coro_ensayos(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT coro_justificaciones_ensayo_membresia_fk
    FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS coro_justificaciones_ensayo_miembro_estado_idx
  ON public.coro_justificaciones_ensayo
    (organizacion_id, organizacion_miembro_id, estado);

ALTER TABLE public.coro_justificaciones_ensayo ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_justificaciones_ensayo FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.coro_justificaciones_ensayo TO authenticated;

DROP POLICY IF EXISTS coro_justificaciones_ensayo_leer
  ON public.coro_justificaciones_ensayo;
CREATE POLICY coro_justificaciones_ensayo_leer
ON public.coro_justificaciones_ensayo FOR SELECT TO authenticated
USING (
  public.coral_puede_pasar_asistencia_coro(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_miembros m
    WHERE m.id = coro_justificaciones_ensayo.organizacion_miembro_id
      AND m.organizacion_id = coro_justificaciones_ensayo.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_justificar_ausencia_ensayo(
  p_organizacion_id uuid,
  p_ensayo_id uuid
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := (SELECT auth.uid());
  v_miembro_id uuid;
  v_inicia_en timestamptz;
  v_anio_local integer;
  v_estado_existente text;
  v_justificaciones integer;
  v_estado_nuevo text;
BEGIN
  IF v_usuario_id IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para justificar la ausencia.'
      USING ERRCODE = '42501';
  END IF;

  SELECT m.id
  INTO v_miembro_id
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id = p_organizacion_id
    AND m.usuario_id = v_usuario_id
    AND m.estado = 'activo'
  LIMIT 1;

  IF v_miembro_id IS NULL THEN
    RAISE EXCEPTION 'Se requiere una membresía activa en esta organización.'
      USING ERRCODE = '42501';
  END IF;

  SELECT e.inicia_en
  INTO v_inicia_en
  FROM public.coro_ensayos e
  WHERE e.id = p_ensayo_id
    AND e.organizacion_id = p_organizacion_id;

  IF v_inicia_en IS NULL THEN
    RAISE EXCEPTION 'No se encontró el ensayo.' USING ERRCODE = 'P0002';
  END IF;

  IF v_inicia_en <= now() THEN
    RAISE EXCEPTION 'Solo puedes justificar un ensayo que todavía no comenzó.'
      USING ERRCODE = '22023';
  END IF;

  v_anio_local := EXTRACT(
    YEAR FROM v_inicia_en AT TIME ZONE 'America/La_Paz'
  )::integer;

  -- Serializa solicitudes del mismo miembro para no consumir la segunda
  -- justificación más de una vez si se envían dos solicitudes simultáneas.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      p_organizacion_id::text || ':' || v_miembro_id::text,
      0
    )
  );

  SELECT j.estado
  INTO v_estado_existente
  FROM public.coro_justificaciones_ensayo j
  WHERE j.ensayo_id = p_ensayo_id
    AND j.organizacion_id = p_organizacion_id
    AND j.organizacion_miembro_id = v_miembro_id;

  IF v_estado_existente IS NOT NULL THEN
    RETURN v_estado_existente;
  END IF;

  SELECT count(*)::integer
  INTO v_justificaciones
  FROM public.coro_justificaciones_ensayo j
  JOIN public.coro_ensayos e
    ON e.id = j.ensayo_id
   AND e.organizacion_id = j.organizacion_id
  WHERE j.organizacion_id = p_organizacion_id
    AND j.organizacion_miembro_id = v_miembro_id
    AND j.estado = 'justificada'
    AND EXTRACT(
      YEAR FROM e.inicia_en AT TIME ZONE 'America/La_Paz'
    )::integer = v_anio_local;

  IF v_justificaciones >= 2 THEN
    v_estado_nuevo := 'ausente_por_limite';
  ELSE
    v_estado_nuevo := 'justificada';
  END IF;

  INSERT INTO public.coro_justificaciones_ensayo (
    organizacion_id,
    ensayo_id,
    organizacion_miembro_id,
    estado,
    solicitada_por
  ) VALUES (
    p_organizacion_id,
    p_ensayo_id,
    v_miembro_id,
    v_estado_nuevo,
    v_usuario_id
  );

  INSERT INTO public.coro_asistencias (
    organizacion_id,
    ensayo_id,
    organizacion_miembro_id,
    estado,
    origen,
    marcado_por
  ) VALUES (
    p_organizacion_id,
    p_ensayo_id,
    v_miembro_id,
    CASE
      WHEN v_estado_nuevo = 'justificada' THEN 'justificado'
      ELSE 'ausente'
    END,
    'manual',
    v_usuario_id
  )
  ON CONFLICT (ensayo_id, organizacion_miembro_id) DO UPDATE SET
    estado = EXCLUDED.estado,
    origen = 'manual',
    marcado_por = EXCLUDED.marcado_por,
    updated_at = now();

  RETURN v_estado_nuevo;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_justificar_ausencia_ensayo(uuid, uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_justificar_ausencia_ensayo(uuid, uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
