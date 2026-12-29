-- Solicitudes de servicio de Refrigerio para actividades de cualquier cartera.
BEGIN;

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check CHECK (tipo IN (
    'tarea_asignada', 'mensaje_organizacion', 'informe_secretaria',
    'actividad_calendario', 'coro_dos_ausencias',
    'coro_justificacion_pendiente', 'coro_respuesta_justificacion',
    'coro_cancion_publicada', 'coro_cancion_musicos',
    'culto_familiar', 'comision_culto', 'refrigerio_solicitud'
  ));

CREATE TABLE IF NOT EXISTS public.organizacion_refrigerio_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  solicitante_miembro_id uuid NOT NULL,
  solicitante_cargo_id uuid NOT NULL REFERENCES public.organizacion_cargos_directiva(id) ON DELETE RESTRICT,
  actividad text NOT NULL CHECK (length(btrim(actividad)) BETWEEN 3 AND 160),
  empieza_en timestamptz NOT NULL,
  lugar text NOT NULL DEFAULT '' CHECK (length(lugar) <= 500),
  porciones integer NOT NULL CHECK (porciones > 0 AND porciones <= 10000),
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle) <= 2000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aceptada','rechazada','completada','cancelada')),
  respuesta text NOT NULL DEFAULT '' CHECK (length(respuesta) <= 2000),
  respondida_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  respondida_en timestamptz,
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT refrigerio_solicitud_miembro_org_fk
    FOREIGN KEY (solicitante_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS organizacion_refrigerio_solicitudes_org_estado_idx
  ON public.organizacion_refrigerio_solicitudes(organizacion_id, estado, empieza_en);

CREATE OR REPLACE FUNCTION public.coral_refrigerio_solicitud_notificar()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_titulo text;
  v_mensaje text;
  v_ruta text;
  v_tipo text;
BEGIN
  v_ruta := '/organizacion/' || NEW.organizacion_id::text || '/refrigerio-solicitudes';
  IF TG_OP='INSERT' THEN
    v_tipo := 'refrigerio_solicitud';
    v_titulo := 'Nueva solicitud de Refrigerio';
    v_mensaje := left('El área solicitó Refrigerio para ' || NEW.actividad ||
                      ' el ' || to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz','DD/MM/YYYY HH24:MI'),2000);
    INSERT INTO public.coral_notificaciones(
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    )
    SELECT NEW.organizacion_id, equipo.usuario_id, 'refrigerio_solicitud',
      v_titulo, v_mensaje, v_ruta, NEW.id
    FROM (
      SELECT titular.usuario_id
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros titular
        ON titular.id=c.asignado_miembro_id AND titular.organizacion_id=c.organizacion_id
      WHERE c.organizacion_id=NEW.organizacion_id
        AND lower(btrim(c.nombre))='encargado de refrigerio'
        AND titular.estado='activo'
      UNION
      SELECT miembro.usuario_id
      FROM public.organizacion_cargo_apoyos apoyo
      JOIN public.organizacion_cargos_directiva c
        ON c.id=apoyo.cargo_id AND c.organizacion_id=apoyo.organizacion_id
      JOIN public.organizacion_miembros miembro
        ON miembro.id=apoyo.organizacion_miembro_id
       AND miembro.organizacion_id=apoyo.organizacion_id
      WHERE apoyo.organizacion_id=NEW.organizacion_id
        AND lower(btrim(c.nombre))='encargado de refrigerio'
        AND miembro.estado='activo'
    ) equipo
    ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  ELSIF OLD.estado IS DISTINCT FROM NEW.estado THEN
    v_tipo := 'mensaje_organizacion';
    v_titulo := CASE NEW.estado
      WHEN 'aceptada' THEN 'Refrigerio aceptó la solicitud'
      WHEN 'rechazada' THEN 'Refrigerio respondió a la solicitud'
      WHEN 'completada' THEN 'Servicio de Refrigerio completado'
      ELSE 'Actualización de solicitud de Refrigerio'
    END;
    v_mensaje := left('Solicitud para ' || NEW.actividad ||
                      CASE WHEN NEW.respuesta='' THEN '' ELSE ': ' || NEW.respuesta END,2000);
    INSERT INTO public.coral_notificaciones(
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    )
    SELECT NEW.organizacion_id, miembro.usuario_id, v_tipo,
      v_titulo, v_mensaje, v_ruta, NEW.id
    FROM public.organizacion_miembros miembro
    WHERE miembro.id=NEW.solicitante_miembro_id AND miembro.organizacion_id=NEW.organizacion_id
    ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_solicitud_notificar() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_refrigerio_solicitud_notificar
  ON public.organizacion_refrigerio_solicitudes;
CREATE TRIGGER coral_refrigerio_solicitud_notificar
AFTER INSERT OR UPDATE OF estado ON public.organizacion_refrigerio_solicitudes
FOR EACH ROW EXECUTE FUNCTION public.coral_refrigerio_solicitud_notificar();

ALTER TABLE public.organizacion_refrigerio_solicitudes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_refrigerio_solicitudes FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT ON public.organizacion_refrigerio_solicitudes TO authenticated;
GRANT UPDATE (estado, respuesta, respondida_por, respondida_en, actualizada_en)
  ON public.organizacion_refrigerio_solicitudes TO authenticated;
DROP POLICY IF EXISTS refrigerio_solicitudes_leer
  ON public.organizacion_refrigerio_solicitudes;
CREATE POLICY refrigerio_solicitudes_leer
ON public.organizacion_refrigerio_solicitudes FOR SELECT TO authenticated
USING (
  public.coral_es_miembro_activo(organizacion_id)
  AND (solicitante_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.organizacion_id=organizacion_refrigerio_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid())
  ) OR public.coral_es_equipo_refrigerio(organizacion_id))
);
DROP POLICY IF EXISTS refrigerio_solicitudes_insertar
  ON public.organizacion_refrigerio_solicitudes;
