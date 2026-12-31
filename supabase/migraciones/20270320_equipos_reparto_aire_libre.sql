BEGIN;

-- El perfil conserva la categoría necesaria para formar equipos equilibrados.
ALTER TABLE public.perfiles_miembros
  ADD COLUMN IF NOT EXISTS genero text;
ALTER TABLE public.perfiles_miembros
  DROP CONSTRAINT IF EXISTS perfiles_miembros_genero_check;
ALTER TABLE public.perfiles_miembros
  ADD CONSTRAINT perfiles_miembros_genero_check
  CHECK (genero IS NULL OR genero IN ('hombre','mujer'));

CREATE TABLE IF NOT EXISTS public.cultos_aire_libre_equipos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  evento_id uuid NOT NULL,
  grupo smallint NOT NULL CHECK (grupo BETWEEN 1 AND 4),
  sector text NOT NULL,
  miembro_id uuid NOT NULL,
  es_lider boolean NOT NULL DEFAULT false,
  creado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT culto_aire_equipo_evento_org_fk
    FOREIGN KEY (evento_id, organizacion_id)
    REFERENCES public.cultos_familiares_eventos(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT culto_aire_equipo_miembro_org_fk
    FOREIGN KEY (miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT culto_aire_equipo_persona_unica UNIQUE (evento_id, miembro_id)
);
CREATE INDEX IF NOT EXISTS culto_aire_equipo_evento_grupo_idx
  ON public.cultos_aire_libre_equipos(evento_id, grupo);
CREATE UNIQUE INDEX IF NOT EXISTS culto_aire_equipo_lider_unico_idx
  ON public.cultos_aire_libre_equipos(evento_id, grupo) WHERE es_lider;
ALTER TABLE public.cultos_aire_libre_equipos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cultos_aire_libre_equipos FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.cultos_aire_libre_equipos TO authenticated;
DROP POLICY IF EXISTS culto_aire_equipo_leer ON public.cultos_aire_libre_equipos;
CREATE POLICY culto_aire_equipo_leer
ON public.cultos_aire_libre_equipos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_aire_libre_generar_equipos(
  p_organizacion_id uuid,
  p_evento_id uuid
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_evento_anterior uuid;
  v_codigo text;
  v_afinidad uuid[] := '{}'::uuid[];
  v_hombres uuid[] := '{}'::uuid[];
  v_mujeres uuid[] := '{}'::uuid[];
  v_lideres uuid[] := '{}'::uuid[];
  v_hombres_libres uuid[] := '{}'::uuid[];
  v_mujeres_libres uuid[] := '{}'::uuid[];
  v_lider uuid;
  v_persona uuid;
  v_grupo integer;
  v_sector text;
  v_genero_lider text;
  v_hombres_necesarios integer;
  v_mujeres_necesarias integer;
  i integer;
BEGIN
  IF NOT public.coral_es_titular_evangelismo(p_organizacion_id) THEN
    RAISE EXCEPTION 'Solo el encargado de Evangelismo puede formar estos equipos.';
  END IF;

  SELECT * INTO v_evento
  FROM public.cultos_familiares_eventos e
  WHERE e.id=p_evento_id AND e.organizacion_id=p_organizacion_id
    AND e.tipo_evento='aire_libre' AND e.estado='programado';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No se encontró un culto al aire libre programado.';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.cultos_aire_libre_equipos eq
    WHERE eq.evento_id=p_evento_id
  ) THEN
    RETURN 16;
  END IF;

  -- Toma como referencia el culto cronológicamente anterior cuyos equipos sí se formaron.
  SELECT e.id INTO v_evento_anterior
  FROM public.cultos_familiares_eventos e
  WHERE e.organizacion_id=p_organizacion_id AND e.tipo_evento='aire_libre'
    AND e.id<>p_evento_id AND e.estado<>'cancelado'
    AND e.empieza_en<v_evento.empieza_en
    AND EXISTS (
      SELECT 1 FROM public.cultos_aire_libre_equipos eq WHERE eq.evento_id=e.id
    )
  ORDER BY e.empieza_en DESC LIMIT 1;

  -- El área EVA puede tener un código propio dentro de la organización.
  SELECT COALESCE(
    (SELECT c.afinidad_codigo
     FROM public.organizacion_cargos_directiva c
     WHERE c.organizacion_id=p_organizacion_id
       AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de evangelismo'
       AND c.afinidad_codigo IS NOT NULL
     ORDER BY c.created_at NULLS LAST LIMIT 1),
    (SELECT a.codigo FROM public.cuestionario_areas_servicio a
     WHERE a.organizacion_id=p_organizacion_id AND a.activo
       AND translate(lower(btrim(a.nombre)),'áéíóúü','aeiouu')='evangelismo'
     LIMIT 1),
    'EVA'
  ) INTO v_codigo;

  WITH evaluacion_reciente AS (
    SELECT DISTINCT ON (e.organizacion_miembro_id)
      e.id, e.organizacion_miembro_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
      AND m.estado='activo'
    WHERE e.organizacion_id=p_organizacion_id AND e.estado='completada'
    ORDER BY e.organizacion_miembro_id, e.completada_en DESC NULLS LAST, e.id DESC
  ), resultados AS (
    SELECT er.organizacion_miembro_id, r.afinidad_codigo, r.puntuacion
    FROM evaluacion_reciente er
    JOIN public.cuestionario_resultados r ON r.evaluacion_id=er.id
  ), principales AS (
    SELECT r.organizacion_miembro_id
    FROM resultados r
    WHERE r.afinidad_codigo=v_codigo AND r.puntuacion>0
      AND r.puntuacion >= ALL (
        SELECT otro.puntuacion FROM resultados otro
        WHERE otro.organizacion_miembro_id=r.organizacion_miembro_id
      )
  )
  SELECT COALESCE(array_agg(DISTINCT organizacion_miembro_id), '{}'::uuid[])
  INTO v_afinidad FROM principales;

  SELECT COALESCE(array_agg(candidato.id ORDER BY random()), '{}'::uuid[])
  INTO v_hombres
  FROM (
    SELECT m.id
    FROM public.organizacion_miembros m
    JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id AND pm.genero='hombre'
    WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_programa p
        WHERE p.evento_id=p_evento_id AND m.id=ANY(p.asignados_miembro_ids)
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_comisiones c
        WHERE c.evento_id=p_evento_id AND m.id=ANY(c.asignados_miembro_ids)
      )
      AND (v_evento_anterior IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.cultos_aire_libre_equipos previo
        WHERE previo.evento_id=v_evento_anterior AND previo.miembro_id=m.id
      ))
  ) candidato;

  SELECT COALESCE(array_agg(candidato.id ORDER BY random()), '{}'::uuid[])
  INTO v_mujeres
  FROM (
    SELECT m.id
    FROM public.organizacion_miembros m
    JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id AND pm.genero='mujer'
    WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_programa p
        WHERE p.evento_id=p_evento_id AND m.id=ANY(p.asignados_miembro_ids)
      )
      AND NOT EXISTS (
        SELECT 1 FROM public.cultos_familiares_comisiones c
        WHERE c.evento_id=p_evento_id AND m.id=ANY(c.asignados_miembro_ids)
      )
      AND (v_evento_anterior IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.cultos_aire_libre_equipos previo
        WHERE previo.evento_id=v_evento_anterior AND previo.miembro_id=m.id
      ))
  ) candidato;

  SELECT COALESCE(array_agg(x.id ORDER BY random()), '{}'::uuid[])
  INTO v_lideres
  FROM (
    SELECT disponible.id
    FROM unnest(v_hombres || v_mujeres) AS disponible(id)
    WHERE disponible.id=ANY(v_afinidad)
    ORDER BY random()
    LIMIT 4
  ) x;

  IF cardinality(v_hombres)<8 OR cardinality(v_mujeres)<8 THEN
    RAISE EXCEPTION 'Se necesitan al menos 8 hombres y 8 mujeres disponibles, con perfil completado, sin asignación en el cronograma ni participación en el culto al aire libre anterior.';
  END IF;
  IF cardinality(v_lideres)<4 THEN
    RAISE EXCEPTION 'Se necesitan 4 miembros disponibles con afinidad principal en Evangelismo para dirigir los grupos.';
  END IF;

  SELECT COALESCE(array_agg(x.id ORDER BY random()), '{}'::uuid[])
  INTO v_hombres_libres FROM unnest(v_hombres) AS x(id)
  WHERE NOT x.id=ANY(v_lideres);
  SELECT COALESCE(array_agg(x.id ORDER BY random()), '{}'::uuid[])
  INTO v_mujeres_libres FROM unnest(v_mujeres) AS x(id)
  WHERE NOT x.id=ANY(v_lideres);

  DELETE FROM public.cultos_aire_libre_equipos WHERE evento_id=p_evento_id;
  FOR v_grupo IN 1..4 LOOP
    v_sector:=CASE v_grupo
      WHEN 1 THEN 'Sector norte'
      WHEN 2 THEN 'Sector este'
      WHEN 3 THEN 'Sector sur'
      ELSE 'Sector oeste' END;
    v_lider:=v_lideres[v_grupo];
    SELECT pm.genero INTO v_genero_lider
    FROM public.organizacion_miembros m
    JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
    WHERE m.id=v_lider;
    INSERT INTO public.cultos_aire_libre_equipos(
      organizacion_id,event_id,grupo,sector,miembro_id,es_lider
    ) VALUES (p_organizacion_id,p_evento_id,v_grupo,v_sector,v_lider,true);

    v_hombres_necesarios:=CASE WHEN v_genero_lider='hombre' THEN 1 ELSE 2 END;
    v_mujeres_necesarias:=CASE WHEN v_genero_lider='mujer' THEN 1 ELSE 2 END;
    FOR i IN 1..v_hombres_necesarios LOOP
      v_persona:=v_hombres_libres[1];
      v_hombres_libres:=v_hombres_libres[2:cardinality(v_hombres_libres)];
      INSERT INTO public.cultos_aire_libre_equipos(
        organizacion_id,event_id,grupo,sector,miembro_id,es_lider
      ) VALUES (p_organizacion_id,p_evento_id,v_grupo,v_sector,v_persona,false);
    END LOOP;
    FOR i IN 1..v_mujeres_necesarias LOOP
      v_persona:=v_mujeres_libres[1];
      v_mujeres_libres:=v_mujeres_libres[2:cardinality(v_mujeres_libres)];
      INSERT INTO public.cultos_aire_libre_equipos(
        organizacion_id,event_id,grupo,sector,miembro_id,es_lider
      ) VALUES (p_organizacion_id,p_evento_id,v_grupo,v_sector,v_persona,false);
    END LOOP;
  END LOOP;
  RETURN 16;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_aire_libre_generar_equipos(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_aire_libre_generar_equipos(uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_aire_libre_notificar_equipo()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_evento public.cultos_familiares_eventos%ROWTYPE;
  v_nombre text;
BEGIN
  SELECT * INTO v_evento
  FROM public.cultos_familiares_eventos e
  WHERE e.id=NEW.evento_id AND e.organizacion_id=NEW.organizacion_id;
  v_nombre:=CASE WHEN NEW.es_lider THEN 'jefe de grupo' ELSE 'integrante del grupo' END;
  INSERT INTO public.coral_notificaciones(
    organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
  )
  SELECT NEW.organizacion_id,m.usuario_id,'comision_culto',
    'Te asignaron al equipo de folletos',
    left(concat_ws(E'\n',
      'Fuiste asignado como ' || v_nombre || ' del grupo ' || NEW.grupo || '.',
      'Sector: ' || NEW.sector || '.',
      'El equipo trabajará como máximo a dos cuadras del lugar del culto.',
      'Actividad: ' || v_evento.titulo,
      'Fecha y hora: ' || to_char(v_evento.empieza_en AT TIME ZONE 'America/La_Paz','DD/MM/YYYY HH24:MI'),
      CASE WHEN NULLIF(btrim(v_evento.lugar),'') IS NOT NULL
        THEN 'Lugar: ' || v_evento.lugar END
    ),2000),
    '/organizacion/' || NEW.organizacion_id::text ||
      '/cultos-familiares?modo=aire-libre&evento=' || NEW.evento_id::text,
    NEW.id
  FROM public.organizacion_miembros m
  WHERE m.id=NEW.miembro_id AND m.organizacion_id=NEW.organizacion_id
    AND m.estado='activo'
  ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
    titulo=EXCLUDED.titulo,mensaje=EXCLUDED.mensaje,ruta=EXCLUDED.ruta,
    creada_en=now(),leida_en=NULL,push_enviado_en=NULL;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_aire_libre_notificar_equipo() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_aire_libre_notificar_integrante
  ON public.cultos_aire_libre_equipos;
CREATE TRIGGER coral_aire_libre_notificar_integrante
AFTER INSERT ON public.cultos_aire_libre_equipos
FOR EACH ROW EXECUTE FUNCTION public.coral_aire_libre_notificar_equipo();

CREATE OR REPLACE FUNCTION public.coral_aire_libre_actualizar_aviso_equipo()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.tipo_evento<>'aire_libre' OR OLD.empieza_en IS NOT DISTINCT FROM NEW.empieza_en THEN
    RETURN NEW;
  END IF;
  UPDATE public.coral_notificaciones n
  SET titulo='Culto al aire libre reprogramado',
      mensaje=left(concat_ws(E'\n',
        'El culto al aire libre fue reprogramado.',
        'Actividad: ' || NEW.titulo,
        'Fecha y hora: ' || to_char(NEW.empieza_en AT TIME ZONE 'America/La_Paz','DD/MM/YYYY HH24:MI'),
        'Tu grupo: ' || equipo.grupo || ' · ' || equipo.sector,
        'El equipo trabajará como máximo a dos cuadras del lugar del culto.',
        CASE WHEN NULLIF(btrim(NEW.lugar),'') IS NOT NULL THEN 'Lugar: ' || NEW.lugar END
      ),2000),
      ruta='/organizacion/' || NEW.organizacion_id::text ||
        '/cultos-familiares?modo=aire-libre&evento=' || NEW.id::text,
      creada_en=now(),leida_en=NULL,push_enviado_en=NULL
  FROM public.cultos_aire_libre_equipos equipo
  WHERE equipo.evento_id=NEW.id AND equipo.id=n.referencia_id
    AND n.organizacion_id=NEW.organizacion_id AND n.tipo='comision_culto';
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_aire_libre_actualizar_aviso_equipo() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_aire_libre_actualizar_aviso_equipo
  ON public.cultos_familiares_eventos;
CREATE TRIGGER coral_aire_libre_actualizar_aviso_equipo
AFTER UPDATE OF empieza_en ON public.cultos_familiares_eventos
FOR EACH ROW WHEN (OLD.empieza_en IS DISTINCT FROM NEW.empieza_en)
EXECUTE FUNCTION public.coral_aire_libre_actualizar_aviso_equipo();

NOTIFY pgrst, 'reload schema';
COMMIT;
