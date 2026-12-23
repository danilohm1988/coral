-- Coral: revisión y cambio manual del área sugerida por organización.

CREATE TABLE IF NOT EXISTS public.cuestionario_asignaciones_manual (
  evaluacion_id uuid PRIMARY KEY
    REFERENCES public.cuestionario_evaluaciones(id) ON DELETE RESTRICT,
  afinidad_codigo text NOT NULL
    CHECK (afinidad_codigo IN ('ALB','EVA','LOG','ENS','ADM','CUI')),
  asignado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.cuestionario_asignaciones_manual ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cuestionario_asignaciones_manual FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_asignaciones(p_organizacion_id uuid)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_permitido boolean := false;
BEGIN
  IF to_regclass('public.organizacion_miembro_roles') IS NOT NULL
     AND to_regclass('public.organizacion_roles') IS NOT NULL THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        JOIN public.organizacion_miembro_roles mr
          ON mr.organizacion_miembro_id = m.id
         AND mr.organizacion_id = m.organizacion_id
        JOIN public.organizacion_roles r ON r.id = mr.rol_id
        WHERE m.organizacion_id = $1
          AND m.usuario_id = $2
          AND m.estado = 'activo'
          AND r.codigo IN ('propietario', 'administrador', 'lider')
      )
    $consulta$ INTO v_permitido USING p_organizacion_id, (SELECT auth.uid());
    RETURN v_permitido;
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'organizacion_miembros'
      AND column_name = 'rol'
  ) THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        WHERE m.organizacion_id = $1
          AND m.usuario_id = $2
          AND m.estado = 'activo'
          AND m.rol IN ('propietario', 'administrador', 'lider')
      )
    $consulta$ INTO v_permitido USING p_organizacion_id, (SELECT auth.uid());
  END IF;
  RETURN v_permitido;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_listar_asignaciones(p_organizacion_id uuid)
RETURNS TABLE (
  evaluacion_id uuid,
  usuario_id uuid,
  nombre text,
  correo text,
  afinidad_sugerida text,
  puntuacion_sugerida numeric,
  afinidad_asignada text,
  es_manual boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;
  IF NOT public.coral_puede_gestionar_asignaciones(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para gestionar asignaciones en esta organización.';
  END IF;

  RETURN QUERY
  SELECT e.id,
         m.usuario_id,
         COALESCE(u.raw_user_meta_data ->> 'nombre', u.email, 'Joven')::text,
         u.email::text,
         sugerida.afinidad_codigo,
         sugerida.puntuacion,
         COALESCE(manual.afinidad_codigo, sugerida.afinidad_codigo),
         manual.evaluacion_id IS NOT NULL
  FROM public.cuestionario_evaluaciones e
  JOIN public.organizacion_miembros m
    ON m.id = e.organizacion_miembro_id AND m.organizacion_id = e.organizacion_id
  LEFT JOIN auth.users u ON u.id = m.usuario_id
  LEFT JOIN LATERAL (
    SELECT r.afinidad_codigo, r.puntuacion
    FROM public.cuestionario_resultados r
    WHERE r.evaluacion_id = e.id
    ORDER BY r.puntuacion DESC, r.afinidad_codigo
    LIMIT 1
  ) sugerida ON true
  LEFT JOIN public.cuestionario_asignaciones_manual manual
    ON manual.evaluacion_id = e.id
  WHERE e.organizacion_id = p_organizacion_id
    AND e.estado = 'completada'
  ORDER BY COALESCE(u.raw_user_meta_data ->> 'nombre', u.email, m.usuario_id::text);
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_asignar_afinidad(
  p_evaluacion_id uuid,
  p_afinidad_codigo text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_organizacion_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;

  SELECT e.organizacion_id INTO v_organizacion_id
  FROM public.cuestionario_evaluaciones e
  WHERE e.id = p_evaluacion_id AND e.estado = 'completada';
  IF v_organizacion_id IS NULL THEN
    RAISE EXCEPTION 'No se encontró una evaluación completada.';
  END IF;
  IF NOT public.coral_puede_gestionar_asignaciones(v_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para cambiar esta asignación.';
  END IF;

  IF p_afinidad_codigo IS NULL OR p_afinidad_codigo = '' THEN
    DELETE FROM public.cuestionario_asignaciones_manual
    WHERE evaluacion_id = p_evaluacion_id;
    RETURN;
  END IF;
  IF p_afinidad_codigo NOT IN ('ALB','EVA','LOG','ENS','ADM','CUI') THEN
    RAISE EXCEPTION 'El área seleccionada no es válida.';
  END IF;

  INSERT INTO public.cuestionario_asignaciones_manual
    (evaluacion_id, afinidad_codigo, asignado_por, updated_at)
  VALUES (p_evaluacion_id, p_afinidad_codigo, (SELECT auth.uid()), now())
  ON CONFLICT (evaluacion_id) DO UPDATE SET
    afinidad_codigo = EXCLUDED.afinidad_codigo,
    asignado_por = EXCLUDED.asignado_por,
    updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.coral_puede_gestionar_asignaciones(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.coral_listar_asignaciones(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.coral_asignar_afinidad(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_asignaciones(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_listar_asignaciones(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_asignar_afinidad(uuid, text) TO authenticated;
CREATE OR REPLACE FUNCTION public.coral_mi_asignacion()
RETURNS TABLE (
  organizacion_nombre text,
  afinidad_sugerida text,
  afinidad_asignada text,
  puntuacion numeric,
  explicacion text,
  es_manual boolean
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;

  RETURN QUERY
  SELECT org.nombre::text,
         sugerida.afinidad_codigo,
         COALESCE(manual.afinidad_codigo, sugerida.afinidad_codigo),
         resultado.puntuacion,
         resultado.explicacion,
         manual.evaluacion_id IS NOT NULL
  FROM public.cuestionario_evaluaciones e
  JOIN public.organizacion_miembros m
    ON m.id = e.organizacion_miembro_id AND m.organizacion_id = e.organizacion_id
  JOIN public.organizaciones org ON org.id = e.organizacion_id
  LEFT JOIN LATERAL (
    SELECT r.afinidad_codigo, r.puntuacion
    FROM public.cuestionario_resultados r
    WHERE r.evaluacion_id = e.id
    ORDER BY r.puntuacion DESC, r.afinidad_codigo
    LIMIT 1
  ) sugerida ON true
  LEFT JOIN public.cuestionario_asignaciones_manual manual
    ON manual.evaluacion_id = e.id
  LEFT JOIN public.cuestionario_resultados resultado
    ON resultado.evaluacion_id = e.id
   AND resultado.afinidad_codigo = COALESCE(manual.afinidad_codigo, sugerida.afinidad_codigo)
  WHERE m.usuario_id = (SELECT auth.uid())
    AND e.estado = 'completada'
  ORDER BY e.completada_en DESC NULLS LAST
  LIMIT 1;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_mi_asignacion() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_mi_asignacion() TO authenticated;
