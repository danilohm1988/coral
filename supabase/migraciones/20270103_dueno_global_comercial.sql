-- Administración comercial de Coral por el dueño global.
-- Expone datos de cuenta y pagos confirmados, nunca filas de miembros.

CREATE TABLE IF NOT EXISTS public.solicitudes_suscripcion (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  nombre_organizacion text NOT NULL,
  plan_solicitado text NOT NULL DEFAULT 'Suscripción Coral',
  monto numeric(10,2) NOT NULL DEFAULT 70 CHECK (monto > 0),
  moneda text NOT NULL DEFAULT 'BOB' CHECK (moneda = 'BOB'),
  observaciones_usuario text,
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente', 'aprobada', 'rechazada', 'cancelada')),
  revisado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  revisado_en timestamptz,
  observaciones_admin text,
  organizacion_id uuid REFERENCES public.organizaciones(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.solicitudes_suscripcion ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.solicitudes_suscripcion FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.solicitudes_suscripcion TO authenticated;
DROP POLICY IF EXISTS solicitudes_suscripcion_leer_propia
  ON public.solicitudes_suscripcion;
CREATE POLICY solicitudes_suscripcion_leer_propia
  ON public.solicitudes_suscripcion FOR SELECT TO authenticated
  USING (usuario_id = (SELECT auth.uid()));
DROP POLICY IF EXISTS solicitudes_suscripcion_crear_propia
  ON public.solicitudes_suscripcion;
CREATE POLICY solicitudes_suscripcion_crear_propia
  ON public.solicitudes_suscripcion FOR INSERT TO authenticated
  WITH CHECK (usuario_id = (SELECT auth.uid()));

-- Base comercial que las funciones de Coral esperan para cada iglesia.
CREATE TABLE IF NOT EXISTS public.suscripciones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL UNIQUE
    REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  plan text NOT NULL DEFAULT 'prueba'
    CHECK (plan IN ('prueba', 'esencial_100', 'comunidad_500', 'ilimitado')),
  estado text NOT NULL DEFAULT 'prueba'
    CHECK (estado IN ('prueba', 'activa', 'vencida', 'cancelada', 'suspendida')),
  inicia_en timestamptz NOT NULL DEFAULT now(),
  prueba_hasta timestamptz NOT NULL DEFAULT (now() + interval '14 days'),
  periodo_hasta timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.suscripciones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.suscripciones FROM PUBLIC, anon;
GRANT SELECT ON public.suscripciones TO authenticated;
GRANT ALL ON public.suscripciones TO service_role;
DROP POLICY IF EXISTS coral_subscriptions_admin_read ON public.suscripciones;
CREATE POLICY coral_subscriptions_admin_read
  ON public.suscripciones FOR SELECT TO authenticated
  USING (public.coral_es_admin(organizacion_id));

-- Recupera el periodo inicial desde la fecha de alta de cada iglesia.
INSERT INTO public.suscripciones (
  organizacion_id, plan, estado, inicia_en, prueba_hasta
)
SELECT o.id, 'prueba',
  CASE WHEN o.created_at + interval '14 days' > now() THEN 'prueba' ELSE 'vencida' END,
  o.created_at, o.created_at + interval '14 days'
FROM public.organizaciones o
WHERE NOT EXISTS (
  SELECT 1 FROM public.suscripciones s WHERE s.organizacion_id = o.id
);

CREATE TABLE IF NOT EXISTS public.pagos_suscripcion (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE RESTRICT,
  confirmado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  monto numeric(10,2) NOT NULL CHECK (monto > 0),
  moneda text NOT NULL DEFAULT 'BOB' CHECK (moneda = 'BOB'),
  periodo_desde timestamptz NOT NULL,
  periodo_hasta timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (periodo_hasta > periodo_desde)
);

CREATE INDEX IF NOT EXISTS pagos_suscripcion_fecha_idx
  ON public.pagos_suscripcion(created_at DESC);
CREATE INDEX IF NOT EXISTS pagos_suscripcion_organizacion_idx
  ON public.pagos_suscripcion(organizacion_id, created_at DESC);

ALTER TABLE public.pagos_suscripcion ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pagos_suscripcion FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.pagos_suscripcion TO service_role;

CREATE OR REPLACE FUNCTION public.coral_dueno_listar_organizaciones()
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
  LEFT JOIN public.suscripciones s ON s.organizacion_id = o.id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id = o.propietario_id
  LEFT JOIN auth.users u ON u.id = o.propietario_id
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

CREATE OR REPLACE FUNCTION public.coral_dueno_editar_organizacion(
  p_organizacion_id uuid,
  p_nombre text,
  p_descripcion text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global' AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede editar organizaciones.' USING ERRCODE = '42501';
  END IF;
  IF p_nombre IS NULL OR length(btrim(p_nombre)) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION 'El nombre debe tener entre 2 y 120 caracteres.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.organizaciones
  SET nombre = btrim(p_nombre),
      descripcion = NULLIF(btrim(COALESCE(p_descripcion, '')), '')
  WHERE id = p_organizacion_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Organización no encontrada.' USING ERRCODE = 'P0002';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_dueno_cambiar_estado_organizacion(
  p_organizacion_id uuid,
  p_estado text
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global' AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede cambiar el estado.' USING ERRCODE = '42501';
  END IF;
  IF p_estado NOT IN ('activa', 'suspendida') THEN
    RAISE EXCEPTION 'Estado de organización no válido.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.organizaciones SET estado = p_estado WHERE id = p_organizacion_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Organización no encontrada.' USING ERRCODE = 'P0002';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_dueno_confirmar_pago_y_renovar(
  p_organizacion_id uuid
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_suscripcion public.suscripciones%ROWTYPE;
  v_desde timestamptz;
  v_hasta timestamptz;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.roles_globales rg
    WHERE rg.usuario_id = (SELECT auth.uid())
      AND rg.rol = 'dueno_global' AND rg.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'Solo el dueño global puede confirmar pagos.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_suscripcion
  FROM public.suscripciones
  WHERE organizacion_id = p_organizacion_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'La organización no tiene una suscripción.' USING ERRCODE = 'P0002';
  END IF;

  v_desde := CASE
    WHEN v_suscripcion.estado = 'activa'
      AND v_suscripcion.periodo_hasta > now()
      THEN v_suscripcion.periodo_hasta
    ELSE now()
  END;
  v_hasta := v_desde + interval '1 month';

  -- La tarifa pública vigente es un único plan de Bs 70 con acceso completo.
  UPDATE public.suscripciones
  SET plan = 'ilimitado', estado = 'activa', periodo_hasta = v_hasta
  WHERE id = v_suscripcion.id;
  UPDATE public.organizaciones
  SET estado = 'activa'
  WHERE id = p_organizacion_id AND estado = 'suspendida';

  INSERT INTO public.pagos_suscripcion (
    organizacion_id, confirmado_por, monto, moneda, periodo_desde, periodo_hasta
  ) VALUES (
    p_organizacion_id, (SELECT auth.uid()), 70, 'BOB', v_desde, v_hasta
  );

  RETURN jsonb_build_object(
    'monto', 70,
    'moneda', 'BOB',
    'periodo_desde', v_desde,
    'periodo_hasta', v_hasta
  );
END;
$$;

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
    s.monto, s.moneda, s.estado, s.observaciones_usuario,
    s.observaciones_admin, s.organizacion_id, s.created_at
  FROM public.solicitudes_suscripcion s
  LEFT JOIN auth.users u ON u.id = s.usuario_id
  ORDER BY s.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(
  p_solicitud_id uuid,
  p_aprobar boolean,
  p_observaciones text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.solicitudes_suscripcion%ROWTYPE;
  v_organizacion_id uuid;
  v_membresia_id uuid;
  v_rol_id smallint;
  v_slug text;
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

  v_slug := 'coral-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 16);
  INSERT INTO public.organizaciones(nombre, slug, propietario_id)
  VALUES (btrim(v_solicitud.nombre_organizacion), v_slug, v_solicitud.usuario_id)
  RETURNING id INTO v_organizacion_id;

  INSERT INTO public.organizacion_miembros(
    organizacion_id, usuario_id, estado, incorporado_en
  ) VALUES (
    v_organizacion_id, v_solicitud.usuario_id, 'activo', now()
  ) RETURNING id INTO v_membresia_id;

  SELECT id INTO STRICT v_rol_id
  FROM public.organizacion_roles WHERE codigo = 'propietario';
  INSERT INTO public.organizacion_miembro_roles(
    organizacion_miembro_id, organizacion_id, rol_id
  ) VALUES (v_membresia_id, v_organizacion_id, v_rol_id);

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
    'estado', 'aprobada',
    'organizacion_id', v_organizacion_id,
    'periodo_hasta', v_hasta,
    'monto', 70,
    'moneda', 'BOB'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.coral_dueno_listar_organizaciones() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.coral_dueno_editar_organizacion(uuid, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.coral_dueno_cambiar_estado_organizacion(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.coral_dueno_confirmar_pago_y_renovar(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.coral_dueno_listar_solicitudes_suscripcion() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_dueno_listar_organizaciones() TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_dueno_editar_organizacion(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_dueno_cambiar_estado_organizacion(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_dueno_confirmar_pago_y_renovar(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_dueno_listar_solicitudes_suscripcion() TO authenticated;
GRANT EXECUTE ON FUNCTION public.coral_dueno_revisar_solicitud_suscripcion(uuid, boolean, text) TO authenticated;
