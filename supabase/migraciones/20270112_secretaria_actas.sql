-- Secretaría: actas, acuerdos, anexos y trazabilidad por organización.
CREATE TABLE IF NOT EXISTS public.organizacion_actas (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 3 AND 180),
  fecha_reunion date NOT NULL,
  lugar text CHECK (lugar IS NULL OR length(lugar) <= 180),
  asistentes text NOT NULL DEFAULT '' CHECK (length(asistentes) <= 12000),
  desarrollo text NOT NULL DEFAULT '' CHECK (length(desarrollo) <= 30000),
  estado text NOT NULL DEFAULT 'borrador' CHECK (estado IN ('borrador','aprobada')),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  aprobado_por uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  aprobado_en timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_actas_aprobacion_check CHECK (
    (estado='borrador' AND aprobado_por IS NULL AND aprobado_en IS NULL)
    OR (estado='aprobada' AND aprobado_por IS NOT NULL AND aprobado_en IS NOT NULL)
  )
);
CREATE INDEX IF NOT EXISTS organizacion_actas_org_fecha_idx
  ON public.organizacion_actas(organizacion_id, fecha_reunion DESC, created_at DESC);

CREATE TABLE IF NOT EXISTS public.organizacion_acta_acuerdos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  descripcion text NOT NULL CHECK (length(btrim(descripcion)) BETWEEN 3 AND 2000),
  responsable text NOT NULL CHECK (length(btrim(responsable)) BETWEEN 2 AND 160),
  fecha_limite date,
  estado text NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente','completado')),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS organizacion_acta_acuerdos_org_estado_idx
  ON public.organizacion_acta_acuerdos(organizacion_id, estado, fecha_limite);

CREATE TABLE IF NOT EXISTS public.organizacion_acta_adjuntos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  nombre_archivo text NOT NULL CHECK (length(btrim(nombre_archivo)) BETWEEN 1 AND 240),
  storage_path text NOT NULL UNIQUE,
  mime_type text NOT NULL CHECK (mime_type IN ('application/pdf','image/jpeg','image/png','image/webp')),
  subido_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS organizacion_acta_adjuntos_acta_idx
  ON public.organizacion_acta_adjuntos(acta_id, created_at);

CREATE TABLE IF NOT EXISTS public.organizacion_actas_historial (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  accion text NOT NULL CHECK (accion IN ('creada','actualizada','aprobada')),
  antes jsonb,
  despues jsonb,
  actor_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ocurrido_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS organizacion_actas_historial_acta_idx
  ON public.organizacion_actas_historial(acta_id, ocurrido_en DESC);

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_secretaria(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
      AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN
        ('secretaria 1','secretaria 2','secretario 1','secretario 2')
  );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_secretaria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_secretaria(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_ver_secretaria(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_es_lider_org(p_organizacion_id)
    OR public.coral_puede_gestionar_secretaria(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_secretaria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_secretaria(uuid) TO authenticated;

ALTER TABLE public.organizacion_actas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_acta_acuerdos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_acta_adjuntos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizacion_actas_historial ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_actas FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_acta_acuerdos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_acta_adjuntos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.organizacion_actas_historial FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.organizacion_actas TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.organizacion_acta_acuerdos TO authenticated;
GRANT SELECT, INSERT, DELETE ON public.organizacion_acta_adjuntos TO authenticated;
GRANT SELECT ON public.organizacion_actas_historial TO authenticated;

DROP POLICY IF EXISTS organizacion_actas_leer ON public.organizacion_actas;
CREATE POLICY organizacion_actas_leer ON public.organizacion_actas FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));
DROP POLICY IF EXISTS organizacion_actas_insertar ON public.organizacion_actas;
CREATE POLICY organizacion_actas_insertar ON public.organizacion_actas FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND creado_por=(SELECT auth.uid()) AND actualizado_por=(SELECT auth.uid())
  AND estado='borrador' AND aprobado_por IS NULL AND aprobado_en IS NULL);
DROP POLICY IF EXISTS organizacion_actas_actualizar ON public.organizacion_actas;
CREATE POLICY organizacion_actas_actualizar ON public.organizacion_actas FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_secretaria(organizacion_id) AND estado='borrador')
WITH CHECK (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND actualizado_por=(SELECT auth.uid()) AND estado='borrador'
  AND aprobado_por IS NULL AND aprobado_en IS NULL);

DROP POLICY IF EXISTS organizacion_acta_acuerdos_leer ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_leer ON public.organizacion_acta_acuerdos FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));
DROP POLICY IF EXISTS organizacion_acta_acuerdos_insertar ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_insertar ON public.organizacion_acta_acuerdos FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND creado_por=(SELECT auth.uid()) AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_acuerdos.acta_id
      AND a.organizacion_id=organizacion_acta_acuerdos.organizacion_id
      AND a.estado='borrador'));
