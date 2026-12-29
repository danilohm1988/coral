-- Refrigerio: afinidad por organización y equipo automático que conserva
-- las asignaciones de afinidad cuando se agregan colaboradores manualmente.
BEGIN;

-- Con 10 secciones, Refrigerio eleva el cuestionario a 110 preguntas.
-- La migración anterior dejó límites de 100 en ambas tablas.
ALTER TABLE public.cuestionario_versiones
  DROP CONSTRAINT IF EXISTS cuestionario_versiones_cantidad_preguntas_check;
ALTER TABLE public.cuestionario_versiones
  ADD CONSTRAINT cuestionario_versiones_cantidad_preguntas_check
  CHECK (cantidad_preguntas BETWEEN 1 AND 200);
ALTER TABLE public.cuestionario_preguntas
  DROP CONSTRAINT IF EXISTS cuestionario_preguntas_numero_check;
ALTER TABLE public.cuestionario_preguntas
  ADD CONSTRAINT cuestionario_preguntas_numero_check
  CHECK (numero BETWEEN 1 AND 200);

INSERT INTO public.cuestionario_areas_servicio(
  organizacion_id, codigo, nombre, descripcion, orden
)
SELECT o.id, 'REF', 'Refrigerio',
       'Preparar y servir refrigerios para las actividades de la organización.', 110
FROM public.organizaciones o
ON CONFLICT (organizacion_id, codigo) DO NOTHING;

