-- Calendario compartido de actividades de toda la organización.
CREATE TABLE IF NOT EXISTS public.organizacion_calendario_actividades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 3 AND 160),
  descripcion text NOT NULL DEFAULT '' CHECK (length(descripcion) <= 5000),
  lugar text NOT NULL DEFAULT '' CHECK (length(lugar) <= 300),
  area_responsable text NOT NULL CHECK (length(btrim(area_responsable)) BETWEEN 2 AND 100),
  empieza_en timestamptz NOT NULL,
  termina_en timestamptz NOT NULL,
  estado text NOT NULL DEFAULT 'programada'
    CHECK (estado IN ('programada','realizada','cancelada')),
  resultado text NOT NULL DEFAULT '' CHECK (length(resultado) <= 5000),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_por_nombre text NOT NULL CHECK (length(btrim(creado_por_nombre)) BETWEEN 2 AND 160),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_calendario_horario_check CHECK (termina_en > empieza_en),
  CONSTRAINT organizacion_calendario_resultado_check CHECK (
    estado <> 'realizada' OR length(btrim(resultado)) >= 3
  )
);

CREATE INDEX IF NOT EXISTS organizacion_calendario_org_fecha_idx
  ON public.organizacion_calendario_actividades(organizacion_id, empieza_en, termina_en);

CREATE OR REPLACE FUNCTION public.coral_calendario_puede_agendar(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_es_miembro_activo(p_organizacion_id)
    AND (
      public.coral_puede_gestionar_tareas(p_organizacion_id)
      OR EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        WHERE m.organizacion_id=p_organizacion_id
          AND m.usuario_id=(SELECT auth.uid())
          AND m.estado='activo'
          AND (
            EXISTS (
              SELECT 1 FROM public.organizacion_cargos_directiva c
              WHERE c.organizacion_id=m.organizacion_id
                AND c.asignado_miembro_id=m.id
            )
            OR EXISTS (
              SELECT 1 FROM public.organizacion_cargo_apoyos ca
              WHERE ca.organizacion_id=m.organizacion_id
                AND ca.organizacion_miembro_id=m.id
            )
          )
      )
    );
$$;
REVOKE ALL ON FUNCTION public.coral_calendario_puede_agendar(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_calendario_puede_agendar(uuid) TO authenticated;

ALTER TABLE public.organizacion_calendario_actividades ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_calendario_actividades FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.organizacion_calendario_actividades TO authenticated;
GRANT UPDATE (
  titulo, descripcion, lugar, area_responsable, empieza_en, termina_en,
  estado, resultado, updated_at
) ON public.organizacion_calendario_actividades TO authenticated;

DROP POLICY IF EXISTS organizacion_calendario_leer_miembros
  ON public.organizacion_calendario_actividades;
CREATE POLICY organizacion_calendario_leer_miembros
ON public.organizacion_calendario_actividades FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS organizacion_calendario_agendar_directiva
  ON public.organizacion_calendario_actividades;
CREATE POLICY organizacion_calendario_agendar_directiva
ON public.organizacion_calendario_actividades FOR INSERT TO authenticated
WITH CHECK (
  public.coral_calendario_puede_agendar(organizacion_id)
  AND creado_por=(SELECT auth.uid())
);

DROP POLICY IF EXISTS organizacion_calendario_modificar_autorizados
  ON public.organizacion_calendario_actividades;
CREATE POLICY organizacion_calendario_modificar_autorizados
ON public.organizacion_calendario_actividades FOR UPDATE TO authenticated
USING (
  public.coral_es_miembro_activo(organizacion_id)
  AND (
    creado_por=(SELECT auth.uid())
    OR public.coral_puede_gestionar_tareas(organizacion_id)
  )
)
WITH CHECK (
  public.coral_es_miembro_activo(organizacion_id)
  AND (
    creado_por=(SELECT auth.uid())
    OR public.coral_puede_gestionar_tareas(organizacion_id)
  )
);

NOTIFY pgrst, 'reload schema';