DROP POLICY IF EXISTS organizacion_acta_acuerdos_actualizar ON public.organizacion_acta_acuerdos;
CREATE POLICY organizacion_acta_acuerdos_actualizar ON public.organizacion_acta_acuerdos FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_secretaria(organizacion_id))
WITH CHECK (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND actualizado_por=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_acuerdos.acta_id
      AND a.organizacion_id=organizacion_acta_acuerdos.organizacion_id));

DROP POLICY IF EXISTS organizacion_acta_adjuntos_leer ON public.organizacion_acta_adjuntos;
CREATE POLICY organizacion_acta_adjuntos_leer ON public.organizacion_acta_adjuntos FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));
DROP POLICY IF EXISTS organizacion_acta_adjuntos_insertar ON public.organizacion_acta_adjuntos;
CREATE POLICY organizacion_acta_adjuntos_insertar ON public.organizacion_acta_adjuntos FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND subido_por=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=acta_id AND a.organizacion_id=organizacion_acta_adjuntos.organizacion_id AND a.estado='borrador'));
DROP POLICY IF EXISTS organizacion_acta_adjuntos_eliminar ON public.organizacion_acta_adjuntos;
CREATE POLICY organizacion_acta_adjuntos_eliminar ON public.organizacion_acta_adjuntos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_secretaria(organizacion_id)
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id=organizacion_acta_adjuntos.acta_id
      AND a.organizacion_id=organizacion_acta_adjuntos.organizacion_id
      AND a.estado='borrador'));

