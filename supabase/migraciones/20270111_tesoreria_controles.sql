-- Saldos iniciales por forma de pago, gastos aprobados, conciliación y cierre mensual.
ALTER TABLE public.tesoreria_configuracion
  ADD COLUMN IF NOT EXISTS saldo_inicial_efectivo numeric(14,2) NOT NULL DEFAULT 0
    CHECK (saldo_inicial_efectivo >= 0);
ALTER TABLE public.tesoreria_configuracion
  ADD COLUMN IF NOT EXISTS saldo_inicial_qr numeric(14,2) NOT NULL DEFAULT 0
    CHECK (saldo_inicial_qr >= 0);
ALTER TABLE public.tesoreria_configuracion
  ADD COLUMN IF NOT EXISTS saldo_inicial_desde date;

ALTER TABLE public.tesoreria_movimientos
  ADD COLUMN IF NOT EXISTS beneficiario text;
ALTER TABLE public.tesoreria_movimientos
  ADD COLUMN IF NOT EXISTS solicitud_gasto_id uuid;
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_movimientos'::regclass
      AND conname='tesoreria_movimientos_beneficiario_length_check'
  ) THEN
    ALTER TABLE public.tesoreria_movimientos
      ADD CONSTRAINT tesoreria_movimientos_beneficiario_length_check
      CHECK (beneficiario IS NULL OR length(btrim(beneficiario)) BETWEEN 2 AND 160);
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.tesoreria_solicitudes_gasto (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid,
  categoria text NOT NULL CHECK (length(btrim(categoria)) BETWEEN 2 AND 100),
  descripcion text NOT NULL CHECK (length(btrim(descripcion)) BETWEEN 2 AND 1000),
  beneficiario text NOT NULL CHECK (length(btrim(beneficiario)) BETWEEN 2 AND 160),
  monto numeric(14,2) NOT NULL CHECK (monto > 0),
  solicitado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aprobado','rechazado','pagado')),
  aprobada_por uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  aprobada_en timestamptz,
  nota_aprobacion text CHECK (nota_aprobacion IS NULL OR length(nota_aprobacion) <= 500),
  movimiento_id uuid REFERENCES public.tesoreria_movimientos(id) ON DELETE SET NULL,
  pagada_por uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  pagada_en timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT tesoreria_solicitudes_gasto_actividad_fk
    FOREIGN KEY (actividad_id)
    REFERENCES public.tesoreria_actividades(id) ON DELETE SET NULL
);
CREATE INDEX IF NOT EXISTS tesoreria_solicitudes_gasto_org_estado_idx
  ON public.tesoreria_solicitudes_gasto(organizacion_id, estado, created_at DESC);
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_movimientos'::regclass
      AND conname='tesoreria_movimientos_solicitud_gasto_fk'
  ) THEN
    ALTER TABLE public.tesoreria_movimientos
      ADD CONSTRAINT tesoreria_movimientos_solicitud_gasto_fk
      FOREIGN KEY (solicitud_gasto_id)
      REFERENCES public.tesoreria_solicitudes_gasto(id) ON DELETE SET NULL;
  END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS tesoreria_movimientos_solicitud_gasto_unique
  ON public.tesoreria_movimientos(solicitud_gasto_id)
  WHERE solicitud_gasto_id IS NOT NULL;
GRANT INSERT (beneficiario, solicitud_gasto_id)
  ON public.tesoreria_movimientos TO authenticated;
GRANT UPDATE (beneficiario, solicitud_gasto_id)
  ON public.tesoreria_movimientos TO authenticated;

ALTER TABLE public.tesoreria_solicitudes_gasto ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_solicitudes_gasto FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.tesoreria_solicitudes_gasto TO authenticated;
DROP POLICY IF EXISTS tesoreria_solicitudes_gasto_leer ON public.tesoreria_solicitudes_gasto;
CREATE POLICY tesoreria_solicitudes_gasto_leer ON public.tesoreria_solicitudes_gasto
FOR SELECT TO authenticated
USING (public.coral_puede_ver_tesoreria(organizacion_id));
DROP POLICY IF EXISTS tesoreria_solicitudes_gasto_insertar ON public.tesoreria_solicitudes_gasto;
CREATE POLICY tesoreria_solicitudes_gasto_insertar ON public.tesoreria_solicitudes_gasto
FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_tesoreria(organizacion_id)
  AND solicitado_por=(SELECT auth.uid())
  AND estado='pendiente'
  AND aprobada_por IS NULL
  AND movimiento_id IS NULL
);

