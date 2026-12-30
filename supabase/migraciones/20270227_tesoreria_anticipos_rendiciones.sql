-- Anticipos de Tesorería, rendición de gastos y devolución de sobrantes.
BEGIN;

ALTER TABLE public.tesoreria_solicitudes_gasto
  ADD COLUMN IF NOT EXISTS cargo_solicitante_id uuid
    REFERENCES public.organizacion_cargos_directiva(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS cargo_solicitante_nombre text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS es_anticipo boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS actividad_nombre text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS forma_entrega text,
  ADD COLUMN IF NOT EXISTS comprobante_entrega_path text,
  ADD COLUMN IF NOT EXISTS referencia_entrega text;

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
  v_referencia text;
BEGIN
  SELECT * INTO v_solicitud FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_es_tesorero_asignado(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo Tesorería puede registrar la entrega.';
  END IF;
  IF v_solicitud.estado<>'aprobado' THEN
    RAISE EXCEPTION 'La solicitud debe estar aprobada antes de pagarse.';
  END IF;
  IF p_forma_pago IS NULL OR p_forma_pago NOT IN ('efectivo','qr') THEN
    RAISE EXCEPTION 'La forma de pago no es válida.';
  END IF;
  IF p_forma_pago='qr' AND p_comprobante_path IS NULL THEN
    RAISE EXCEPTION 'Adjunta el comprobante del pago QR.';
  END IF;
  IF NOT public.coral_tesoreria_periodo_abierto(v_solicitud.organizacion_id,current_date) THEN
    RAISE EXCEPTION 'El mes actual está cerrado. Registra el pago en un periodo abierto.';
  END IF;
  v_referencia := NULLIF(left(btrim(COALESCE(p_referencia,'')),200),'');
  INSERT INTO public.tesoreria_movimientos(
    organizacion_id,tipo,categoria,descripcion,monto,fecha,referencia,
    forma_pago,comprobante_path,beneficiario,actividad_id,
    solicitud_gasto_id,registrado_por,actualizado_por
  ) VALUES (
    v_solicitud.organizacion_id,'gasto',v_solicitud.categoria,
    v_solicitud.descripcion,v_solicitud.monto,current_date,v_referencia,
    p_forma_pago,p_comprobante_path,v_solicitud.beneficiario,v_solicitud.actividad_id,
    v_solicitud.id,(SELECT auth.uid()),(SELECT auth.uid())
  ) RETURNING id INTO v_movimiento_id;
  UPDATE public.tesoreria_solicitudes_gasto
  SET estado='pagado',movimiento_id=v_movimiento_id,
      pagada_por=(SELECT auth.uid()),pagada_en=now(),updated_at=now(),
      forma_entrega=p_forma_pago,
      comprobante_entrega_path=p_comprobante_path,
      referencia_entrega=v_referencia
  WHERE id=v_solicitud.id;
  RETURN v_movimiento_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_registrar_pago_solicitud(uuid,text,text,text) TO authenticated;

CREATE TABLE IF NOT EXISTS public.tesoreria_anticipo_gastos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  solicitud_gasto_id uuid NOT NULL REFERENCES public.tesoreria_solicitudes_gasto(id) ON DELETE CASCADE,
  fecha date NOT NULL DEFAULT current_date,
  descripcion text NOT NULL CHECK (length(btrim(descripcion)) BETWEEN 3 AND 500),
  monto numeric(14,2) NOT NULL CHECK (monto > 0),
  forma_pago text NOT NULL CHECK (forma_pago IN ('efectivo','qr')),
  comprobante_path text,
  registrado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT tesoreria_anticipo_gasto_qr_check
    CHECK ((forma_pago='qr' AND comprobante_path IS NOT NULL) OR forma_pago='efectivo')
);
CREATE INDEX IF NOT EXISTS tesoreria_anticipo_gastos_solicitud_idx
  ON public.tesoreria_anticipo_gastos(solicitud_gasto_id, fecha, creado_en);

CREATE TABLE IF NOT EXISTS public.tesoreria_anticipo_devoluciones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  solicitud_gasto_id uuid NOT NULL REFERENCES public.tesoreria_solicitudes_gasto(id) ON DELETE CASCADE,
  monto numeric(14,2) NOT NULL CHECK (monto > 0),
  forma_pago text NOT NULL CHECK (forma_pago IN ('efectivo','qr')),
  comprobante_path text,
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','confirmada')),
  reportado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  reportado_en timestamptz NOT NULL DEFAULT now(),
  confirmado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  confirmado_en timestamptz,
  movimiento_id uuid REFERENCES public.tesoreria_movimientos(id) ON DELETE SET NULL,
  CONSTRAINT tesoreria_anticipo_devolucion_qr_check
    CHECK ((forma_pago='qr' AND comprobante_path IS NOT NULL) OR forma_pago='efectivo')
);
CREATE INDEX IF NOT EXISTS tesoreria_anticipo_devoluciones_solicitud_idx
  ON public.tesoreria_anticipo_devoluciones(solicitud_gasto_id, reportado_en DESC);

