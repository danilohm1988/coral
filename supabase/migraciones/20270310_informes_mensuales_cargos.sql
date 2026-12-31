-- Informes mensuales enviados directamente a Secretaría, sin depender de que
-- ya exista un acta o una reunión programada.
CREATE TABLE IF NOT EXISTS public.organizacion_informes_mensuales_cargos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  periodo_mes date NOT NULL CHECK (extract(day FROM periodo_mes) = 1),
  cargo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  cargo_nombre text NOT NULL CHECK (length(btrim(cargo_nombre)) BETWEEN 2 AND 100),
  responsable_nombre text NOT NULL CHECK (length(btrim(responsable_nombre)) BETWEEN 2 AND 160),
  contenido text NOT NULL CHECK (length(btrim(contenido)) BETWEEN 10 AND 12000),
  enviado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  enviado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_informes_mensuales_cargo_fk
    FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id)
    ON DELETE CASCADE,
  CONSTRAINT organizacion_informes_mensuales_miembro_fk
    FOREIGN KEY (miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id)
    ON DELETE CASCADE,
  CONSTRAINT organizacion_informes_mensuales_unico
    UNIQUE (organizacion_id, cargo_id, periodo_mes)
);

CREATE INDEX IF NOT EXISTS organizacion_informes_mensuales_periodo_idx
  ON public.organizacion_informes_mensuales_cargos(organizacion_id, periodo_mes DESC, enviado_en DESC);

ALTER TABLE public.organizacion_informes_mensuales_cargos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_informes_mensuales_cargos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.organizacion_informes_mensuales_cargos TO authenticated;
GRANT UPDATE (contenido, responsable_nombre, enviado_en)
  ON public.organizacion_informes_mensuales_cargos TO authenticated;

DROP POLICY IF EXISTS organizacion_informes_mensuales_leer
  ON public.organizacion_informes_mensuales_cargos;
CREATE POLICY organizacion_informes_mensuales_leer
ON public.organizacion_informes_mensuales_cargos FOR SELECT TO authenticated
USING (
  public.coral_puede_ver_secretaria(organizacion_id)
  OR EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.id=organizacion_informes_mensuales_cargos.cargo_id
      AND c.organizacion_id=organizacion_informes_mensuales_cargos.organizacion_id
      AND m.id=organizacion_informes_mensuales_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

DROP POLICY IF EXISTS organizacion_informes_mensuales_enviar
  ON public.organizacion_informes_mensuales_cargos;
CREATE POLICY organizacion_informes_mensuales_enviar
ON public.organizacion_informes_mensuales_cargos FOR INSERT TO authenticated
WITH CHECK (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.id=organizacion_informes_mensuales_cargos.cargo_id
      AND c.organizacion_id=organizacion_informes_mensuales_cargos.organizacion_id
      AND m.id=organizacion_informes_mensuales_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

DROP POLICY IF EXISTS organizacion_informes_mensuales_corregir
  ON public.organizacion_informes_mensuales_cargos;
CREATE POLICY organizacion_informes_mensuales_corregir
ON public.organizacion_informes_mensuales_cargos FOR UPDATE TO authenticated
USING (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.id=organizacion_informes_mensuales_cargos.cargo_id
      AND c.organizacion_id=organizacion_informes_mensuales_cargos.organizacion_id
      AND m.id=organizacion_informes_mensuales_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
)
WITH CHECK (
  enviado_por=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.id=organizacion_informes_mensuales_cargos.cargo_id
      AND c.organizacion_id=organizacion_informes_mensuales_cargos.organizacion_id
      AND m.id=organizacion_informes_mensuales_cargos.miembro_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_notificar_informe_mensual_secretaria()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT DISTINCT
    NEW.organizacion_id,
    m.usuario_id,
    'informe_secretaria',
    'Nuevo informe mensual para Secretaría',
    left('La cartera ' || NEW.cargo_nombre || ' envió el informe mensual del período ' ||
      to_char(NEW.periodo_mes, 'YYYY-MM') || '.', 2000),
    '/organizacion/' || NEW.organizacion_id::text || '/secretaria',
    NEW.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
  WHERE c.organizacion_id=NEW.organizacion_id
    AND m.estado='activo'
    AND m.usuario_id<>NEW.enviado_por
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'secretaria 1','secretaria 2','secretario 1','secretario 2'
    )
  ON CONFLICT (usuario_id, tipo, referencia_id) DO UPDATE
    SET creada_en=now(), leida_en=NULL, push_enviado_en=NULL,
        titulo=EXCLUDED.titulo, mensaje=EXCLUDED.mensaje, ruta=EXCLUDED.ruta;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_notificar_informe_mensual_secretaria() FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_notificar_informe_mensual_enviado
  ON public.organizacion_informes_mensuales_cargos;
CREATE TRIGGER coral_notificar_informe_mensual_enviado
AFTER INSERT OR UPDATE OF contenido ON public.organizacion_informes_mensuales_cargos
FOR EACH ROW EXECUTE FUNCTION public.coral_notificar_informe_mensual_secretaria();

NOTIFY pgrst, 'reload schema';
