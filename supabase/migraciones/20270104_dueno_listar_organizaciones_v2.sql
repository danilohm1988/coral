-- Lectura comercial del dueño global sin depender de organizaciones.propietario_id.
-- Solo define una función; no inserta ni actualiza datos.
CREATE OR REPLACE FUNCTION public.coral_dueno_listar_organizaciones_v2()
RETURNS TABLE (
  organizacion_id uuid,
  organizacion_nombre text,
  organizacion_descripcion text,
  organizacion_estado text,
  creada_en timestamptz,
  lider_nombre text,
  lider_email text,
  lider_celular text,
  miembros_activos bigint,
  plan text,
  suscripcion_estado text,
  inicia_en timestamptz,
  prueba_hasta timestamptz,
  periodo_hasta timestamptz,
  pagos_mes bigint,
  ingresos_mes numeric,
  ultimo_pago_en timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global'
      AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede consultar las organizaciones.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    o.id,
    o.nombre,
    o.descripcion,
    o.estado,
    o.created_at,
    COALESCE(NULLIF(btrim(pm.nombre_completo), ''), u.email, 'Líder sin perfil'),
    u.email::text,
    pm.celular,
    COALESCE(miembros.total, 0)::bigint,
    s.plan,
    s.estado,
    s.inicia_en,
    s.prueba_hasta,
    s.periodo_hasta,
    COALESCE(pagos.cantidad, 0)::bigint,
    COALESCE(pagos.total, 0)::numeric,
    pagos.ultimo_pago
  FROM public.organizaciones o
  LEFT JOIN LATERAL (
    SELECT m.usuario_id
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id = o.id
      AND m.estado = 'activo'
      AND m.rol = 'propietario'
    ORDER BY m.fecha_ingreso DESC NULLS LAST, m.created_at DESC
    LIMIT 1
  ) lider ON true
  LEFT JOIN public.suscripciones s ON s.organizacion_id = o.id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id = lider.usuario_id
  LEFT JOIN auth.users u ON u.id = lider.usuario_id
  LEFT JOIN LATERAL (
    SELECT count(*) AS total
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id = o.id AND m.estado = 'activo'
  ) miembros ON true
  LEFT JOIN LATERAL (
    SELECT
      count(*) FILTER (
        WHERE p.created_at >= date_trunc('month', now())
          AND p.created_at < date_trunc('month', now()) + interval '1 month'
      ) AS cantidad,
      COALESCE(sum(p.monto) FILTER (
        WHERE p.created_at >= date_trunc('month', now())
          AND p.created_at < date_trunc('month', now()) + interval '1 month'
      ), 0) AS total,
      max(p.created_at) AS ultimo_pago
    FROM public.pagos_suscripcion p
    WHERE p.organizacion_id = o.id
  ) pagos ON true
  ORDER BY o.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_dueno_listar_organizaciones_v2() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_dueno_listar_organizaciones_v2() TO authenticated;

-- Convierte moneda a text para coincidir con el tipo declarado en RETURNS TABLE.
CREATE OR REPLACE FUNCTION public.coral_dueno_listar_solicitudes_suscripcion()
RETURNS TABLE (
  id uuid,
  usuario_id uuid,
  usuario_email text,
  nombre_organizacion text,
  monto numeric,
  moneda text,
  estado text,
  observaciones_usuario text,
  observaciones_admin text,
  organizacion_id uuid,
  created_at timestamptz
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global' AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede consultar solicitudes.' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT s.id, s.usuario_id, u.email::text, s.nombre_organizacion,
    s.monto, s.moneda::text, s.estado, s.observaciones_usuario,
    s.observaciones_admin, s.organizacion_id, s.created_at
  FROM public.solicitudes_suscripcion s
  LEFT JOIN auth.users u ON u.id = s.usuario_id
  ORDER BY s.created_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_dueno_listar_solicitudes_suscripcion() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_dueno_listar_solicitudes_suscripcion() TO authenticated;

-- Reemplaza la aprobación para guardar el rol en la columna usada por la app.
CREATE OR REPLACE FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(
  p_solicitud_id uuid,
  p_aprobar boolean,
  p_observaciones text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.solicitudes_suscripcion%ROWTYPE;
  v_organizacion_id uuid;
  v_desde timestamptz := now();
  v_hasta timestamptz := now() + interval '1 month';
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global' AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede revisar solicitudes.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_solicitud
  FROM public.solicitudes_suscripcion
  WHERE id = p_solicitud_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Solicitud no encontrada.' USING ERRCODE = 'P0002';
  END IF;
  IF v_solicitud.estado <> 'pendiente' THEN
    RAISE EXCEPTION 'La solicitud ya fue revisada.' USING ERRCODE = '22023';
  END IF;
  IF p_aprobar IS NULL THEN
    RAISE EXCEPTION 'Indica si se aprobará la solicitud.' USING ERRCODE = '22023';
  END IF;

  IF NOT p_aprobar THEN
    UPDATE public.solicitudes_suscripcion
    SET estado = 'rechazada', revisado_por = (SELECT auth.uid()),
        revisado_en = now(),
        observaciones_admin = NULLIF(btrim(COALESCE(p_observaciones, '')), '')
    WHERE id = p_solicitud_id;
    RETURN jsonb_build_object('estado', 'rechazada');
  END IF;

  IF v_solicitud.monto <> 70 OR upper(v_solicitud.moneda) <> 'BOB' THEN
    RAISE EXCEPTION 'El importe solicitado no coincide con la tarifa mensual vigente.'
      USING ERRCODE = '22023';
  END IF;
  IF length(btrim(v_solicitud.nombre_organizacion)) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION 'El nombre de la iglesia debe tener entre 2 y 120 caracteres.'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.organizaciones(nombre, creada_por)
  VALUES (btrim(v_solicitud.nombre_organizacion), v_solicitud.usuario_id)
  RETURNING id INTO v_organizacion_id;

  INSERT INTO public.organizacion_miembros(
    organizacion_id, usuario_id, rol, estado, fecha_ingreso
  ) VALUES (
    v_organizacion_id, v_solicitud.usuario_id, 'propietario', 'activo', now()
  )
  ON CONFLICT (organizacion_id, usuario_id) DO UPDATE
    SET rol = EXCLUDED.rol,
        estado = EXCLUDED.estado,
        fecha_ingreso = EXCLUDED.fecha_ingreso;

  INSERT INTO public.suscripciones(
    organizacion_id, plan, estado, inicia_en, periodo_hasta
  ) VALUES (
    v_organizacion_id, 'ilimitado', 'activa', v_desde, v_hasta
  );

  INSERT INTO public.pagos_suscripcion(
    organizacion_id, confirmado_por, monto, moneda, periodo_desde, periodo_hasta
  ) VALUES (
    v_organizacion_id, (SELECT auth.uid()), 70, 'BOB', v_desde, v_hasta
  );

  UPDATE public.solicitudes_suscripcion
  SET estado = 'aprobada', revisado_por = (SELECT auth.uid()),
      revisado_en = now(), organizacion_id = v_organizacion_id,
      observaciones_admin = NULLIF(btrim(COALESCE(p_observaciones, '')), '')
  WHERE id = p_solicitud_id;

  RETURN jsonb_build_object(
    'estado', 'aprobada', 'organizacion_id', v_organizacion_id,
    'periodo_hasta', v_hasta, 'monto', 70, 'moneda', 'BOB'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(uuid, boolean, text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(uuid, boolean, text)
  TO authenticated;