CREATE POLICY refrigerio_solicitudes_insertar
ON public.organizacion_refrigerio_solicitudes FOR INSERT TO authenticated
WITH CHECK (
  public.coral_es_miembro_activo(organizacion_id)
  AND solicitante_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.id=organizacion_refrigerio_solicitudes.solicitante_miembro_id
      AND m.organizacion_id=organizacion_refrigerio_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
  AND EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    WHERE c.id=organizacion_refrigerio_solicitudes.solicitante_cargo_id
      AND c.organizacion_id=organizacion_refrigerio_solicitudes.organizacion_id
      AND c.asignado_miembro_id=organizacion_refrigerio_solicitudes.solicitante_miembro_id
  )
);
DROP POLICY IF EXISTS refrigerio_solicitudes_responder
  ON public.organizacion_refrigerio_solicitudes;
CREATE POLICY refrigerio_solicitudes_responder
ON public.organizacion_refrigerio_solicitudes FOR UPDATE TO authenticated
USING (public.coral_es_equipo_refrigerio(organizacion_id))
WITH CHECK (public.coral_es_equipo_refrigerio(organizacion_id));

-- La misma lista de ingredientes puede usarse para una comisión de culto o
-- para cualquier otra solicitud de servicio de Refrigerio.
ALTER TABLE public.cultos_familiares_refrigerio_menus
  ALTER COLUMN evento_id DROP NOT NULL;
ALTER TABLE public.cultos_familiares_refrigerio_menus
  ADD COLUMN IF NOT EXISTS refrigerio_solicitud_id uuid;
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_refrigerio_menus'::regclass
      AND conname='culto_refrigerio_menu_solicitud_fk'
  ) THEN
    ALTER TABLE public.cultos_familiares_refrigerio_menus
      ADD CONSTRAINT culto_refrigerio_menu_solicitud_fk
      FOREIGN KEY (refrigerio_solicitud_id)
      REFERENCES public.organizacion_refrigerio_solicitudes(id) ON DELETE CASCADE;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_refrigerio_menus'::regclass
      AND conname='culto_refrigerio_menu_destino_check'
  ) THEN
    ALTER TABLE public.cultos_familiares_refrigerio_menus
      ADD CONSTRAINT culto_refrigerio_menu_destino_check
      CHECK ((evento_id IS NOT NULL) <> (refrigerio_solicitud_id IS NOT NULL));
  END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS culto_refrigerio_menu_solicitud_unique
  ON public.cultos_familiares_refrigerio_menus(refrigerio_solicitud_id)
  WHERE refrigerio_solicitud_id IS NOT NULL;