DROP POLICY IF EXISTS organizacion_actas_historial_leer ON public.organizacion_actas_historial;
CREATE POLICY organizacion_actas_historial_leer ON public.organizacion_actas_historial FOR SELECT TO authenticated
USING (public.coral_puede_ver_secretaria(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_secretaria_auditar_acta()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_accion text;
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.organizacion_actas_historial(organizacion_id,acta_id,accion,despues,actor_id)
    VALUES (NEW.organizacion_id,NEW.id,'creada',to_jsonb(NEW),(SELECT auth.uid()));
    RETURN NEW;
  END IF;
  v_accion := CASE WHEN OLD.estado='borrador' AND NEW.estado='aprobada' THEN 'aprobada' ELSE 'actualizada' END;
  INSERT INTO public.organizacion_actas_historial(organizacion_id,acta_id,accion,antes,despues,actor_id)
  VALUES (NEW.organizacion_id,NEW.id,v_accion,to_jsonb(OLD),to_jsonb(NEW),(SELECT auth.uid()));
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_secretaria_auditar_acta ON public.organizacion_actas;
CREATE TRIGGER coral_secretaria_auditar_acta AFTER INSERT OR UPDATE ON public.organizacion_actas
FOR EACH ROW EXECUTE FUNCTION public.coral_secretaria_auditar_acta();

CREATE OR REPLACE FUNCTION public.coral_secretaria_aprobar_acta(p_acta_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_acta public.organizacion_actas%ROWTYPE;
BEGIN
  SELECT * INTO v_acta FROM public.organizacion_actas WHERE id=p_acta_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró el acta.'; END IF;
  IF NOT public.coral_puede_gestionar_secretaria(v_acta.organizacion_id)
    AND NOT public.coral_es_lider_org(v_acta.organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para aprobar el acta.';
  END IF;
  IF v_acta.estado <> 'borrador' THEN RAISE EXCEPTION 'El acta ya fue aprobada.'; END IF;
  UPDATE public.organizacion_actas
  SET estado='aprobada', aprobado_por=(SELECT auth.uid()), aprobado_en=now(),
      actualizado_por=(SELECT auth.uid()), updated_at=now()
  WHERE id=p_acta_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_aprobar_acta(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_aprobar_acta(uuid) TO authenticated;

INSERT INTO storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
VALUES ('coral_actas','coral_actas',false,15728640,
  ARRAY['application/pdf','image/jpeg','image/png','image/webp']::text[])
ON CONFLICT (id) DO UPDATE SET public=false,file_size_limit=15728640,
  allowed_mime_types=ARRAY['application/pdf','image/jpeg','image/png','image/webp']::text[];
DROP POLICY IF EXISTS coral_actas_storage_leer ON storage.objects;
CREATE POLICY coral_actas_storage_leer ON storage.objects FOR SELECT TO authenticated
USING (bucket_id='coral_actas' AND public.coral_puede_ver_secretaria(split_part(name,'/',1)::uuid));
DROP POLICY IF EXISTS coral_actas_storage_subir ON storage.objects;
CREATE POLICY coral_actas_storage_subir ON storage.objects FOR INSERT TO authenticated
WITH CHECK (bucket_id='coral_actas'
  AND public.coral_puede_gestionar_secretaria(split_part(name,'/',1)::uuid)
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id::text=split_part(name,'/',2)
      AND a.organizacion_id=split_part(name,'/',1)::uuid AND a.estado='borrador'));
DROP POLICY IF EXISTS coral_actas_storage_eliminar ON storage.objects;
CREATE POLICY coral_actas_storage_eliminar ON storage.objects FOR DELETE TO authenticated
USING (bucket_id='coral_actas'
  AND public.coral_puede_gestionar_secretaria(split_part(name,'/',1)::uuid)
  AND EXISTS (SELECT 1 FROM public.organizacion_actas a
    WHERE a.id::text=split_part(name,'/',2)
      AND a.organizacion_id=split_part(name,'/',1)::uuid AND a.estado='borrador'));

-- Secretaría puede adjuntar al acta un resumen económico acotado al período.
CREATE OR REPLACE FUNCTION public.coral_secretaria_resumen_economico(
  p_organizacion_id uuid,
  p_fecha_inicio date,
  p_fecha_fin date
) RETURNS TABLE (
  saldo_anterior_efectivo numeric,
  saldo_anterior_qr numeric,
  ingresos_efectivo numeric,
  egresos_efectivo numeric,
  ingresos_qr numeric,
  egresos_qr numeric,
  saldo_cierre_efectivo numeric,
  saldo_cierre_qr numeric
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_apertura_efectivo numeric := 0;
  v_apertura_qr numeric := 0;
  v_ingreso_efectivo numeric := 0;
  v_egreso_efectivo numeric := 0;
  v_ingreso_qr numeric := 0;
  v_egreso_qr numeric := 0;
BEGIN
  IF NOT public.coral_puede_gestionar_secretaria(p_organizacion_id)
    AND NOT public.coral_es_lider_org(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para adjuntar informes de Tesorería.';
  END IF;
  IF p_fecha_inicio IS NULL OR p_fecha_fin IS NULL OR p_fecha_fin < p_fecha_inicio THEN
    RAISE EXCEPTION 'El período del informe no es válido.';
  END IF;

  SELECT
    COALESCE(MAX(CASE WHEN c.saldo_inicial_desde IS NULL
      OR p_fecha_inicio >= c.saldo_inicial_desde THEN c.saldo_inicial_efectivo ELSE 0 END),0) +
      COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='efectivo'),0) -
      COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='efectivo'),0),
    COALESCE(MAX(CASE WHEN c.saldo_inicial_desde IS NULL
      OR p_fecha_inicio >= c.saldo_inicial_desde THEN c.saldo_inicial_qr ELSE 0 END),0) +
      COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='qr'),0) -
      COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='qr'),0)
  INTO v_apertura_efectivo, v_apertura_qr
  FROM (SELECT 1) base
  LEFT JOIN public.tesoreria_configuracion c ON c.organizacion_id=p_organizacion_id
  LEFT JOIN public.tesoreria_movimientos m ON m.organizacion_id=p_organizacion_id
    AND m.fecha < p_fecha_inicio
    AND (c.saldo_inicial_desde IS NULL OR m.fecha >= c.saldo_inicial_desde);

  SELECT
    COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='efectivo'),0),
    COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='efectivo'),0),
    COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='ingreso' AND m.forma_pago='qr'),0),
    COALESCE(SUM(m.monto) FILTER (WHERE m.tipo='gasto' AND m.forma_pago='qr'),0)
  INTO v_ingreso_efectivo, v_egreso_efectivo, v_ingreso_qr, v_egreso_qr
  FROM public.tesoreria_movimientos m
  WHERE m.organizacion_id=p_organizacion_id
    AND m.fecha BETWEEN p_fecha_inicio AND p_fecha_fin;

  RETURN QUERY SELECT
    v_apertura_efectivo, v_apertura_qr,
    v_ingreso_efectivo, v_egreso_efectivo,
    v_ingreso_qr, v_egreso_qr,
    v_apertura_efectivo+v_ingreso_efectivo-v_egreso_efectivo,
    v_apertura_qr+v_ingreso_qr-v_egreso_qr;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_resumen_economico(uuid,date,date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_resumen_economico(uuid,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_secretaria_lista_directiva(p_organizacion_id uuid)
RETURNS TABLE (cargo_id uuid, cargo_nombre text, miembro_id uuid, persona_nombre text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_gestionar_secretaria(p_organizacion_id)
    AND NOT public.coral_es_lider_org(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para consultar la directiva.';
  END IF;
  RETURN QUERY
  SELECT c.id, c.nombre,
    m.id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),
      NULLIF(btrim(u.nombre),''),
      NULLIF(btrim(u.usuario),''),
      CASE WHEN m.id IS NULL THEN 'Vacante' ELSE 'Miembro sin nombre registrado' END)::text
  FROM public.organizacion_cargos_directiva c
  LEFT JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  WHERE c.organizacion_id=p_organizacion_id
  ORDER BY c.created_at, c.nombre;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_secretaria_lista_directiva(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_secretaria_lista_directiva(uuid) TO authenticated;
