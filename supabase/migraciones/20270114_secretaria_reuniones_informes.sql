-- Horario y orden del día de reuniones mensuales, más informes de cada cargo.
ALTER TABLE public.organizacion_actas
  ADD COLUMN IF NOT EXISTS orden_dia text NOT NULL DEFAULT ''
    CHECK (length(orden_dia) <= 20000),
  ADD COLUMN IF NOT EXISTS hora_inicio time,
  ADD COLUMN IF NOT EXISTS hora_fin time,
  ADD COLUMN IF NOT EXISTS fecha_consenso date;

DROP POLICY IF EXISTS organizacion_actas_cargos_leer ON public.organizacion_actas;
CREATE POLICY organizacion_actas_cargos_leer ON public.organizacion_actas
FOR SELECT TO authenticated
USING (
  estado='borrador' AND EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=organizacion_actas.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

CREATE TABLE IF NOT EXISTS public.organizacion_acta_informes_cargos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  cargo_nombre text NOT NULL CHECK (length(btrim(cargo_nombre)) BETWEEN 2 AND 100),
  responsable_nombre text NOT NULL CHECK (length(btrim(responsable_nombre)) BETWEEN 2 AND 160),
  contenido text NOT NULL CHECK (length(btrim(contenido)) BETWEEN 10 AND 12000),
  enviado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  enviado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_acta_informes_cargo_fk
    FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id)
    ON DELETE CASCADE,
  CONSTRAINT organizacion_acta_informes_miembro_fk
    FOREIGN KEY (miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id)
    ON DELETE CASCADE,
  CONSTRAINT organizacion_acta_informes_unico UNIQUE (acta_id, cargo_id)
);
CREATE INDEX IF NOT EXISTS organizacion_acta_informes_acta_idx
  ON public.organizacion_acta_informes_cargos(acta_id, enviado_en);

ALTER TABLE public.organizacion_acta_informes_cargos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_acta_informes_cargos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.organizacion_acta_informes_cargos TO authenticated;

DROP POLICY IF EXISTS organizacion_acta_informes_leer
  ON public.organizacion_acta_informes_cargos;
CREATE POLICY organizacion_acta_informes_leer
ON public.organizacion_acta_informes_cargos FOR SELECT TO authenticated
USING (
  public.coral_puede_ver_secretaria(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.id=organizacion_acta_informes_cargos.cargo_id
      AND c.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
      AND m.id=organizacion_acta_informes_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

DROP POLICY IF EXISTS organizacion_acta_informes_enviar
  ON public.organizacion_acta_informes_cargos;
CREATE POLICY organizacion_acta_informes_enviar
ON public.organizacion_acta_informes_cargos FOR INSERT TO authenticated
WITH CHECK (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    JOIN public.organizacion_actas a
      ON a.id=organizacion_acta_informes_cargos.acta_id
      AND a.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
    WHERE c.id=organizacion_acta_informes_cargos.cargo_id
      AND c.organizacion_id=organizacion_acta_informes_cargos.organizacion_id
      AND m.id=organizacion_acta_informes_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
      AND a.estado='borrador'
  )
);

NOTIFY pgrst, 'reload schema';
