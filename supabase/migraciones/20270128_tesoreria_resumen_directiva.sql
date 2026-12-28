-- La directiva puede consultar únicamente el saldo total de caja.
-- Los titulares y apoyos autorizados de Tesorería conservan el módulo completo.
CREATE OR REPLACE FUNCTION public.coral_puede_ver_resumen_tesoreria(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_es_lider_org(p_organizacion_id)
    OR public.coral_puede_gestionar_tesoreria(p_organizacion_id)
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id = c.asignado_miembro_id
       AND m.organizacion_id = c.organizacion_id
      WHERE c.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
    )
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargo_apoyos a
      JOIN public.organizacion_miembros m
        ON m.id = a.organizacion_miembro_id
       AND m.organizacion_id = a.organizacion_id
      WHERE a.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_resumen_tesoreria(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_resumen_tesoreria(uuid)
  TO authenticated;

-- El acceso al libro, comprobantes y datos de actividad queda solo para
-- Tesorería. El resto de la directiva usa la función de resumen anterior.
CREATE OR REPLACE FUNCTION public.coral_puede_ver_tesoreria(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_puede_gestionar_tesoreria(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_tesoreria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_tesoreria(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_saldos_actuales(
  p_organizacion_id uuid
)
RETURNS TABLE (efectivo numeric, qr numeric, total numeric)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT public.coral_puede_ver_resumen_tesoreria(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes acceso al saldo de Tesorería.';
  END IF;

  RETURN QUERY
  SELECT
    COALESCE(MAX(c.saldo_inicial_efectivo), 0)
      + COALESCE(SUM(m.monto) FILTER (
          WHERE m.tipo = 'ingreso' AND m.forma_pago = 'efectivo'
        ), 0)
      - COALESCE(SUM(m.monto) FILTER (
          WHERE m.tipo = 'gasto' AND m.forma_pago = 'efectivo'
        ), 0),
    COALESCE(MAX(c.saldo_inicial_qr), 0)
      + COALESCE(SUM(m.monto) FILTER (
          WHERE m.tipo = 'ingreso' AND m.forma_pago = 'qr'
        ), 0)
      - COALESCE(SUM(m.monto) FILTER (
          WHERE m.tipo = 'gasto' AND m.forma_pago = 'qr'
        ), 0),
    COALESCE(MAX(c.saldo_inicial_efectivo), 0)
      + COALESCE(MAX(c.saldo_inicial_qr), 0)
      + COALESCE(SUM(
          CASE
            WHEN m.tipo = 'ingreso' THEN m.monto
            WHEN m.tipo = 'gasto' THEN -m.monto
            ELSE 0
          END
        ), 0)
  FROM (SELECT 1) base
  LEFT JOIN public.tesoreria_configuracion c
    ON c.organizacion_id = p_organizacion_id
  LEFT JOIN public.tesoreria_movimientos m
    ON m.organizacion_id = p_organizacion_id
   AND (c.saldo_inicial_desde IS NULL OR m.fecha >= c.saldo_inicial_desde);
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_saldos_actuales(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_saldos_actuales(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_resumen_actividades_economicas(
  p_organizacion_id uuid
)
RETURNS TABLE (
  id uuid,
  nombre text,
  fecha date,
  ganancia numeric,
  saldo_caja numeric
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_saldo numeric;
BEGIN
  IF NOT public.coral_puede_ver_resumen_tesoreria(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes acceso al resumen de Tesorería.';
  END IF;

  SELECT s.total INTO v_saldo
  FROM public.coral_tesoreria_saldos_actuales(p_organizacion_id) s;

  -- La directiva recibe saldo total, sin nombres ni ganancias por actividad.
  IF NOT public.coral_puede_gestionar_tesoreria(p_organizacion_id) THEN
    RETURN QUERY
    SELECT NULL::uuid, NULL::text, NULL::date, 0::numeric,
      COALESCE(v_saldo, 0);
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    a.id,
    a.nombre,
    a.fecha,
    COALESCE(SUM(
      CASE
        WHEN m.tipo = 'ingreso' THEN m.monto
        WHEN m.tipo = 'gasto' THEN -m.monto
        ELSE 0
      END
    ), 0)::numeric,
    COALESCE(v_saldo, 0)
  FROM public.tesoreria_actividades a
  LEFT JOIN public.tesoreria_movimientos m
    ON m.actividad_id = a.id
   AND m.organizacion_id = a.organizacion_id
  WHERE a.organizacion_id = p_organizacion_id
  GROUP BY a.id
  ORDER BY a.fecha DESC, a.created_at DESC;

  IF NOT FOUND THEN
    RETURN QUERY
    SELECT NULL::uuid, NULL::text, NULL::date, 0::numeric,
      COALESCE(v_saldo, 0);
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_resumen_actividades_economicas(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_resumen_actividades_economicas(uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