-- Publica una nueva versión por organización, copiando su cuestionario vigente
-- y agregando las 10 preguntas revisadas de Refrigerio. Las versiones previas
-- y las evaluaciones en curso permanecen intactas.
DO $$
DECLARE
  v_org record;
  v_anterior_id uuid;
  v_nueva_id uuid;
  v_numero_version integer;
  v_siguiente_version integer;
  v_pregunta record;
  v_opcion record;
  v_pregunta_nueva_id uuid;
  v_numero_pregunta integer;
  v_pregunta_json jsonb;
  v_opcion_json jsonb;
  v_preguntas_refrigerio jsonb := $json$
  [
    {"codigo":"REF_01","texto":"¿Qué interés tienes en colaborar en Refrigerio?","opciones":[
      {"codigo":"regular","texto":"Quiero formar parte del equipo y apoyar con frecuencia.","puntos":5},
      {"codigo":"ocasional","texto":"Puedo colaborar en algunas actividades.","puntos":3},
      {"codigo":"conocer","texto":"Quiero conocer las tareas antes de decidir.","puntos":1},
      {"codigo":"no_actual","texto":"Por ahora no deseo participar.","puntos":0}]},
    {"codigo":"REF_02","texto":"¿Qué experiencia tienes preparando o sirviendo alimentos para varias personas?","opciones":[
      {"codigo":"coordino_grupo","texto":"He coordinado la preparación de alimentos para grupos.","puntos":5},
      {"codigo":"ayuda_actividades","texto":"He ayudado a preparar o servir comida en actividades.","puntos":4},
      {"codigo":"cocina_pocos","texto":"Tengo experiencia cocinando para pocas personas.","puntos":2},
      {"codigo":"sin_experiencia_aprendo","texto":"No tengo experiencia, pero quiero aprender.","puntos":1}]},
    {"codigo":"REF_03","texto":"Al preparar un menú, ¿qué podrías hacer?","opciones":[
      {"codigo":"proponer","texto":"Proponer opciones sencillas.","puntos":4},
      {"codigo":"seguir_receta","texto":"Seguir una receta o instrucciones.","puntos":4},
      {"codigo":"ajustar_presupuesto","texto":"Ayudar a adaptar el menú a un presupuesto indicado.","puntos":5},
      {"codigo":"necesito_orientacion","texto":"Necesito orientación para hacerlo.","puntos":2}]},
    {"codigo":"REF_04","texto":"¿Puedes ayudar a calcular las cantidades de ingredientes según el número de asistentes?","opciones":[
      {"codigo":"calculo","texto":"Sí, puedo calcularlas.","puntos":5},
      {"codigo":"calculo_guia","texto":"Puedo hacerlo con una guía.","puntos":4},
      {"codigo":"medir_indicacion","texto":"Puedo medir y preparar cantidades si me indican cuánto.","puntos":3},
      {"codigo":"aprender_cantidades","texto":"Necesito aprender.","puntos":1}]},
    {"codigo":"REF_05","texto":"¿Qué preparación de alimentos puedes apoyar?","opciones":[
      {"codigo":"lavar_cortar","texto":"Lavar, pelar y cortar ingredientes.","puntos":4},
      {"codigo":"preparar_sencillo","texto":"Preparar bebidas o alimentos sencillos.","puntos":5},
      {"codigo":"armar_porciones","texto":"Armar y organizar las porciones.","puntos":4},
      {"codigo":"fuera_preparacion","texto":"Prefiero apoyar en tareas fuera de la preparación.","puntos":2}]},
    {"codigo":"REF_06","texto":"¿Qué tan familiarizado estás con la higiene y el cuidado al manipular alimentos?","opciones":[
      {"codigo":"higiene_conozco","texto":"Conozco las prácticas y las aplico.","puntos":5},
      {"codigo":"higiene_basica","texto":"Conozco algunas y puedo seguir instrucciones.","puntos":4},
      {"codigo":"higiene_orientacion","texto":"Necesito que me orienten.","puntos":2},
      {"codigo":"no_alimentos","texto":"Prefiero no trabajar con alimentos.","puntos":0}]},
    {"codigo":"REF_07","texto":"¿Cómo podrías ayudar durante el servicio del refrigerio?","opciones":[
      {"codigo":"servir","texto":"Servir y distribuir las porciones.","puntos":5},
      {"codigo":"mesa","texto":"Organizar la mesa y mantenerla abastecida.","puntos":4},
      {"codigo":"fila","texto":"Recibir a las personas y ordenar la fila.","puntos":3},
      {"codigo":"tarea_concreta","texto":"Puedo ayudar si me asignan una tarea concreta.","puntos":2}]},
    {"codigo":"REF_08","texto":"¿Podrías revisar qué ingredientes y utensilios hay antes de una actividad?","opciones":[
      {"codigo":"revisar_ambos","texto":"Sí, puedo revisar existencias y anotar lo que falta.","puntos":5},
      {"codigo":"lista_compartida","texto":"Puedo ayudar a preparar la lista con otra persona.","puntos":4},
      {"codigo":"revisar_uno","texto":"Puedo revisar ingredientes o utensilios, pero no ambos.","puntos":3},
      {"codigo":"sin_disponibilidad","texto":"No tengo disponibilidad para esa tarea.","puntos":0}]},
    {"codigo":"REF_09","texto":"¿En qué momento podrías colaborar el día del culto familiar?","opciones":[
      {"codigo":"todo","texto":"En la preparación, el servicio y el orden final.","puntos":5},
      {"codigo":"preparacion_servicio","texto":"En la preparación y el servicio.","puntos":4},
      {"codigo":"solo_servicio","texto":"Solo durante el servicio.","puntos":3},
      {"codigo":"variable","texto":"Mi disponibilidad cambia en cada actividad.","puntos":1}]},
    {"codigo":"REF_10","texto":"¿Puedes ayudar a consultar y comunicar si hay alergias o restricciones alimentarias que deban considerarse?","opciones":[
      {"codigo":"consultar_comunicar","texto":"Sí, puedo consultarlo y comunicarlo con cuidado.","puntos":5},
      {"codigo":"preguntas_guia","texto":"Puedo ayudar si me indican qué preguntar y a quién informar.","puntos":4},
      {"codigo":"seguir_indicaciones","texto":"Puedo seguir las indicaciones, pero prefiero no hacer consultas.","puntos":3},
      {"codigo":"sin_disponibilidad","texto":"No tengo disponibilidad para esa tarea.","puntos":0}]}
  ]
  $json$::jsonb;
