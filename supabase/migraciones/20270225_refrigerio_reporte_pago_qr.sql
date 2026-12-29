-- Refrigerio reports the approved payment and attaches its QR receipt.
-- Treasury remains responsible for verification and cashbook registration.
BEGIN;

ALTER TABLE public.tesoreria_solicitudes_gasto
  ADD COLUMN IF NOT EXISTS forma_pago_reportada text,
  ADD COLUMN IF NOT EXISTS comprobante_pago_reportado_path text,
  ADD COLUMN IF NOT EXISTS referencia_pago_reportada text,
  ADD COLUMN IF NOT EXISTS pago_reportado_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS pago_reportado_en timestamptz;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_solicitudes_gasto'::regclass
      AND conname='tesoreria_solicitudes_forma_pago_reportada_check'
  ) THEN
    ALTER TABLE public.tesoreria_solicitudes_gasto
      ADD CONSTRAINT tesoreria_solicitudes_forma_pago_reportada_check
      CHECK (forma_pago_reportada IS NULL OR forma_pago_reportada IN ('efectivo','qr'));
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tesoreria_solicitudes_gasto'::regclass
      AND conname='tesoreria_solicitudes_referencia_reportada_check'
  ) THEN
    ALTER TABLE public.tesoreria_solicitudes_gasto
      ADD CONSTRAINT tesoreria_solicitudes_referencia_reportada_check
      CHECK (referencia_pago_reportada IS NULL OR length(referencia_pago_reportada)<=200);
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_puede_reportar_pago(p_solicitud_gasto_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tesoreria_solicitudes_gasto g
    WHERE g.id=p_solicitud_gasto_id
      AND g.solicitado_por=(SELECT auth.uid())
      AND g.estado='aprobado'
      AND (g.refrigerio_solicitud_id IS NOT NULL OR g.culto_familiar_evento_id IS NOT NULL)
      AND public.coral_es_miembro_activo(g.organizacion_id)
  );
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_puede_reportar_pago(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_puede_reportar_pago(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_qr_recepcion(p_organizacion_id uuid)
RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT cfg.qr_recepcion_path
  FROM public.tesoreria_configuracion cfg
  WHERE cfg.organizacion_id=p_organizacion_id
    AND public.coral_es_miembro_activo(p_organizacion_id)
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_qr_recepcion(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_qr_recepcion(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_reportar_pago(
  p_solicitud_gasto_id uuid,
  p_forma_pago text,
  p_comprobante_path text DEFAULT NULL,
  p_referencia text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.tesoreria_solicitudes_gasto%ROWTYPE;
  v_referencia text;
BEGIN
  SELECT * INTO v_solicitud
  FROM public.tesoreria_solicitudes_gasto
  WHERE id=p_solicitud_gasto_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_refrigerio_puede_reportar_pago(p_solicitud_gasto_id) THEN
    RAISE EXCEPTION 'No puedes reportar este pago o la solicitud ya no está aprobada.';
  END IF;
  IF p_forma_pago IS NULL OR p_forma_pago NOT IN ('efectivo','qr') THEN
    RAISE EXCEPTION 'Selecciona efectivo o QR.';
  END IF;
  IF p_forma_pago='qr' AND (
    p_comprobante_path IS NULL OR
    p_comprobante_path NOT LIKE v_solicitud.organizacion_id::text || '/refrigerio_pagos/' || v_solicitud.id::text || '/%'
  ) THEN
    RAISE EXCEPTION 'Adjunta el comprobante QR de esta solicitud.';
  END IF;
  v_referencia := NULLIF(left(btrim(COALESCE(p_referencia,'')),200),'');
  UPDATE public.tesoreria_solicitudes_gasto
  SET forma_pago_reportada=p_forma_pago,
      comprobante_pago_reportado_path=CASE WHEN p_forma_pago='qr' THEN p_comprobante_path ELSE NULL END,
      referencia_pago_reportada=v_referencia,
      pago_reportado_por=(SELECT auth.uid()),
      pago_reportado_en=now(),
      updated_at=now()
  WHERE id=v_solicitud.id;

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT v_solicitud.organizacion_id, miembro.usuario_id, 'refrigerio_solicitud',
    'Pago de Refrigerio reportado',
    left('Se reportó el pago de Bs ' || v_solicitud.monto::text || ' para ' || v_solicitud.descripcion || '. Revisa el comprobante y registra el pago en caja.',2000),
    '/organizacion/' || v_solicitud.organizacion_id::text || '/tesoreria',
    v_solicitud.id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros miembro
    ON miembro.id=c.asignado_miembro_id AND miembro.organizacion_id=c.organizacion_id
   AND miembro.estado='activo'
  WHERE c.organizacion_id=v_solicitud.organizacion_id
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'tesorero 1','tesorero 2','primer tesorero','segundo tesorero'
    )
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_reportar_pago(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_reportar_pago(uuid,text,text,text) TO authenticated;

DROP POLICY IF EXISTS tesoreria_solicitudes_refrigerio_reportar_leer
  ON public.tesoreria_solicitudes_gasto;
CREATE POLICY tesoreria_solicitudes_refrigerio_reportar_leer
ON public.tesoreria_solicitudes_gasto FOR SELECT TO authenticated
USING (
  solicitado_por=(SELECT auth.uid())
  AND (refrigerio_solicitud_id IS NOT NULL OR culto_familiar_evento_id IS NOT NULL)
  AND public.coral_es_miembro_activo(organizacion_id)
);

DROP POLICY IF EXISTS tesoreria_comprobantes_refrigerio_leer ON storage.objects;
CREATE POLICY tesoreria_comprobantes_refrigerio_leer ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id='tesoreria_comprobantes'
  AND split_part(name,'/',2)='refrigerio_pagos'
  AND EXISTS (
    SELECT 1 FROM public.tesoreria_solicitudes_gasto g
    WHERE g.id::text=split_part(name,'/',3)
      AND g.organizacion_id::text=split_part(name,'/',1)
      AND g.comprobante_pago_reportado_path=name
      AND (
        public.coral_puede_ver_tesoreria(g.organizacion_id)
        OR g.solicitado_por=(SELECT auth.uid())
      )
  )
);

CREATE OR REPLACE FUNCTION public.coral_refrigerio_puede_subir_comprobante_path(p_path text)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT split_part(p_path,'/',2)='refrigerio_pagos'
    AND EXISTS (
      SELECT 1 FROM public.tesoreria_solicitudes_gasto g
      WHERE g.id::text=split_part(p_path,'/',3)
        AND g.organizacion_id::text=split_part(p_path,'/',1)
        AND g.solicitado_por=(SELECT auth.uid())
        AND g.estado='aprobado'
        AND (g.refrigerio_solicitud_id IS NOT NULL OR g.culto_familiar_evento_id IS NOT NULL)
        AND public.coral_es_miembro_activo(g.organizacion_id)
        AND split_part(p_path,'/',4)<>''
    );
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_puede_subir_comprobante_path(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_puede_subir_comprobante_path(text) TO authenticated;

DROP POLICY IF EXISTS tesoreria_comprobantes_refrigerio_subir ON storage.objects;
CREATE POLICY tesoreria_comprobantes_refrigerio_subir ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id='tesoreria_comprobantes'
  AND public.coral_refrigerio_puede_subir_comprobante_path(name)
);

NOTIFY pgrst, 'reload schema';
COMMIT;
