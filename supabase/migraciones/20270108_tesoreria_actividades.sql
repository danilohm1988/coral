-- Actividades económicas y resumen público limitado para miembros activos.
CREATE TABLE IF NOT EXISTS public.tesoreria_actividades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  nombre text NOT NULL CHECK (length(btrim(nombre)) BETWEEN 2 AND 160),
  fecha date NOT NULL,
  responsable text NOT NULL CHECK (length(btrim(responsable)) BETWEEN 2 AND 160),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tesoreria_actividades_org_fecha_idx
  ON public.tesoreria_actividades(organizacion_id, fecha DESC);

ALTER TABLE public.tesoreria_movimientos
  ADD COLUMN IF NOT EXISTS actividad_id uuid;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='tesoreria_movimientos_actividad_fk') THEN
    ALTER TABLE public.tesoreria_movimientos
      ADD CONSTRAINT tesoreria_movimientos_actividad_fk
      FOREIGN KEY (actividad_id) REFERENCES public.tesoreria_actividades(id) ON DELETE SET NULL;
  END IF;
END $$;
CREATE INDEX IF NOT EXISTS tesoreria_movimientos_actividad_idx
  ON public.tesoreria_movimientos(actividad_id) WHERE actividad_id IS NOT NULL;
GRANT INSERT (actividad_id) ON public.tesoreria_movimientos TO authenticated;
GRANT UPDATE (actividad_id) ON public.tesoreria_movimientos TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_validar_actividad_movimiento()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF NEW.actividad_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tesoreria_actividades a
    WHERE a.id=NEW.actividad_id AND a.organizacion_id=NEW.organizacion_id
  ) THEN
    RAISE EXCEPTION 'La actividad económica no pertenece a esta organización.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_validar_actividad_movimiento ON public.tesoreria_movimientos;
CREATE TRIGGER coral_tesoreria_validar_actividad_movimiento
BEFORE INSERT OR UPDATE OF actividad_id, organizacion_id ON public.tesoreria_movimientos
FOR EACH ROW EXECUTE FUNCTION public.coral_tesoreria_validar_actividad_movimiento();

ALTER TABLE public.tesoreria_actividades ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_actividades FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tesoreria_actividades TO authenticated;
DROP POLICY IF EXISTS tesoreria_actividades_detalle_leer ON public.tesoreria_actividades;
CREATE POLICY tesoreria_actividades_detalle_leer ON public.tesoreria_actividades
  FOR SELECT TO authenticated
  USING (public.coral_puede_ver_tesoreria(organizacion_id));