BEGIN
  SELECT COALESCE(max(numero_version), 0) + 1
  INTO v_siguiente_version
  FROM public.cuestionario_versiones;

  FOR v_org IN SELECT id FROM public.organizaciones ORDER BY id LOOP
    SELECT v.id, v.numero_version INTO v_anterior_id, v_numero_version
    FROM public.cuestionario_versiones v
    WHERE v.organizacion_id=v_org.id AND v.estado='publicada'
    ORDER BY v.numero_version DESC LIMIT 1;
    IF v_anterior_id IS NULL THEN CONTINUE; END IF;

    IF EXISTS (
      SELECT 1 FROM public.cuestionario_preguntas p
      WHERE p.version_id=v_anterior_id AND p.codigo='REF_01'
    ) THEN
      CONTINUE;
    END IF;

    INSERT INTO public.cuestionario_versiones(
      organizacion_id, numero_version, nombre, estado,
      cantidad_preguntas, publicada_en
    )
    SELECT v_org.id, v_siguiente_version,
           'Cuestionario de la organización · ' || v_siguiente_version::text,
           'borrador',
           (SELECT count(*) FROM public.cuestionario_preguntas p
            WHERE p.version_id=v_anterior_id) + 10,
           NULL
    RETURNING id INTO v_nueva_id;

    FOR v_pregunta IN
      SELECT p.* FROM public.cuestionario_preguntas p
      WHERE p.version_id=v_anterior_id ORDER BY p.numero
    LOOP
      INSERT INTO public.cuestionario_preguntas(
        version_id, codigo, numero, bloque, texto, tipo,
        obligatoria, configuracion
      ) VALUES (
        v_nueva_id, v_pregunta.codigo, v_pregunta.numero,
        v_pregunta.bloque, v_pregunta.texto, v_pregunta.tipo,
        v_pregunta.obligatoria, v_pregunta.configuracion
      ) RETURNING id INTO v_pregunta_nueva_id;

      INSERT INTO public.cuestionario_opciones(
        pregunta_id, codigo, texto, orden, puntuaciones, activa
      )
      SELECT v_pregunta_nueva_id, o.codigo, o.texto, o.orden,
             o.puntuaciones, o.activa
      FROM public.cuestionario_opciones o
      WHERE o.pregunta_id=v_pregunta.id;
    END LOOP;

    SELECT COALESCE(max(numero), 0) + 1 INTO v_numero_pregunta
    FROM public.cuestionario_preguntas WHERE version_id=v_nueva_id;
    FOR v_pregunta_json IN SELECT value FROM jsonb_array_elements(v_preguntas_refrigerio)
    LOOP
      INSERT INTO public.cuestionario_preguntas(
        version_id, codigo, numero, bloque, texto, tipo, obligatoria, configuracion
      ) VALUES (
        v_nueva_id, v_pregunta_json->>'codigo', v_numero_pregunta,
        'habilidades', v_pregunta_json->>'texto', 'seleccion_unica', true,
        '{"afinidad":"REF"}'::jsonb
      ) RETURNING id INTO v_pregunta_nueva_id;

      FOR v_opcion_json IN SELECT value FROM jsonb_array_elements(v_pregunta_json->'opciones')
      LOOP
        INSERT INTO public.cuestionario_opciones(
          pregunta_id, codigo, texto, orden, puntuaciones, activa
        ) VALUES (
          v_pregunta_nueva_id, v_opcion_json->>'codigo', v_opcion_json->>'texto',
          (SELECT count(*)::smallint + 1
           FROM public.cuestionario_opciones o
           WHERE o.pregunta_id=v_pregunta_nueva_id),
          jsonb_build_object('REF', (v_opcion_json->>'puntos')::numeric), true
        );
      END LOOP;
      v_numero_pregunta := v_numero_pregunta + 1;
    END LOOP;

    UPDATE public.cuestionario_versiones
    SET estado='retirada'
    WHERE id=v_anterior_id;
    UPDATE public.cuestionario_versiones
    SET estado='publicada', publicada_en=now()
    WHERE id=v_nueva_id;
    v_siguiente_version := v_siguiente_version + 1;
  END LOOP;
END;
$$;

-- Las ayudas existentes en cargos automáticos se conservan; las nuevas
-- personas con Refrigerio como afinidad principal se añaden sin borrar otras.
ALTER TABLE public.organizacion_cargo_apoyos
  ADD COLUMN IF NOT EXISTS asignacion_origen text NOT NULL DEFAULT 'manual';
ALTER TABLE public.organizacion_cargo_apoyos
  DROP CONSTRAINT IF EXISTS organizacion_cargo_apoyos_origen_check;
ALTER TABLE public.organizacion_cargo_apoyos
  ADD CONSTRAINT organizacion_cargo_apoyos_origen_check
  CHECK (asignacion_origen IN ('afinidad', 'manual'));