ALTER TABLE public.tesoreria_anticipo_gastos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tesoreria_anticipo_devoluciones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_anticipo_gastos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.tesoreria_anticipo_devoluciones FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.tesoreria_anticipo_gastos TO authenticated;
GRANT SELECT ON public.tesoreria_anticipo_devoluciones TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_anticipo_puede_ver(p_solicitud_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tesoreria_solicitudes_gasto s
    WHERE s.id=p_solicitud_id AND s.es_anticipo
      AND (
        public.coral_puede_ver_tesoreria(s.organizacion_id)
        OR s.solicitado_por=(SELECT auth.uid())
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargos_directiva c
          JOIN public.organizacion_miembros m
            ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
          WHERE c.id=s.cargo_solicitante_id
            AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        )
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos ca
          JOIN public.organizacion_miembros m
            ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id
          WHERE ca.cargo_id=s.cargo_solicitante_id
            AND ca.organizacion_id=s.organizacion_id
            AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_anticipo_puede_ver(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_anticipo_puede_ver(uuid) TO authenticated;

DROP POLICY IF EXISTS tesoreria_anticipo_gastos_leer ON public.tesoreria_anticipo_gastos;
CREATE POLICY tesoreria_anticipo_gastos_leer ON public.tesoreria_anticipo_gastos
FOR SELECT TO authenticated
USING (public.coral_anticipo_puede_ver(solicitud_gasto_id));
DROP POLICY IF EXISTS tesoreria_anticipo_devoluciones_leer ON public.tesoreria_anticipo_devoluciones;
CREATE POLICY tesoreria_anticipo_devoluciones_leer ON public.tesoreria_anticipo_devoluciones
FOR SELECT TO authenticated
USING (public.coral_anticipo_puede_ver(solicitud_gasto_id));

DROP POLICY IF EXISTS tesoreria_anticipos_cartera_leer ON public.tesoreria_solicitudes_gasto;
CREATE POLICY tesoreria_anticipos_cartera_leer ON public.tesoreria_solicitudes_gasto
FOR SELECT TO authenticated
USING (
  es_anticipo AND (
    public.coral_puede_ver_tesoreria(organizacion_id)
    OR solicitado_por=(SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
      WHERE c.id=cargo_solicitante_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    )
    OR EXISTS (
      SELECT 1 FROM public.organizacion_cargo_apoyos ca
      JOIN public.organizacion_miembros m
        ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id
      WHERE ca.cargo_id=cargo_solicitante_id AND ca.organizacion_id=tesoreria_solicitudes_gasto.organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    )
  )
);

CREATE OR REPLACE FUNCTION public.coral_tesoreria_solicitar_anticipo(
  p_cargo_id uuid,
  p_actividad_nombre text,
  p_descripcion text,
  p_beneficiario text,
  p_monto numeric
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para pedir un anticipo.';
  END IF;
  SELECT c.nombre INTO v_cargo_nombre
  FROM public.organizacion_cargos_directiva c
  WHERE c.id=p_cargo_id AND (
    EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.id=c.asignado_miembro_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    ) OR EXISTS (
      SELECT 1 FROM public.organizacion_cargo_apoyos ca
      JOIN public.organizacion_miembros m ON m.id=ca.organizacion_miembro_id
      WHERE ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
        AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
    )
  );
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Solo el titular o un colaborador asignado puede solicitar fondos desde esta cartera.';
  END IF;
  SELECT * INTO v_miembro FROM public.organizacion_miembros m
  WHERE m.organizacion_id=(SELECT c.organizacion_id FROM public.organizacion_cargos_directiva c WHERE c.id=p_cargo_id)
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere membresía activa.'; END IF;
  IF length(btrim(COALESCE(p_actividad_nombre,''))) NOT BETWEEN 2 AND 160
     OR length(btrim(COALESCE(p_descripcion,''))) NOT BETWEEN 3 AND 1000
     OR length(btrim(COALESCE(p_beneficiario,''))) NOT BETWEEN 2 AND 160
     OR p_monto IS NULL OR p_monto<=0 THEN
    RAISE EXCEPTION 'Completa actividad, motivo, responsable y un monto válido.';
  END IF;
  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, categoria, descripcion, beneficiario,
    monto, solicitado_por, cargo_solicitante_id, cargo_solicitante_nombre,
    es_anticipo, actividad_nombre
  ) VALUES (
    v_miembro.organizacion_id, NULL, 'Anticipo', btrim(p_descripcion),
    btrim(p_beneficiario), p_monto, (SELECT auth.uid()), p_cargo_id, v_cargo_nombre, true,
    btrim(p_actividad_nombre)
  ) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_solicitar_anticipo(uuid,text,text,text,numeric) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_solicitar_anticipo(uuid,text,text,text,numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_anticipo_puede_operar(p_solicitud_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tesoreria_solicitudes_gasto s
    WHERE s.id=p_solicitud_id AND s.es_anticipo
      AND (
        s.solicitado_por=(SELECT auth.uid())
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargos_directiva c
          JOIN public.organizacion_miembros m
            ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
          WHERE c.id=s.cargo_solicitante_id
            AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        )
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos ca
          JOIN public.organizacion_miembros m
            ON m.id=ca.organizacion_miembro_id AND m.organizacion_id=ca.organizacion_id
          WHERE ca.cargo_id=s.cargo_solicitante_id AND ca.organizacion_id=s.organizacion_id
            AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_anticipo_puede_operar(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_anticipo_puede_operar(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_anticipo_registrar_gasto(
  p_solicitud_id uuid,
  p_descripcion text,
  p_monto numeric,
  p_forma_pago text,
  p_comprobante_path text DEFAULT NULL,
  p_fecha date DEFAULT current_date
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_comprometido numeric(14,2);
  v_id uuid;
BEGIN
  SELECT * INTO v_solicitud FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT v_solicitud.es_anticipo
     OR v_solicitud.estado<>'pagado'
     OR NOT public.coral_tesoreria_anticipo_puede_operar(p_solicitud_id) THEN
    RAISE EXCEPTION 'El anticipo debe estar entregado y pertenecer a tu cartera.';
  END IF;
  IF length(btrim(COALESCE(p_descripcion,''))) NOT BETWEEN 3 AND 500
     OR p_monto IS NULL OR p_monto<=0
     OR p_forma_pago IS NULL OR p_forma_pago NOT IN ('efectivo','qr') THEN
    RAISE EXCEPTION 'Completa el detalle del gasto, el monto y la forma de pago.';
  END IF;
  IF p_forma_pago='qr' AND (
    p_comprobante_path IS NULL OR
    p_comprobante_path NOT LIKE v_solicitud.organizacion_id::text || '/anticipos/' || p_solicitud_id::text || '/gastos/%'
  ) THEN
    RAISE EXCEPTION 'Adjunta el comprobante QR del gasto.';
  END IF;
  SELECT COALESCE(sum(g.monto),0) + COALESCE((
    SELECT sum(d.monto) FROM public.tesoreria_anticipo_devoluciones d
    WHERE d.solicitud_gasto_id=p_solicitud_id
  ),0)
  INTO v_comprometido
  FROM public.tesoreria_anticipo_gastos g WHERE g.solicitud_gasto_id=p_solicitud_id;
  IF v_comprometido+p_monto>v_solicitud.monto THEN
    RAISE EXCEPTION 'El gasto supera el saldo disponible del anticipo.';
  END IF;
  INSERT INTO public.tesoreria_anticipo_gastos(
    organizacion_id,solicitud_gasto_id,fecha,descripcion,monto,forma_pago,comprobante_path,registrado_por
  ) VALUES (
    v_solicitud.organizacion_id,p_solicitud_id,COALESCE(p_fecha,current_date),
    btrim(p_descripcion),p_monto,p_forma_pago,p_comprobante_path,(SELECT auth.uid())
  ) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_anticipo_registrar_gasto(uuid,text,numeric,text,text,date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_anticipo_registrar_gasto(uuid,text,numeric,text,text,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_anticipo_reportar_devolucion(
  p_solicitud_id uuid,
  p_monto numeric,
  p_forma_pago text,
  p_comprobante_path text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_comprometido numeric(14,2);
  v_id uuid;
BEGIN
  SELECT * INTO v_solicitud FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT v_solicitud.es_anticipo
     OR v_solicitud.estado<>'pagado'
     OR NOT public.coral_tesoreria_anticipo_puede_operar(p_solicitud_id) THEN
    RAISE EXCEPTION 'El anticipo debe estar entregado y pertenecer a tu cartera.';
  END IF;
  IF p_monto IS NULL OR p_monto<=0 OR p_forma_pago IS NULL
     OR p_forma_pago NOT IN ('efectivo','qr') THEN
    RAISE EXCEPTION 'Indica el monto devuelto y si fue en efectivo o QR.';
  END IF;
  IF p_forma_pago='qr' AND (
    p_comprobante_path IS NULL OR
    p_comprobante_path NOT LIKE v_solicitud.organizacion_id::text || '/anticipos/' || p_solicitud_id::text || '/devoluciones/%'
  ) THEN
    RAISE EXCEPTION 'Adjunta el comprobante QR de la devolución.';
  END IF;
  SELECT COALESCE((SELECT sum(g.monto) FROM public.tesoreria_anticipo_gastos g
                   WHERE g.solicitud_gasto_id=p_solicitud_id),0)
       + COALESCE((SELECT sum(d.monto) FROM public.tesoreria_anticipo_devoluciones d
                   WHERE d.solicitud_gasto_id=p_solicitud_id),0)
  INTO v_comprometido;
  IF v_comprometido+p_monto>v_solicitud.monto THEN
    RAISE EXCEPTION 'La devolución supera el saldo pendiente del anticipo.';
  END IF;
  INSERT INTO public.tesoreria_anticipo_devoluciones(
    organizacion_id,solicitud_gasto_id,monto,forma_pago,comprobante_path,reportado_por
  ) VALUES (
    v_solicitud.organizacion_id,p_solicitud_id,p_monto,p_forma_pago,p_comprobante_path,(SELECT auth.uid())
  ) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_anticipo_reportar_devolucion(uuid,numeric,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_anticipo_reportar_devolucion(uuid,numeric,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_anticipo_confirmar_devolucion(p_devolucion_id uuid)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_devolucion public.tesoreria_anticipo_devoluciones%ROWTYPE;
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_movimiento_id uuid;
BEGIN
  SELECT * INTO v_devolucion FROM public.tesoreria_anticipo_devoluciones
  WHERE id=p_devolucion_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró la devolución reportada.'; END IF;
  SELECT * INTO v_solicitud FROM public.tesoreria_solicitudes_gasto
  WHERE id=v_devolucion.solicitud_gasto_id FOR UPDATE;
  IF NOT public.coral_puede_gestionar_tesoreria(v_devolucion.organizacion_id) THEN
    RAISE EXCEPTION 'Solo Tesorería puede confirmar la devolución.';
  END IF;
  IF v_devolucion.estado<>'pendiente' THEN
    RAISE EXCEPTION 'Esta devolución ya fue confirmada.';
  END IF;
  IF NOT public.coral_tesoreria_periodo_abierto(v_devolucion.organizacion_id,current_date) THEN
    RAISE EXCEPTION 'El período actual está cerrado; no se puede registrar el ingreso.';
  END IF;
  INSERT INTO public.tesoreria_movimientos(
    organizacion_id,tipo,categoria,descripcion,monto,fecha,referencia,
    forma_pago,comprobante_path,registrado_por,actualizado_por
  ) VALUES (
    v_devolucion.organizacion_id,'ingreso','Devolución de anticipo',
    left('Devolución de saldo de anticipo para ' || v_solicitud.actividad_nombre ||
         ' (' || v_solicitud.beneficiario || ')',1000),
    v_devolucion.monto,current_date,'Anticipo ' || v_solicitud.id::text,
    v_devolucion.forma_pago,v_devolucion.comprobante_path,
    (SELECT auth.uid()),(SELECT auth.uid())
  ) RETURNING id INTO v_movimiento_id;
  UPDATE public.tesoreria_anticipo_devoluciones
  SET estado='confirmada',confirmado_por=(SELECT auth.uid()),confirmado_en=now(),movimiento_id=v_movimiento_id
  WHERE id=p_devolucion_id;
  RETURN v_movimiento_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_anticipo_confirmar_devolucion(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_anticipo_confirmar_devolucion(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_anticipo_puede_subir_comprobante(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.tesoreria_solicitudes_gasto s
    WHERE s.id::text=split_part(p_path,'/',3)
      AND s.organizacion_id::text=split_part(p_path,'/',1)
      AND s.es_anticipo AND public.coral_anticipo_puede_ver(s.id)
      AND split_part(p_path,'/',2)='anticipos'
      AND split_part(p_path,'/',4) IN ('entrega','gastos','devoluciones')
      AND split_part(p_path,'/',5)<>''
  );
$$;
REVOKE ALL ON FUNCTION public.coral_anticipo_puede_subir_comprobante(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_anticipo_puede_subir_comprobante(text) TO authenticated;

DROP POLICY IF EXISTS tesoreria_anticipos_comprobantes_leer ON storage.objects;
CREATE POLICY tesoreria_anticipos_comprobantes_leer ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id='tesoreria_comprobantes'
  AND split_part(name,'/',2)='anticipos'
  AND public.coral_anticipo_puede_subir_comprobante(name)
);
DROP POLICY IF EXISTS tesoreria_anticipos_comprobantes_subir ON storage.objects;
CREATE POLICY tesoreria_anticipos_comprobantes_subir ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id='tesoreria_comprobantes'
  AND split_part(name,'/',2)='anticipos'
  AND public.coral_anticipo_puede_subir_comprobante(name)
);

NOTIFY pgrst, 'reload schema';
COMMIT;