CREATE OR REPLACE FUNCTION public.coral_es_tesorero_asignado(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
      WHERE c.organizacion_id=p_organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN
          ('tesorero 1','tesorero 2','primer tesorero','segundo tesorero')
    );
$$;
REVOKE ALL ON FUNCTION public.coral_es_tesorero_asignado(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_tesorero_asignado(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_aprobar_gasto(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_es_tesorero_asignado(p_organizacion_id)
    OR public.coral_es_lider_org(p_organizacion_id)
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
      WHERE c.organizacion_id=p_organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN
          ('primer lider','segundo lider','tercer lider','lider 1','lider 2','lider 3')
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_aprobar_gasto(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_aprobar_gasto(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_ver_tesoreria(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_es_lider_org(p_organizacion_id)
    OR public.coral_puede_gestionar_tesoreria(p_organizacion_id)
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
      WHERE c.organizacion_id=p_organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN
          ('primer lider','segundo lider','tercer lider','lider 1','lider 2','lider 3')
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_tesoreria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_tesoreria(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_resolver_solicitud_gasto(
  p_solicitud_id uuid,
  p_aprobar boolean,
  p_nota text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
BEGIN
  SELECT * INTO v_solicitud
  FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró la solicitud de gasto.'; END IF;
  IF NOT public.coral_puede_aprobar_gasto(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para aprobar gastos.';
  END IF;
  IF v_solicitud.solicitado_por=(SELECT auth.uid()) THEN
    RAISE EXCEPTION 'La persona que solicita el gasto no puede aprobarlo.';
  END IF;
  IF v_solicitud.estado <> 'pendiente' THEN
    RAISE EXCEPTION 'La solicitud ya fue revisada.';
  END IF;
  UPDATE public.tesoreria_solicitudes_gasto
  SET estado=CASE WHEN p_aprobar THEN 'aprobado' ELSE 'rechazado' END,
      aprobada_por=(SELECT auth.uid()), aprobada_en=now(),
      nota_aprobacion=NULLIF(left(btrim(COALESCE(p_nota,'')),500),''),
      updated_at=now()
  WHERE id=p_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_resolver_solicitud_gasto(uuid,boolean,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_resolver_solicitud_gasto(uuid,boolean,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_registrar_pago_solicitud(
  p_solicitud_id uuid,
  p_forma_pago text,
  p_comprobante_path text DEFAULT NULL,
  p_referencia text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_movimiento_id uuid;
BEGIN
  IF NOT public.coral_es_tesorero_asignado(
    (SELECT s.organizacion_id FROM public.tesoreria_solicitudes_gasto s WHERE s.id=p_solicitud_id)
  ) THEN
    RAISE EXCEPTION 'Solo Tesorería puede registrar el pago.';
  END IF;
  SELECT * INTO v_solicitud
  FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR v_solicitud.estado <> 'aprobado' THEN
    RAISE EXCEPTION 'El gasto debe estar aprobado antes de pagarse.';
  END IF;
  IF p_forma_pago NOT IN ('efectivo','qr') THEN
    RAISE EXCEPTION 'La forma de pago no es válida.';
  END IF;
  IF p_forma_pago='qr' AND p_comprobante_path IS NULL THEN
    RAISE EXCEPTION 'Adjunta el comprobante del pago QR.';
  END IF;
  IF NOT public.coral_tesoreria_periodo_abierto(v_solicitud.organizacion_id,current_date) THEN
    RAISE EXCEPTION 'El mes actual está cerrado. Registra el pago en un periodo abierto.';
  END IF;
  INSERT INTO public.tesoreria_movimientos(
    organizacion_id, tipo, categoria, descripcion, monto, fecha, referencia,
    forma_pago, comprobante_path, beneficiario, actividad_id,
    solicitud_gasto_id, registrado_por, actualizado_por
  ) VALUES (
    v_solicitud.organizacion_id, 'gasto', v_solicitud.categoria,
    v_solicitud.descripcion, v_solicitud.monto, current_date,
    NULLIF(left(btrim(COALESCE(p_referencia,'')),200),''),
    p_forma_pago, p_comprobante_path, v_solicitud.beneficiario,
    v_solicitud.actividad_id, v_solicitud.id,
    (SELECT auth.uid()), (SELECT auth.uid())
  ) RETURNING id INTO v_movimiento_id;
  UPDATE public.tesoreria_solicitudes_gasto
  SET estado='pagado', movimiento_id=v_movimiento_id,
      pagada_por=(SELECT auth.uid()), pagada_en=now(), updated_at=now()
  WHERE id=v_solicitud.id;
  RETURN v_movimiento_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_validar_solicitud_gasto()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_estado text;
BEGIN
  -- Preserve edits to expenses recorded before approval workflow existed.
  IF TG_OP='UPDATE' AND OLD.tipo='gasto'
    AND OLD.solicitud_gasto_id IS NULL AND NEW.solicitud_gasto_id IS NULL THEN
    RETURN NEW;
  END IF;
  IF NEW.tipo='gasto' THEN
    IF NEW.solicitud_gasto_id IS NULL THEN
      RAISE EXCEPTION 'Todo gasto debe tener una solicitud aprobada.';
    END IF;
    SELECT estado INTO v_estado
    FROM public.tesoreria_solicitudes_gasto
    WHERE id=NEW.solicitud_gasto_id
      AND organizacion_id=NEW.organizacion_id;
    IF v_estado IS NULL OR (
      v_estado <> 'aprobado'
      AND NOT (TG_OP='UPDATE' AND OLD.solicitud_gasto_id=NEW.solicitud_gasto_id AND v_estado='pagado')
    ) THEN
      RAISE EXCEPTION 'Todo gasto debe tener una solicitud aprobada.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_validar_solicitud_gasto ON public.tesoreria_movimientos;
CREATE TRIGGER coral_tesoreria_validar_solicitud_gasto
BEFORE INSERT OR UPDATE OF tipo, solicitud_gasto_id, organizacion_id
ON public.tesoreria_movimientos FOR EACH ROW
EXECUTE FUNCTION public.coral_tesoreria_validar_solicitud_gasto();

-- Allow an optional cash receipt, while requiring evidence for every QR payment.
ALTER TABLE public.tesoreria_movimientos
  DROP CONSTRAINT IF EXISTS tesoreria_movimientos_comprobante_qr_check;
ALTER TABLE public.tesoreria_movimientos
  ADD CONSTRAINT tesoreria_movimientos_comprobante_qr_check
  CHECK (forma_pago='efectivo' OR (forma_pago='qr' AND comprobante_path IS NOT NULL));

CREATE TABLE IF NOT EXISTS public.tesoreria_cierres (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  periodo_tipo text NOT NULL CHECK (periodo_tipo IN ('dia','mes')),
  fecha_inicio date NOT NULL,
  fecha_fin date NOT NULL,
  saldo_sistema_efectivo numeric(14,2) NOT NULL,
  saldo_sistema_qr numeric(14,2) NOT NULL,
  saldo_contado_efectivo numeric(14,2) NOT NULL CHECK (saldo_contado_efectivo >= 0),
  saldo_observado_qr numeric(14,2) NOT NULL CHECK (saldo_observado_qr >= 0),
  nota text CHECK (nota IS NULL OR length(nota) <= 1000),
  cerrado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  estado text NOT NULL DEFAULT 'pendiente_revision'
    CHECK (estado IN ('pendiente_revision','revisado','observado')),
  revisado_por uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  nota_revision text CHECK (nota_revision IS NULL OR length(nota_revision) <= 500),
  cerrado_en timestamptz NOT NULL DEFAULT now(),
  revisado_en timestamptz,
  CONSTRAINT tesoreria_cierres_fecha_check CHECK (fecha_fin >= fecha_inicio),
  CONSTRAINT tesoreria_cierres_periodo_unique UNIQUE (organizacion_id, periodo_tipo, fecha_inicio)
);
CREATE OR REPLACE FUNCTION public.coral_tesoreria_validar_cierre()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF NEW.fecha_fin >= current_date THEN
    RAISE EXCEPTION 'Solo se puede cerrar un período que ya terminó.';
  END IF;
  IF NEW.periodo_tipo='dia' AND NEW.fecha_inicio<>NEW.fecha_fin THEN
    RAISE EXCEPTION 'Un cierre diario debe tener la misma fecha de inicio y fin.';
  END IF;
  IF NEW.periodo_tipo='mes' AND (
    NEW.fecha_inicio<>date_trunc('month',NEW.fecha_inicio)::date
    OR NEW.fecha_fin<>(date_trunc('month',NEW.fecha_inicio)+interval '1 month - 1 day')::date
  ) THEN
    RAISE EXCEPTION 'El cierre mensual debe abarcar el mes completo.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_validar_cierre ON public.tesoreria_cierres;
CREATE TRIGGER coral_tesoreria_validar_cierre
BEFORE INSERT ON public.tesoreria_cierres
FOR EACH ROW EXECUTE FUNCTION public.coral_tesoreria_validar_cierre();
CREATE INDEX IF NOT EXISTS tesoreria_cierres_org_fecha_idx
  ON public.tesoreria_cierres(organizacion_id, fecha_inicio DESC);
ALTER TABLE public.tesoreria_cierres ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_cierres FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.tesoreria_cierres TO authenticated;
DROP POLICY IF EXISTS tesoreria_cierres_leer ON public.tesoreria_cierres;
CREATE POLICY tesoreria_cierres_leer ON public.tesoreria_cierres
FOR SELECT TO authenticated USING (public.coral_puede_ver_tesoreria(organizacion_id));
DROP POLICY IF EXISTS tesoreria_cierres_insertar ON public.tesoreria_cierres;
CREATE POLICY tesoreria_cierres_insertar ON public.tesoreria_cierres
FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_tesoreria(organizacion_id)
  AND cerrado_por=(SELECT auth.uid())
  AND estado='pendiente_revision' AND revisado_por IS NULL
);

CREATE OR REPLACE FUNCTION public.coral_tesoreria_revisar_cierre(
  p_cierre_id uuid,
  p_aprobar boolean,
  p_nota text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cierre public.tesoreria_cierres%ROWTYPE;
BEGIN
  SELECT * INTO v_cierre FROM public.tesoreria_cierres
  WHERE id=p_cierre_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró el cierre.'; END IF;
  IF NOT public.coral_puede_aprobar_gasto(v_cierre.organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para revisar cierres.';
  END IF;
  IF v_cierre.cerrado_por=(SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Otra persona debe revisar este cierre.';
  END IF;
  IF v_cierre.estado <> 'pendiente_revision' THEN
    RAISE EXCEPTION 'El cierre ya fue revisado.';
  END IF;
  UPDATE public.tesoreria_cierres
  SET estado=CASE WHEN p_aprobar THEN 'revisado' ELSE 'observado' END,
      revisado_por=(SELECT auth.uid()),
      nota_revision=NULLIF(left(btrim(COALESCE(p_nota,'')),500),''),
      revisado_en=now()
  WHERE id=p_cierre_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_revisar_cierre(uuid,boolean,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_revisar_cierre(uuid,boolean,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_periodo_abierto(
  p_organizacion_id uuid, p_fecha date
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM public.tesoreria_cierres c
    WHERE c.organizacion_id=p_organizacion_id AND c.periodo_tipo='mes'
      AND p_fecha BETWEEN c.fecha_inicio AND c.fecha_fin
  );
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_periodo_abierto(uuid,date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_periodo_abierto(uuid,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_validar_periodo_abierto()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP <> 'INSERT' AND NOT public.coral_tesoreria_periodo_abierto(OLD.organizacion_id,OLD.fecha) THEN
    RAISE EXCEPTION 'El mes de este movimiento está cerrado. Registra una corrección nueva en un periodo abierto.';
  END IF;
  IF TG_OP <> 'DELETE' AND NOT public.coral_tesoreria_periodo_abierto(NEW.organizacion_id,NEW.fecha) THEN
    RAISE EXCEPTION 'El mes de este movimiento está cerrado. Registra una corrección nueva en un periodo abierto.';
  END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; ELSE RETURN NEW; END IF;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_validar_periodo_abierto ON public.tesoreria_movimientos;
CREATE TRIGGER coral_tesoreria_validar_periodo_abierto
BEFORE INSERT OR UPDATE OR DELETE ON public.tesoreria_movimientos
FOR EACH ROW EXECUTE FUNCTION public.coral_tesoreria_validar_periodo_abierto();

CREATE OR REPLACE FUNCTION public.coral_tesoreria_saldos_actuales(p_organizacion_id uuid)
RETURNS TABLE (efectivo numeric, qr numeric, total numeric)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_es_miembro_activo(p_organizacion_id) THEN
    RAISE EXCEPTION 'Debes ser miembro activo de esta organización.';
  END IF;
  RETURN QUERY
  SELECT
    COALESCE(MAX(c.saldo_inicial_efectivo),0) + COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='efectivo'),0)
      - COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='efectivo'),0),
    COALESCE(MAX(c.saldo_inicial_qr),0) + COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='qr'),0)
      - COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='qr'),0),
    COALESCE(MAX(c.saldo_inicial_efectivo),0) + COALESCE(MAX(c.saldo_inicial_qr),0)
      + COALESCE(SUM(CASE WHEN m.tipo='ingreso' THEN m.monto WHEN m.tipo='gasto' THEN -m.monto ELSE 0 END),0)
  FROM (SELECT 1) base
  LEFT JOIN public.tesoreria_configuracion c ON c.organizacion_id=p_organizacion_id
  LEFT JOIN public.tesoreria_movimientos m ON m.organizacion_id=p_organizacion_id
    AND (c.saldo_inicial_desde IS NULL OR m.fecha >= c.saldo_inicial_desde);
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_saldos_actuales(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_saldos_actuales(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_resumen_actividades_economicas(p_organizacion_id uuid)
RETURNS TABLE (id uuid, nombre text, fecha date, ganancia numeric, saldo_caja numeric)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_saldo numeric;
BEGIN
  IF NOT public.coral_es_miembro_activo(p_organizacion_id) THEN
    RAISE EXCEPTION 'Debes ser miembro activo de esta organización.';
  END IF;
  SELECT s.total INTO v_saldo
  FROM public.coral_tesoreria_saldos_actuales(p_organizacion_id) s;
  RETURN QUERY
  SELECT a.id, a.nombre, a.fecha,
    COALESCE(SUM(CASE WHEN m.tipo='ingreso' THEN m.monto WHEN m.tipo='gasto' THEN -m.monto ELSE 0 END),0)::numeric,
    COALESCE(v_saldo,0)
  FROM public.tesoreria_actividades a
  LEFT JOIN public.tesoreria_movimientos m ON m.actividad_id=a.id AND m.organizacion_id=a.organizacion_id
  WHERE a.organizacion_id=p_organizacion_id
  GROUP BY a.id
  ORDER BY a.fecha DESC, a.created_at DESC;
  IF NOT FOUND THEN
    RETURN QUERY SELECT NULL::uuid,NULL::text,NULL::date,0::numeric,COALESCE(v_saldo,0);
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_resumen_actividades_economicas(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_resumen_actividades_economicas(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_nombres_registradores(p_organizacion_id uuid)
RETURNS TABLE (usuario_id uuid, nombre text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_ver_tesoreria(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes acceso al detalle de Tesorería.';
  END IF;
  RETURN QUERY
  SELECT DISTINCT personas.usuario_id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),NULLIF(btrim(u.nombre),''),
      NULLIF(btrim(u.usuario),''),'Usuario '||left(personas.usuario_id::text,8))::text
  FROM (
    SELECT m.registrado_por AS usuario_id FROM public.tesoreria_movimientos m
      WHERE m.organizacion_id=p_organizacion_id
    UNION
    SELECT s.solicitado_por FROM public.tesoreria_solicitudes_gasto s
      WHERE s.organizacion_id=p_organizacion_id
  ) personas
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=personas.usuario_id
  LEFT JOIN public.usuarios u ON u.id=personas.usuario_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_nombres_registradores(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_nombres_registradores(uuid) TO authenticated;