UPDATE public.organizacion_cargo_apoyos ca
SET asignacion_origen='afinidad'
FROM public.organizacion_cargos_directiva c
WHERE c.id=ca.cargo_id AND c.organizacion_id=ca.organizacion_id
  AND c.equipo_apoyo_automatico AND c.afinidad_codigo IS NOT NULL;

CREATE OR REPLACE FUNCTION public.coral_actualizar_apoyos_automaticos(
  p_organizacion_id uuid
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo record;
  v_insertados integer := 0;
  v_filas integer := 0;
BEGIN
  FOR v_cargo IN
    SELECT c.id, c.afinidad_codigo, c.asignado_miembro_id, c.creado_por
    FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=p_organizacion_id
      AND c.equipo_apoyo_automatico
      AND c.afinidad_codigo IS NOT NULL
  LOOP
    INSERT INTO public.organizacion_cargo_apoyos(
      organizacion_id, cargo_id, organizacion_miembro_id,
      permisos, creado_por, asignacion_origen
    )
    SELECT p_organizacion_id, v_cargo.id, m.id, '{}'::text[],
           v_cargo.creado_por, 'afinidad'
    FROM public.organizacion_miembros m
    JOIN LATERAL (
      SELECT e.id FROM public.cuestionario_evaluaciones e
      WHERE e.organizacion_miembro_id=m.id
        AND e.organizacion_id=m.organizacion_id
        AND e.estado='completada'
      ORDER BY e.completada_en DESC NULLS LAST LIMIT 1
    ) evaluacion ON true
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=evaluacion.id
     AND r.afinidad_codigo=v_cargo.afinidad_codigo
     AND r.puntuacion>0
    WHERE m.organizacion_id=p_organizacion_id
      AND m.estado='activo'
      AND (v_cargo.asignado_miembro_id IS NULL OR m.id<>v_cargo.asignado_miembro_id)
      AND NOT EXISTS (
        SELECT 1 FROM public.cuestionario_resultados rr
        WHERE rr.evaluacion_id=evaluacion.id
          AND rr.puntuacion>r.puntuacion
      )
    ON CONFLICT (cargo_id, organizacion_miembro_id) DO NOTHING;
    GET DIAGNOSTICS v_filas = ROW_COUNT;
    v_insertados := v_insertados + v_filas;
  END LOOP;
  RETURN v_insertados;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_actualizar_apoyos_automaticos(uuid) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_lista_equipo(
  p_organizacion_id uuid
) RETURNS TABLE (
  miembro_id uuid,
  persona_nombre text,
  asignacion_origen text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cargo_id uuid;
BEGIN
  SELECT c.id INTO v_cargo_id
  FROM public.organizacion_cargos_directiva c
  WHERE c.organizacion_id=p_organizacion_id
    AND lower(btrim(c.nombre))='encargado de refrigerio'
    AND (
      EXISTS (
        SELECT 1 FROM public.organizacion_miembros titular
        WHERE titular.id=c.asignado_miembro_id AND titular.organizacion_id=c.organizacion_id
          AND titular.usuario_id=(SELECT auth.uid()) AND titular.estado='activo'
      )
      OR EXISTS (
        SELECT 1 FROM public.organizacion_cargo_apoyos apoyo
        JOIN public.organizacion_miembros miembro
          ON miembro.id=apoyo.organizacion_miembro_id AND miembro.organizacion_id=apoyo.organizacion_id
        WHERE apoyo.cargo_id=c.id AND apoyo.organizacion_id=c.organizacion_id
          AND miembro.usuario_id=(SELECT auth.uid()) AND miembro.estado='activo'
      )
    );
  IF v_cargo_id IS NULL THEN
    RAISE EXCEPTION 'Solo la persona encargada de Refrigerio puede gestionar este equipo.';
  END IF;
  RETURN QUERY
  SELECT m.id,
         COALESCE(NULLIF(btrim(pm.nombre_completo),''),
                  NULLIF(btrim(u.nombre),''),
                  NULLIF(btrim(u.usuario),''),
                  'Miembro activo')::text,
         ca.asignacion_origen
  FROM public.organizacion_cargo_apoyos ca
  JOIN public.organizacion_miembros m
    ON m.id=ca.organizacion_miembro_id
   AND m.organizacion_id=ca.organizacion_id AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  WHERE ca.organizacion_id=p_organizacion_id AND ca.cargo_id=v_cargo_id
  ORDER BY (ca.asignacion_origen='afinidad') DESC, persona_nombre;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_lista_equipo(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_lista_equipo(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_lista_candidatos(
  p_organizacion_id uuid
) RETURNS TABLE (miembro_id uuid, persona_nombre text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros titular
      ON titular.id=c.asignado_miembro_id AND titular.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND lower(btrim(c.nombre))='encargado de refrigerio'
      AND titular.usuario_id=(SELECT auth.uid()) AND titular.estado='activo'
  ) THEN
    RAISE EXCEPTION 'Solo la persona encargada de Refrigerio puede gestionar este equipo.';
  END IF;

  RETURN QUERY
  SELECT m.id,
         COALESCE(NULLIF(btrim(pm.nombre_completo),''),
                  NULLIF(btrim(u.nombre),''),
                  NULLIF(btrim(u.usuario),''),
                  'Miembro activo')::text
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  LEFT JOIN public.usuarios u ON u.id=m.usuario_id
  WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
    AND NOT EXISTS (
      SELECT 1 FROM public.organizacion_cargos_directiva c
      WHERE c.organizacion_id=p_organizacion_id
        AND lower(btrim(c.nombre))='encargado de refrigerio'
        AND c.asignado_miembro_id=m.id
    )
  ORDER BY persona_nombre;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_lista_candidatos(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_lista_candidatos(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_agregar_colaborador(
  p_organizacion_id uuid,
  p_miembro_id uuid
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cargo_id uuid;
BEGIN
  SELECT c.id INTO v_cargo_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
  WHERE c.organizacion_id=p_organizacion_id
    AND lower(btrim(c.nombre))='encargado de refrigerio'
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF v_cargo_id IS NULL THEN
    RAISE EXCEPTION 'Solo la persona encargada de Refrigerio puede añadir colaboradores.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=p_miembro_id AND m.organizacion_id=p_organizacion_id
      AND m.estado='activo'
  ) THEN
    RAISE EXCEPTION 'El colaborador debe ser miembro activo de esta organización.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    WHERE c.id=v_cargo_id AND c.asignado_miembro_id=p_miembro_id
  ) THEN
    RAISE EXCEPTION 'La persona titular ya forma parte del equipo de Refrigerio.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.organizacion_cargo_apoyos ca
    WHERE ca.cargo_id=v_cargo_id AND ca.organizacion_miembro_id=p_miembro_id
      AND ca.asignacion_origen='afinidad'
  ) THEN
    RETURN;
  END IF;
  INSERT INTO public.organizacion_cargo_apoyos(
    organizacion_id, cargo_id, organizacion_miembro_id,
    permisos, creado_por, asignacion_origen
  ) VALUES (
    p_organizacion_id, v_cargo_id, p_miembro_id, '{}'::text[],
    (SELECT auth.uid()), 'manual'
  )
  ON CONFLICT (cargo_id, organizacion_miembro_id) DO NOTHING;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_agregar_colaborador(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_agregar_colaborador(uuid, uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_refrigerio_quitar_colaborador(
  p_organizacion_id uuid,
  p_miembro_id uuid
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cargo_id uuid;
BEGIN
  SELECT c.id INTO v_cargo_id
  FROM public.organizacion_cargos_directiva c
  JOIN public.organizacion_miembros m
    ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
  WHERE c.organizacion_id=p_organizacion_id
    AND lower(btrim(c.nombre))='encargado de refrigerio'
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  IF v_cargo_id IS NULL THEN
    RAISE EXCEPTION 'Solo la persona encargada de Refrigerio puede gestionar este equipo.';
  END IF;
  DELETE FROM public.organizacion_cargo_apoyos ca
  WHERE ca.cargo_id=v_cargo_id AND ca.organizacion_id=p_organizacion_id
    AND ca.organizacion_miembro_id=p_miembro_id
    AND ca.asignacion_origen='manual';
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrigerio_quitar_colaborador(uuid, uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_refrigerio_quitar_colaborador(uuid, uuid)
  TO authenticated;

-- Cuando una persona inicia una nueva versión publicada, conserva sus
-- respuestas anteriores por código de pregunta/opción. Así puede contestar
-- únicamente las preguntas agregadas sin perder afinidades previas.
CREATE OR REPLACE FUNCTION public.coral_copiar_respuestas_version_anterior()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evaluacion_anterior uuid;
BEGIN
  IF NEW.estado <> 'en_progreso' THEN
    RETURN NEW;
  END IF;

  SELECT e.id INTO v_evaluacion_anterior
  FROM public.cuestionario_evaluaciones e
  WHERE e.organizacion_miembro_id=NEW.organizacion_miembro_id
    AND e.organizacion_id=NEW.organizacion_id
    AND e.estado='completada'
    AND e.version_id<>NEW.version_id
  ORDER BY e.completada_en DESC NULLS LAST, e.created_at DESC
  LIMIT 1;

  IF v_evaluacion_anterior IS NULL THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.cuestionario_respuestas(
    evaluacion_id, version_id, pregunta_id, opcion_id, respuesta_texto
  )
  SELECT NEW.id, NEW.version_id, pregunta_nueva.id, opcion_nueva.id,
         CASE WHEN respuesta.opcion_id IS NULL
              THEN respuesta.respuesta_texto ELSE NULL END
  FROM public.cuestionario_respuestas respuesta
  JOIN public.cuestionario_preguntas pregunta_anterior
    ON pregunta_anterior.id=respuesta.pregunta_id
   AND pregunta_anterior.version_id=respuesta.version_id
  JOIN public.cuestionario_preguntas pregunta_nueva
    ON pregunta_nueva.version_id=NEW.version_id
   AND pregunta_nueva.codigo=pregunta_anterior.codigo
  LEFT JOIN public.cuestionario_opciones opcion_anterior
    ON opcion_anterior.id=respuesta.opcion_id
   AND opcion_anterior.pregunta_id=pregunta_anterior.id
  LEFT JOIN public.cuestionario_opciones opcion_nueva
    ON opcion_nueva.pregunta_id=pregunta_nueva.id
   AND opcion_nueva.codigo=opcion_anterior.codigo
  WHERE respuesta.evaluacion_id=v_evaluacion_anterior
    AND (respuesta.opcion_id IS NULL OR opcion_nueva.id IS NOT NULL);

  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_copiar_respuestas_version_anterior() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_copiar_respuestas_version_anterior
  ON public.cuestionario_evaluaciones;
CREATE TRIGGER coral_copiar_respuestas_version_anterior
AFTER INSERT ON public.cuestionario_evaluaciones
FOR EACH ROW EXECUTE FUNCTION public.coral_copiar_respuestas_version_anterior();

-- El cargo de Cultos familiares admite exactamente tres ayudantes manuales.
CREATE OR REPLACE FUNCTION public.coral_limitar_apoyos_cultos_familiares()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_es_culto boolean;
  v_cantidad integer;
BEGIN
  IF NEW.asignacion_origen <> 'manual' THEN RETURN NEW; END IF;
  SELECT lower(btrim(c.nombre))='encargado de cultos familiares'
  INTO v_es_culto
  FROM public.organizacion_cargos_directiva c
  WHERE c.id=NEW.cargo_id AND c.organizacion_id=NEW.organizacion_id;
  IF NOT COALESCE(v_es_culto,false) THEN RETURN NEW; END IF;

  SELECT count(*) INTO v_cantidad
  FROM public.organizacion_cargo_apoyos a
  WHERE a.cargo_id=NEW.cargo_id AND a.organizacion_id=NEW.organizacion_id
    AND a.asignacion_origen='manual'
    AND a.organizacion_miembro_id<>NEW.organizacion_miembro_id;
  IF v_cantidad >= 3 THEN
    RAISE EXCEPTION 'Cultos familiares permite exactamente tres colaboradores manuales.';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_limitar_apoyos_cultos_familiares() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_limitar_apoyos_cultos_familiares
  ON public.organizacion_cargo_apoyos;
CREATE TRIGGER coral_limitar_apoyos_cultos_familiares
BEFORE INSERT OR UPDATE OF asignacion_origen, cargo_id, organizacion_miembro_id
ON public.organizacion_cargo_apoyos FOR EACH ROW
EXECUTE FUNCTION public.coral_limitar_apoyos_cultos_familiares();

NOTIFY pgrst, 'reload schema';
COMMIT;