DROP POLICY IF EXISTS tesoreria_actividades_insertar ON public.tesoreria_actividades;
CREATE POLICY tesoreria_actividades_insertar ON public.tesoreria_actividades
  FOR INSERT TO authenticated
  WITH CHECK (public.coral_puede_gestionar_tesoreria(organizacion_id)
    AND creado_por=(SELECT auth.uid()) AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS tesoreria_actividades_actualizar ON public.tesoreria_actividades;
CREATE POLICY tesoreria_actividades_actualizar ON public.tesoreria_actividades
  FOR UPDATE TO authenticated
  USING (public.coral_puede_gestionar_tesoreria(organizacion_id))
  WITH CHECK (public.coral_puede_gestionar_tesoreria(organizacion_id)
    AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS tesoreria_actividades_eliminar ON public.tesoreria_actividades;
CREATE POLICY tesoreria_actividades_eliminar ON public.tesoreria_actividades
  FOR DELETE TO authenticated
  USING (public.coral_puede_gestionar_tesoreria(organizacion_id));

CREATE TABLE IF NOT EXISTS public.tesoreria_actividades_auditoria (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid NOT NULL,
  accion text NOT NULL CHECK (accion IN ('insertar','actualizar','eliminar')),
  antes jsonb,
  despues jsonb,
  actor_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ocurrido_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tesoreria_actividades_auditoria_fecha_idx
  ON public.tesoreria_actividades_auditoria(organizacion_id, ocurrido_en DESC);
ALTER TABLE public.tesoreria_actividades_auditoria ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_actividades_auditoria FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.tesoreria_actividades_auditoria TO authenticated;
DROP POLICY IF EXISTS tesoreria_actividades_auditoria_leer ON public.tesoreria_actividades_auditoria;
CREATE POLICY tesoreria_actividades_auditoria_leer ON public.tesoreria_actividades_auditoria
  FOR SELECT TO authenticated USING (public.coral_puede_ver_tesoreria(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_tesoreria_actividad_auditar()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.tesoreria_actividades_auditoria(organizacion_id,actividad_id,accion,despues,actor_id)
    VALUES (NEW.organizacion_id,NEW.id,'insertar',to_jsonb(NEW),(SELECT auth.uid()));
    RETURN NEW;
  ELSIF TG_OP='UPDATE' THEN
    INSERT INTO public.tesoreria_actividades_auditoria(organizacion_id,actividad_id,accion,antes,despues,actor_id)
    VALUES (NEW.organizacion_id,NEW.id,'actualizar',to_jsonb(OLD),to_jsonb(NEW),(SELECT auth.uid()));
    RETURN NEW;
  ELSE
    INSERT INTO public.tesoreria_actividades_auditoria(organizacion_id,actividad_id,accion,antes,actor_id)
    VALUES (OLD.organizacion_id,OLD.id,'eliminar',to_jsonb(OLD),(SELECT auth.uid()));
    RETURN OLD;
  END IF;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_actividad_auditar ON public.tesoreria_actividades;
CREATE TRIGGER coral_tesoreria_actividad_auditar AFTER INSERT OR UPDATE OR DELETE
ON public.tesoreria_actividades FOR EACH ROW
EXECUTE FUNCTION public.coral_tesoreria_actividad_auditar();

-- Members see only activity, date, net proceeds and current cash balance.
CREATE OR REPLACE FUNCTION public.coral_resumen_actividades_economicas(p_organizacion_id uuid)
RETURNS TABLE (id uuid, nombre text, fecha date, ganancia numeric, saldo_caja numeric)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_es_miembro_activo(p_organizacion_id) THEN
    RAISE EXCEPTION 'Debes ser miembro activo de esta organización.';
  END IF;
  RETURN QUERY
  SELECT datos.id, datos.nombre, datos.fecha, datos.ganancia, datos.saldo_caja
  FROM (
    SELECT a.id, a.nombre, a.fecha,
      COALESCE(SUM(CASE WHEN m.tipo='ingreso' THEN m.monto WHEN m.tipo='gasto' THEN -m.monto ELSE 0 END),0)::numeric AS ganancia,
      (SELECT COALESCE(SUM(CASE WHEN caja.tipo='ingreso' THEN caja.monto WHEN caja.tipo='gasto' THEN -caja.monto ELSE 0 END),0)::numeric
        FROM public.tesoreria_movimientos caja WHERE caja.organizacion_id=p_organizacion_id) AS saldo_caja,
      a.created_at
    FROM public.tesoreria_actividades a
    LEFT JOIN public.tesoreria_movimientos m ON m.actividad_id=a.id AND m.organizacion_id=a.organizacion_id
    WHERE a.organizacion_id=p_organizacion_id
    GROUP BY a.id
    UNION ALL
    SELECT NULL::uuid, NULL::text, NULL::date, 0::numeric,
      (SELECT COALESCE(SUM(CASE WHEN caja.tipo='ingreso' THEN caja.monto WHEN caja.tipo='gasto' THEN -caja.monto ELSE 0 END),0)::numeric
        FROM public.tesoreria_movimientos caja WHERE caja.organizacion_id=p_organizacion_id),
      now()
    WHERE NOT EXISTS (SELECT 1 FROM public.tesoreria_actividades a WHERE a.organizacion_id=p_organizacion_id)
  ) datos
  ORDER BY datos.fecha DESC NULLS LAST, datos.created_at DESC;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_resumen_actividades_economicas(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_resumen_actividades_economicas(uuid) TO authenticated;

