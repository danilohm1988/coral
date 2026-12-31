-- La preparación y compra del menú de un culto familiar corresponde al
-- titular actual de Refrigerio. Los integrantes asignados a la comisión
-- pueden participar, pero no administrar el menú ni enviar la compra.
BEGIN;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_es_titular(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_miembros m
    JOIN public.organizacion_cargos_directiva c
      ON c.organizacion_id=m.organizacion_id
     AND c.asignado_miembro_id=m.id
    WHERE m.organizacion_id=p_organizacion_id
      AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo'
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')=
          'encargado de refrigerio'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_es_titular(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_es_titular(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_culto_refrigerio_guardar_menu(
  p_evento_id uuid,
  p_nombre text,
  p_porciones integer,
  p_notas text,
  p_ingredientes jsonb
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_menu_id uuid;
  v_item jsonb;
  v_orden integer := 0;
BEGIN
  SELECT * INTO v_evento FROM public.cultos_familiares_eventos
  WHERE id=p_evento_id;
  IF NOT FOUND OR v_evento.estado='cancelado' THEN
    RAISE EXCEPTION 'No se encontró un culto familiar activo.';
  END IF;
  IF NOT public.coral_refrigerio_es_titular(v_evento.organizacion_id) THEN
    RAISE EXCEPTION 'Solo la persona titular de Refrigerio puede preparar este menú.';
  END IF;
  IF length(btrim(COALESCE(p_nombre,''))) NOT BETWEEN 3 AND 160
     OR p_porciones IS NULL OR p_porciones<1 OR p_porciones>10000
     OR length(COALESCE(p_notas,''))>2000 THEN
    RAISE EXCEPTION 'Completa el nombre, las porciones y al menos un ingrediente.';
  END IF;
  IF p_ingredientes IS NULL OR jsonb_typeof(p_ingredientes)<>'array' THEN
    RAISE EXCEPTION 'Agrega una lista válida de ingredientes.';
  END IF;
  IF jsonb_array_length(p_ingredientes)<1 OR jsonb_array_length(p_ingredientes)>100 THEN
    RAISE EXCEPTION 'El menú debe tener entre uno y cien ingredientes.';
  END IF;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_ingredientes) LOOP
    IF length(btrim(COALESCE(v_item->>'nombre',''))) NOT BETWEEN 2 AND 160
       OR length(btrim(COALESCE(v_item->>'unidad',''))) NOT BETWEEN 1 AND 40
       OR COALESCE((v_item->>'cantidad')::numeric,0)<=0
       OR COALESCE((v_item->>'costo_unitario_estimado')::numeric,0)<=0 THEN
      RAISE EXCEPTION 'Cada ingrediente necesita nombre, cantidad, unidad y costo unitario estimado mayor a cero.';
    END IF;
  END LOOP;

  INSERT INTO public.cultos_familiares_refrigerio_menus(
    organizacion_id, evento_id, nombre, porciones, notas, actualizado_por
  ) VALUES (
    v_evento.organizacion_id, v_evento.id, btrim(p_nombre), p_porciones,
    btrim(COALESCE(p_notas,'')), (SELECT auth.uid())
  )
  ON CONFLICT (evento_id) DO UPDATE SET
    nombre=EXCLUDED.nombre, porciones=EXCLUDED.porciones,
    notas=EXCLUDED.notas, actualizado_por=EXCLUDED.actualizado_por,
    actualizado_en=now()
  RETURNING id INTO v_menu_id;

  DELETE FROM public.cultos_familiares_refrigerio_ingredientes
  WHERE menu_id=v_menu_id AND organizacion_id=v_evento.organizacion_id;
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_ingredientes) LOOP
    v_orden := v_orden + 1;
    INSERT INTO public.cultos_familiares_refrigerio_ingredientes(
      organizacion_id, menu_id, nombre, cantidad, unidad,
      costo_unitario_estimado, orden
    ) VALUES (
      v_evento.organizacion_id, v_menu_id, btrim(v_item->>'nombre'),
      (v_item->>'cantidad')::numeric, btrim(v_item->>'unidad'),
      (v_item->>'costo_unitario_estimado')::numeric, v_orden
    );
  END LOOP;
  RETURN v_menu_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_refrigerio_guardar_menu(
  uuid,text,integer,text,jsonb
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_refrigerio_guardar_menu(
  uuid,text,integer,text,jsonb
) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_culto_refrigerio_solicitar_compra_menu(
  p_evento_id uuid
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_menu public.cultos_familiares_refrigerio_menus%ROWTYPE;
  v_solicitud_id uuid;
  v_monto numeric(14,2);
  v_detalle text;
BEGIN
  SELECT * INTO v_evento FROM public.cultos_familiares_eventos WHERE id=p_evento_id;
  IF NOT FOUND OR v_evento.estado='cancelado' THEN
    RAISE EXCEPTION 'No se encontró un culto familiar activo.';
  END IF;
  IF NOT public.coral_refrigerio_es_titular(v_evento.organizacion_id) THEN
    RAISE EXCEPTION 'Solo la persona titular de Refrigerio puede solicitar esta compra.';
  END IF;
  SELECT * INTO v_menu FROM public.cultos_familiares_refrigerio_menus
  WHERE evento_id=v_evento.id AND organizacion_id=v_evento.organizacion_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Guarda primero el menú de Refrigerio.'; END IF;

  SELECT round(sum(i.cantidad*i.costo_unitario_estimado),2),
         string_agg(i.cantidad::text || ' ' || i.unidad || ' de ' || i.nombre ||
                    ' (Bs ' || i.costo_unitario_estimado::text || ' c/u)', E'\n' ORDER BY i.orden)
  INTO v_monto, v_detalle
  FROM public.cultos_familiares_refrigerio_ingredientes i
  WHERE i.menu_id=v_menu.id AND i.organizacion_id=v_evento.organizacion_id;
  IF v_monto IS NULL OR v_monto<=0 OR v_detalle IS NULL THEN
    RAISE EXCEPTION 'El menú debe tener ingredientes con costo estimado.';
  END IF;

  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, culto_familiar_evento_id, categoria,
    descripcion, beneficiario, monto, solicitado_por
  ) VALUES (
    v_evento.organizacion_id, NULL, v_evento.id, 'Refrigerio',
    left('Menú: ' || v_menu.nombre || '. Porciones: ' || v_menu.porciones::text ||
         '. Ingredientes: ' || v_detalle, 1000),
    left('Compra para ' || v_evento.titulo,160), v_monto, (SELECT auth.uid())
  ) RETURNING id INTO v_solicitud_id;

  INSERT INTO public.coral_notificaciones(
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT v_evento.organizacion_id, m.usuario_id, 'comision_culto',
    'Solicitud de compra para Refrigerio',
    left('Revisar en Tesorería los ingredientes del menú ' || v_menu.nombre ||
         ' para ' || v_evento.titulo || '. Monto estimado: Bs ' || v_monto::text,2000),
    '/organizacion/' || v_evento.organizacion_id::text || '/tesoreria', v_solicitud_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id AND m.estado='activo'
  WHERE c.organizacion_id=v_evento.organizacion_id
    AND translate(lower(btrim(c.nombre)),'íáéóú','iaeou') IN (
      'tesorero 1','tesorero 2','primer lider','segundo lider','tercer lider','lider 1','lider 2','lider 3'
    )
  ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
  RETURN v_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_culto_refrigerio_solicitar_compra_menu(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_culto_refrigerio_solicitar_compra_menu(uuid)
  TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
