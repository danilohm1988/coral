-- Seguimiento individual de tareas por parte del segundo y tercer líder.
-- El estado general y los responsables de la tarea siguen bajo control de
-- Secretaría 1/2 y del primer líder.

CREATE TABLE IF NOT EXISTS public.organizacion_acta_acuerdo_seguimientos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tarea_id uuid NOT NULL
    REFERENCES public.organizacion_acta_acuerdos(id) ON DELETE CASCADE,
  organizacion_id uuid NOT NULL
    REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  miembro_id uuid NOT NULL
    REFERENCES public.organizacion_miembros(id) ON DELETE CASCADE,
  estado text NOT NULL CHECK (estado IN ('en_progreso', 'completado')),
  comentario text NOT NULL DEFAULT '' CHECK (length(comentario) <= 2000),
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_acta_acuerdo_seguimientos_unico
    UNIQUE (tarea_id, miembro_id)
);

CREATE INDEX IF NOT EXISTS organizacion_acta_acuerdo_seguimientos_org_tarea_idx
  ON public.organizacion_acta_acuerdo_seguimientos(organizacion_id, tarea_id);

ALTER TABLE public.organizacion_acta_acuerdo_seguimientos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_acta_acuerdo_seguimientos
  FROM PUBLIC, anon, authenticated;

-- La lista muestra el seguimiento por responsable a todos los cargos que ya
-- pueden consultar tareas. Solo el responsable titular segundo/tercer líder
-- recibe puede_actualizar=true para su propio renglón.
CREATE OR REPLACE FUNCTION public.coral_secretaria_lista_seguimientos(
  p_organizacion_id uuid
) RETURNS TABLE (
  tarea_id uuid,
  miembro_id uuid,
  persona_nombre text,
  estado text,
  comentario text,
  actualizado_en timestamptz,
  puede_actualizar boolean
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_ver_tareas(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para consultar los seguimientos de tareas.';
  END IF;

  RETURN QUERY
  SELECT
    t.id,
    m.id,
    COALESCE(
      NULLIF(btrim(pm.nombre_completo), ''),
      NULLIF(btrim(u.nombre), ''),
      NULLIF(btrim(u.usuario), ''),
      'Miembro sin nombre registrado'
    )::text,
    COALESCE(s.estado, 'pendiente')::text,
    COALESCE(s.comentario, '')::text,
    s.updated_at,
    (
      m.usuario_id=(SELECT auth.uid())
      AND EXISTS (
        SELECT 1
        FROM public.organizacion_cargos_directiva c
        WHERE c.organizacion_id=t.organizacion_id
          AND c.asignado_miembro_id=m.id
          AND btrim(regexp_replace(
            translate(lower(btrim(c.nombre)), 'áéíóúü', 'aeiouu'),
            '[^a-z0-9]+', ' ', 'g'
          )) IN ('segundo lider', 'tercer lider', '2do lider', '3er lider',
                 '2 lider', '3 lider')
      )
    )::boolean
  FROM public.organizacion_acta_acuerdos t
  CROSS JOIN LATERAL unnest(
    COALESCE(t.responsable_miembro_ids, '{}'::uuid[])
  ) AS asignacion(miembro_id)
  JOIN public.organizacion_miembros m
    ON m.id=asignacion.miembro_id
   AND m.organizacion_id=t.organizacion_id
   AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  LEFT JOIN public.organizacion_acta_acuerdo_seguimientos s
    ON s.tarea_id=t.id AND s.miembro_id=m.id
  WHERE t.organizacion_id=p_organizacion_id
  ORDER BY t.created_at DESC, persona_nombre;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_lista_seguimientos(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_lista_seguimientos(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_registrar_seguimiento_tarea(
  p_tarea_id uuid,
  p_estado text,
  p_comentario text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_organizacion_id uuid;
  v_miembro_id uuid;
BEGIN
  IF p_estado NOT IN ('en_progreso', 'completado') THEN
    RAISE EXCEPTION 'El estado de seguimiento no es válido.';
  END IF;
  IF length(COALESCE(p_comentario, '')) > 2000 THEN
    RAISE EXCEPTION 'El comentario no puede superar 2000 caracteres.';
  END IF;

  SELECT t.organizacion_id INTO v_organizacion_id
  FROM public.organizacion_acta_acuerdos t
  WHERE t.id=p_tarea_id;
  IF v_organizacion_id IS NULL THEN
    RAISE EXCEPTION 'La tarea no existe.';
  END IF;

  SELECT m.id INTO v_miembro_id
  FROM public.organizacion_miembros m
  JOIN public.organizacion_cargos_directiva c
    ON c.organizacion_id=m.organizacion_id
   AND c.asignado_miembro_id=m.id
  WHERE m.organizacion_id=v_organizacion_id
    AND m.usuario_id=(SELECT auth.uid())
    AND m.estado='activo'
    AND btrim(regexp_replace(
      translate(lower(btrim(c.nombre)), 'áéíóúü', 'aeiouu'),
      '[^a-z0-9]+', ' ', 'g'
    )) IN ('segundo lider', 'tercer lider', '2do lider', '3er lider',
           '2 lider', '3 lider')
    AND EXISTS (
      SELECT 1
      FROM public.organizacion_acta_acuerdos t
      WHERE t.id=p_tarea_id
        AND t.organizacion_id=v_organizacion_id
        AND m.id=ANY(COALESCE(t.responsable_miembro_ids, '{}'::uuid[]))
    )
  LIMIT 1;

  IF v_miembro_id IS NULL THEN
    RAISE EXCEPTION 'Solo el segundo o tercer líder asignado puede reportar su seguimiento.';
  END IF;

  INSERT INTO public.organizacion_acta_acuerdo_seguimientos(
    tarea_id, organizacion_id, miembro_id, estado, comentario, actualizado_por
  ) VALUES (
    p_tarea_id, v_organizacion_id, v_miembro_id, p_estado,
    btrim(COALESCE(p_comentario, '')), (SELECT auth.uid())
  )
  ON CONFLICT (tarea_id, miembro_id) DO UPDATE SET
    estado=EXCLUDED.estado,
    comentario=EXCLUDED.comentario,
    actualizado_por=EXCLUDED.actualizado_por,
    updated_at=now();
END;
$$;
REVOKE ALL ON FUNCTION public.coral_registrar_seguimiento_tarea(uuid, text, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_registrar_seguimiento_tarea(uuid, text, text)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
