-- Vincula cada solicitud de fondos con la actividad compartida del calendario.
BEGIN;

ALTER TABLE public.tesoreria_solicitudes_gasto
  ADD COLUMN IF NOT EXISTS calendario_actividad_id uuid
    REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS tesoreria_solicitudes_calendario_actividad_idx
  ON public.tesoreria_solicitudes_gasto(calendario_actividad_id)
  WHERE calendario_actividad_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  p_cargo_id uuid,
  p_calendario_actividad_id uuid,
  p_actividad_nombre text,
  p_descripcion text,
  p_beneficiario text,
  p_monto numeric
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_actividad_nombre text;
  v_solicitud_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para solicitar fondos.';
  END IF;

  SELECT c.nombre INTO v_cargo_nombre
  FROM public.organizacion_cargos_directiva c
  WHERE c.id = p_cargo_id
    AND (
      EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        WHERE m.id = c.asignado_miembro_id
          AND m.organizacion_id = c.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
      )
      OR EXISTS (
        SELECT 1
        FROM public.organizacion_cargo_apoyos ca
        JOIN public.organizacion_miembros m
          ON m.id = ca.organizacion_miembro_id
         AND m.organizacion_id = ca.organizacion_id
        WHERE ca.cargo_id = c.id
          AND ca.organizacion_id = c.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
      )
    );
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Solo una persona asignada a esta cartera puede solicitar fondos.';
  END IF;

  SELECT * INTO v_miembro
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id = (
      SELECT c.organizacion_id
      FROM public.organizacion_cargos_directiva c
      WHERE c.id = p_cargo_id
    )
    AND m.usuario_id = (SELECT auth.uid())
    AND m.estado = 'activo';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Se requiere membresía activa en la organización.';
  END IF;

  IF p_calendario_actividad_id IS NOT NULL THEN
    SELECT a.titulo INTO v_actividad_nombre
    FROM public.organizacion_calendario_actividades a
    WHERE a.id = p_calendario_actividad_id
      AND a.organizacion_id = v_miembro.organizacion_id
      AND a.estado = 'programada';
    IF NOT FOUND THEN
      RAISE EXCEPTION 'La actividad seleccionada no existe, no pertenece a esta organización o ya no está programada.';
    END IF;
  ELSE
    v_actividad_nombre := btrim(COALESCE(p_actividad_nombre, ''));
  END IF;

  IF length(v_actividad_nombre) NOT BETWEEN 3 AND 160
     OR length(btrim(COALESCE(p_descripcion, ''))) NOT BETWEEN 3 AND 1000
     OR length(btrim(COALESCE(p_beneficiario, ''))) NOT BETWEEN 2 AND 160
     OR p_monto IS NULL OR p_monto <= 0 THEN
    RAISE EXCEPTION 'Completa actividad, motivo, responsable y un monto válido.';
  END IF;

  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, calendario_actividad_id, categoria,
    descripcion, beneficiario, monto, solicitado_por, cargo_solicitante_id,
    cargo_solicitante_nombre, es_anticipo, actividad_nombre
  ) VALUES (
    v_miembro.organizacion_id, NULL, p_calendario_actividad_id, 'Anticipo',
    btrim(p_descripcion), btrim(p_beneficiario), p_monto, (SELECT auth.uid()),
    p_cargo_id, v_cargo_nombre, true, v_actividad_nombre
  ) RETURNING id INTO v_solicitud_id;

  RETURN v_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  uuid, uuid, text, text, text, numeric
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  uuid, uuid, text, text, text, numeric
) TO authenticated;

-- El movimiento del libro de caja conserva el nombre del calendario para
-- que Tesorería pueda identificar el evento al registrar la entrega.
CREATE OR REPLACE FUNCTION public.coral_tesoreria_registrar_pago_solicitud(
  p_solicitud_id uuid,
  p_forma_pago text,
  p_comprobante_path text DEFAULT NULL,
  p_referencia text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_movimiento_id uuid;
  v_referencia text;
  v_descripcion text;
BEGIN
  SELECT * INTO v_solicitud
  FROM public.tesoreria_solicitudes_gasto
  WHERE id = p_solicitud_id
  FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_es_tesorero_asignado(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo Tesorería puede registrar la entrega.';
  END IF;
  IF v_solicitud.estado <> 'aprobado' THEN
    RAISE EXCEPTION 'La solicitud debe estar aprobada antes de pagarse.';
  END IF;
  IF p_forma_pago IS NULL OR p_forma_pago NOT IN ('efectivo', 'qr') THEN
    RAISE EXCEPTION 'La forma de pago no es válida.';
  END IF;
  IF p_forma_pago = 'qr' AND p_comprobante_path IS NULL THEN
    RAISE EXCEPTION 'Adjunta el comprobante del pago QR.';
  END IF;
  IF NOT public.coral_tesoreria_periodo_abierto(v_solicitud.organizacion_id, current_date) THEN
    RAISE EXCEPTION 'El mes actual está cerrado. Registra el pago en un periodo abierto.';
  END IF;

  v_referencia := NULLIF(left(btrim(COALESCE(p_referencia, '')), 200), '');
  v_descripcion := CASE
    WHEN v_solicitud.es_anticipo THEN left(
      'Anticipo para ' || v_solicitud.actividad_nombre || ': ' || v_solicitud.descripcion,
      1000
    )
    ELSE v_solicitud.descripcion
  END;

  INSERT INTO public.tesoreria_movimientos(
    organizacion_id, tipo, categoria, descripcion, monto, fecha, referencia,
    forma_pago, comprobante_path, beneficiario, actividad_id,
    solicitud_gasto_id, registrado_por, actualizado_por
  ) VALUES (
    v_solicitud.organizacion_id, 'gasto', v_solicitud.categoria,
    v_descripcion, v_solicitud.monto, current_date, v_referencia,
    p_forma_pago, p_comprobante_path, v_solicitud.beneficiario,
    v_solicitud.actividad_id, v_solicitud.id,
    (SELECT auth.uid()), (SELECT auth.uid())
  ) RETURNING id INTO v_movimiento_id;

  UPDATE public.tesoreria_solicitudes_gasto
  SET estado = 'pagado', movimiento_id = v_movimiento_id,
      pagada_por = (SELECT auth.uid()), pagada_en = now(), updated_at = now(),
      forma_entrega = p_forma_pago,
      comprobante_entrega_path = p_comprobante_path,
      referencia_entrega = v_referencia
  WHERE id = v_solicitud.id;

  RETURN v_movimiento_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(
  uuid, text, text, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(
  uuid, text, text, text
) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