ALTER TABLE public.tesoreria_solicitudes_gasto
  ADD COLUMN IF NOT EXISTS refrigerio_solicitud_id uuid
  REFERENCES public.organizacion_refrigerio_solicitudes(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS tesoreria_solicitudes_refrigerio_idx
  ON public.tesoreria_solicitudes_gasto(refrigerio_solicitud_id)
  WHERE refrigerio_solicitud_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_guardar_menu_solicitud(
  p_solicitud_id uuid,
  p_nombre text,
  p_porciones integer,
  p_notas text,
  p_ingredientes jsonb
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.organizacion_refrigerio_solicitudes%ROWTYPE;
  v_menu_id uuid;
  v_item jsonb;
  v_orden integer := 0;
BEGIN
  SELECT * INTO v_solicitud FROM public.organizacion_refrigerio_solicitudes
  WHERE id=p_solicitud_id;
  IF NOT FOUND OR v_solicitud.estado NOT IN ('aceptada','completada') THEN
    RAISE EXCEPTION 'Refrigerio debe aceptar la solicitud antes de preparar el menú.';
  END IF;
  IF NOT public.coral_es_equipo_refrigerio(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo de Refrigerio puede preparar este menú.';
  END IF;
  IF length(btrim(COALESCE(p_nombre,''))) NOT BETWEEN 3 AND 160
     OR p_porciones IS NULL OR p_porciones<1 OR p_porciones>10000
     OR length(COALESCE(p_notas,''))>2000 THEN
    RAISE EXCEPTION 'Completa el nombre, las porciones y al menos un ingrediente.';
  END IF;
  IF p_ingredientes IS NULL OR jsonb_typeof(p_ingredientes)<>'array'
     OR jsonb_array_length(p_ingredientes)<1 OR jsonb_array_length(p_ingredientes)>100 THEN
    RAISE EXCEPTION 'Agrega entre uno y cien ingredientes.';
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_ingredientes) LOOP
    IF length(btrim(COALESCE(v_item->>'nombre',''))) NOT BETWEEN 2 AND 160
       OR length(btrim(COALESCE(v_item->>'unidad',''))) NOT BETWEEN 1 AND 40
       OR COALESCE((v_item->>'cantidad')::numeric,0)<=0
       OR COALESCE((v_item->>'costo_unitario_estimado')::numeric,0)<=0 THEN
      RAISE EXCEPTION 'Cada ingrediente necesita nombre, cantidad, unidad y costo estimado mayor a cero.';
    END IF;
  END LOOP;

  SELECT id INTO v_menu_id FROM public.cultos_familiares_refrigerio_menus
  WHERE refrigerio_solicitud_id=v_solicitud.id;
  IF v_menu_id IS NULL THEN
    INSERT INTO public.cultos_familiares_refrigerio_menus(
      organizacion_id, refrigerio_solicitud_id, nombre, porciones, notas, actualizado_por
    ) VALUES (
      v_solicitud.organizacion_id, v_solicitud.id, btrim(p_nombre), p_porciones,
      btrim(COALESCE(p_notas,'')), (SELECT auth.uid())
    ) RETURNING id INTO v_menu_id;
  ELSE
    UPDATE public.cultos_familiares_refrigerio_menus
    SET nombre=btrim(p_nombre), porciones=p_porciones,
        notas=btrim(COALESCE(p_notas,'')), actualizado_por=(SELECT auth.uid()),
        actualizado_en=now()
    WHERE id=v_menu_id;
  END IF;
  DELETE FROM public.cultos_familiares_refrigerio_ingredientes
  WHERE menu_id=v_menu_id AND organizacion_id=v_solicitud.organizacion_id;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_ingredientes) LOOP
    v_orden := v_orden + 1;
    INSERT INTO public.cultos_familiares_refrigerio_ingredientes(
      organizacion_id, menu_id, nombre, cantidad, unidad,
      costo_unitario_estimado, orden
    ) VALUES (
      v_solicitud.organizacion_id, v_menu_id, btrim(v_item->>'nombre'),
      (v_item->>'cantidad')::numeric, btrim(v_item->>'unidad'),
      (v_item->>'costo_unitario_estimado')::numeric, v_orden
    );
  END LOOP;
  RETURN v_menu_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_guardar_menu_solicitud(uuid,text,integer,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_guardar_menu_solicitud(uuid,text,integer,text,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_solicitar_compra_menu_solicitud(
  p_solicitud_id uuid
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_solicitud public.organizacion_refrigerio_solicitudes%ROWTYPE;
  v_menu public.cultos_familiares_refrigerio_menus%ROWTYPE;
  v_monto numeric(14,2);
  v_detalle text;
  v_solicitud_gasto_id uuid;
BEGIN
  SELECT * INTO v_solicitud FROM public.organizacion_refrigerio_solicitudes
  WHERE id=p_solicitud_id;
  IF NOT FOUND OR v_solicitud.estado NOT IN ('aceptada','completada') THEN
    RAISE EXCEPTION 'La solicitud debe estar aceptada antes de enviar la compra.';
  END IF;
  IF NOT public.coral_es_equipo_refrigerio(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo de Refrigerio puede solicitar esta compra.';
  END IF;
  SELECT * INTO v_menu FROM public.cultos_familiares_refrigerio_menus
  WHERE refrigerio_solicitud_id=v_solicitud.id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Guarda primero el menú de Refrigerio.'; END IF;
  SELECT round(sum(i.cantidad*i.costo_unitario_estimado),2),
         string_agg(i.cantidad::text || ' ' || i.unidad || ' de ' || i.nombre ||
                    ' (Bs ' || i.costo_unitario_estimado::text || ' c/u)', E'\n' ORDER BY i.orden)
  INTO v_monto, v_detalle
  FROM public.cultos_familiares_refrigerio_ingredientes i
  WHERE i.menu_id=v_menu.id AND i.organizacion_id=v_solicitud.organizacion_id;
  IF v_monto IS NULL OR v_monto<=0 OR v_detalle IS NULL THEN
    RAISE EXCEPTION 'El menú debe tener ingredientes con costo estimado.';
  END IF;
  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, refrigerio_solicitud_id, categoria,
    descripcion, beneficiario, monto, solicitado_por
  ) VALUES (
    v_solicitud.organizacion_id, NULL, v_solicitud.id, 'Refrigerio',
    left('Menú: ' || v_menu.nombre || '. Porciones: ' || v_menu.porciones::text ||
         '. Ingredientes: ' || v_detalle,1000),
    left('Compra para ' || v_solicitud.actividad,160), v_monto, (SELECT auth.uid())
  ) RETURNING id INTO v_solicitud_gasto_id;
  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT v_solicitud.organizacion_id, miembro.usuario_id, 'comision_culto',
    'Solicitud de compra para Refrigerio',
    left('Revisar los ingredientes de ' || v_solicitud.actividad ||
         '. Monto estimado: Bs ' || v_monto::text,2000),
    '/organizacion/' || v_solicitud.organizacion_id::text || '/tesoreria',
    v_solicitud_gasto_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros miembro
    ON miembro.id=c.asignado_miembro_id AND miembro.organizacion_id=c.organizacion_id
   AND miembro.estado='activo'
  WHERE c.organizacion_id=v_solicitud.organizacion_id
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'tesorero 1','tesorero 2','primer lider','segundo lider','tercer lider','lider 1','lider 2','lider 3'
    )
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN v_solicitud_gasto_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_solicitar_compra_menu_solicitud(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_solicitar_compra_menu_solicitud(uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
