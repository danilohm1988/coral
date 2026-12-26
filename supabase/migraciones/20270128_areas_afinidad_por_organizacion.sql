-- Áreas y puntuaciones de afinidad propias de cada organización.
BEGIN;

CREATE TABLE IF NOT EXISTS public.cuestionario_areas_servicio (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  codigo text NOT NULL DEFAULT ('AR_' || replace(gen_random_uuid()::text, '-', '')),
  nombre text NOT NULL CHECK (length(btrim(nombre)) BETWEEN 2 AND 100),
  descripcion text NOT NULL DEFAULT '' CHECK (length(descripcion) <= 500),
  orden integer NOT NULL DEFAULT 100,
  activo boolean NOT NULL DEFAULT true,
  creado_por uuid DEFAULT auth.uid() REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT cuestionario_areas_servicio_codigo_unique UNIQUE (organizacion_id, codigo),
  CONSTRAINT cuestionario_areas_servicio_nombre_unique UNIQUE (organizacion_id, nombre)
);
-- El SQL Editor ejecuta como postgres sin auth.uid(); las áreas iniciales no
-- tienen creador humano, pero las que agrega el líder sí toman su sesión.
ALTER TABLE public.cuestionario_areas_servicio
  ALTER COLUMN creado_por DROP NOT NULL;
CREATE INDEX IF NOT EXISTS cuestionario_areas_servicio_org_idx
  ON public.cuestionario_areas_servicio(organizacion_id, activo, orden);
ALTER TABLE public.cuestionario_areas_servicio ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.cuestionario_areas_servicio FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.cuestionario_areas_servicio TO authenticated;
DROP POLICY IF EXISTS cuestionario_areas_servicio_leer ON public.cuestionario_areas_servicio;
CREATE POLICY cuestionario_areas_servicio_leer ON public.cuestionario_areas_servicio
FOR SELECT TO authenticated USING (
  public.coral_es_miembro_activo(organizacion_id)
  OR public.coral_es_primer_lider_org(organizacion_id)
);
DROP POLICY IF EXISTS cuestionario_areas_servicio_lider ON public.cuestionario_areas_servicio;
CREATE POLICY cuestionario_areas_servicio_lider ON public.cuestionario_areas_servicio
FOR ALL TO authenticated
USING (public.coral_es_primer_lider_org(organizacion_id))
WITH CHECK (public.coral_es_primer_lider_org(organizacion_id));

-- Inicia cada Coral con áreas comunes editables; el líder puede desactivar o renombrar.
INSERT INTO public.cuestionario_areas_servicio(organizacion_id,codigo,nombre,descripcion,orden)
SELECT o.id, a.codigo, a.nombre, a.descripcion, a.orden
FROM public.organizaciones o
CROSS JOIN (VALUES
  ('ALB','Coro y música','Canto e instrumentos',10),
  ('EVA','Evangelismo','Invitar y compartir la fe',20),
  ('LOG','Logística','Organizar personas y actividades',30),
  ('ENS','Enseñanza y discipulado','Enseñar y acompañar',40),
  ('ADM','Multimedia y redes','Comunicación y tecnología',50),
  ('CUI','Cocina','Preparar alimentos y apoyar actividades',60)
) AS a(codigo,nombre,descripcion,orden)
ON CONFLICT (organizacion_id,codigo) DO NOTHING;

ALTER TABLE public.cuestionario_resultados
  DROP CONSTRAINT IF EXISTS cuestionario_resultados_afinidad_codigo_check;
ALTER TABLE public.cuestionario_asignaciones_manual
  DROP CONSTRAINT IF EXISTS cuestionario_asignaciones_manual_afinidad_codigo_check;
ALTER TABLE public.organizacion_cargos_directiva
  DROP CONSTRAINT IF EXISTS organizacion_cargos_directiva_afinidad_codigo_check;

-- Calcula afinidad para los códigos históricos globales y las áreas dinámicas del Coral.
CREATE OR REPLACE FUNCTION public.coral_calcular_afinidades_cuestionario(p_evaluacion_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_eval public.cuestionario_evaluaciones%ROWTYPE;
  v_org uuid;
  v_codigo text;
  v_nombre text;
  v_area record;
  v_total numeric;
  v_maximo numeric;
  v_dias_factor numeric;
  v_horas_factor numeric;
  v_madurez_factor numeric;
BEGIN
  SELECT e.* INTO v_eval FROM public.cuestionario_evaluaciones e
  WHERE e.id=p_evaluacion_id AND e.estado='completada';
  IF NOT FOUND THEN RETURN; END IF;
  v_org := v_eval.organizacion_id;

  SELECT COALESCE(0.80 + LEAST(sum((o.puntuaciones->>'__DIA')::numeric),4)*0.05,0.80)
    INTO v_dias_factor FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id=r.pregunta_id
    JOIN public.cuestionario_opciones o ON o.id=r.opcion_id
    WHERE r.evaluacion_id=p_evaluacion_id AND p.version_id=v_eval.version_id;
  SELECT COALESCE(max((o.puntuaciones->>'__DISPONIBILIDAD')::numeric),0.70)
    INTO v_horas_factor FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id=r.pregunta_id
    JOIN public.cuestionario_opciones o ON o.id=r.opcion_id
    WHERE r.evaluacion_id=p_evaluacion_id AND p.version_id=v_eval.version_id;
  SELECT COALESCE(avg((o.puntuaciones->>'__MADUREZ')::numeric),0.80)
    INTO v_madurez_factor FROM public.cuestionario_respuestas r
    JOIN public.cuestionario_preguntas p ON p.id=r.pregunta_id
    JOIN public.cuestionario_opciones o ON o.id=r.opcion_id
    WHERE r.evaluacion_id=p_evaluacion_id AND p.version_id=v_eval.version_id
      AND o.puntuaciones?'__MADUREZ';

  DELETE FROM public.cuestionario_resultados WHERE evaluacion_id=p_evaluacion_id;
  FOR v_area IN
    SELECT a.codigo,a.nombre FROM public.cuestionario_areas_servicio a
      WHERE a.organizacion_id=v_org
    UNION ALL
    SELECT x.codigo,x.nombre FROM (VALUES
      ('ALB','Coro y música'),('EVA','Evangelismo'),('LOG','Logística'),
      ('ENS','Enseñanza y discipulado'),('ADM','Multimedia y redes'),('CUI','Cocina')
    ) AS x(codigo,nombre) WHERE v_org IS NULL
      AND NOT EXISTS (SELECT 1 FROM public.cuestionario_areas_servicio a WHERE a.codigo=x.codigo)
  LOOP
    v_codigo := v_area.codigo;
    v_nombre := v_area.nombre;
    SELECT COALESCE(sum(COALESCE(NULLIF(o.puntuaciones->>v_codigo,'')::numeric,0)),0)
      INTO v_total FROM public.cuestionario_respuestas r
      JOIN public.cuestionario_preguntas p ON p.id=r.pregunta_id
      JOIN public.cuestionario_opciones o ON o.id=r.opcion_id
      WHERE r.evaluacion_id=p_evaluacion_id AND p.version_id=v_eval.version_id;
    SELECT COALESCE(sum(x.max_puntos),0) INTO v_maximo FROM (
      SELECT p.id, CASE WHEN p.tipo='seleccion_multiple'
        THEN sum(GREATEST(COALESCE(NULLIF(o.puntuaciones->>v_codigo,'')::numeric,0),0))
        ELSE max(GREATEST(COALESCE(NULLIF(o.puntuaciones->>v_codigo,'')::numeric,0),0))
        END AS max_puntos
      FROM public.cuestionario_preguntas p
      JOIN public.cuestionario_opciones o ON o.pregunta_id=p.id AND o.activa
      WHERE p.version_id=v_eval.version_id GROUP BY p.id,p.tipo
    ) x;
    INSERT INTO public.cuestionario_resultados
      (evaluacion_id,afinidad_codigo,puntuacion,nivel_confianza,explicacion)
    VALUES (p_evaluacion_id,v_codigo,
      CASE WHEN v_maximo>0 THEN round(LEAST(100,v_total/v_maximo*100*v_dias_factor*v_horas_factor*v_madurez_factor),2) ELSE 0 END,
      CASE WHEN v_maximo>0 AND v_total>=v_maximo*0.65 AND v_dias_factor*v_horas_factor>=0.75 AND v_madurez_factor>=0.85 THEN 'alta'
        WHEN v_maximo>0 AND v_total>=v_maximo*0.30 THEN 'media' ELSE 'baja' END,
      'Tus respuestas muestran afinidad con '||v_nombre||'. La puntuación considera las respuestas vinculadas a esta área y tu disponibilidad.'
    );
  END LOOP;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_calcular_afinidades_cuestionario(uuid) TO service_role;

-- Las asignaciones manuales deben apuntar a un resultado de esa evaluación.
CREATE OR REPLACE FUNCTION public.coral_asignar_afinidad(p_evaluacion_id uuid,p_afinidad_codigo text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_org uuid;
BEGIN
  SELECT e.organizacion_id INTO v_org FROM public.cuestionario_evaluaciones e
    WHERE e.id=p_evaluacion_id AND e.estado='completada';
  IF v_org IS NULL OR NOT public.coral_puede_gestionar_asignaciones(v_org) THEN
    RAISE EXCEPTION 'No tienes permiso para cambiar esta asignación.';
  END IF;
  IF p_afinidad_codigo IS NULL OR p_afinidad_codigo='' THEN
    DELETE FROM public.cuestionario_asignaciones_manual WHERE evaluacion_id=p_evaluacion_id;
    RETURN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.cuestionario_resultados r
    WHERE r.evaluacion_id=p_evaluacion_id AND r.afinidad_codigo=p_afinidad_codigo) THEN
    RAISE EXCEPTION 'El área no pertenece al resultado de esta evaluación.';
  END IF;
  INSERT INTO public.cuestionario_asignaciones_manual(evaluacion_id,afinidad_codigo,asignado_por,updated_at)
    VALUES(p_evaluacion_id,p_afinidad_codigo,(SELECT auth.uid()),now())
    ON CONFLICT(evaluacion_id) DO UPDATE SET afinidad_codigo=EXCLUDED.afinidad_codigo,
      asignado_por=EXCLUDED.asignado_por,updated_at=now();
END;
$$;
REVOKE ALL ON FUNCTION public.coral_asignar_afinidad(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_asignar_afinidad(uuid,text) TO authenticated;

DROP FUNCTION IF EXISTS public.coral_mis_afinidades();
CREATE FUNCTION public.coral_mis_afinidades()
RETURNS TABLE (
  organizacion_id uuid,
  organizacion_nombre text,
  afinidad_codigo text,
  afinidad_nombre text,
  puntuacion numeric,
  nivel_confianza text,
  explicacion text,
  afinidad_asignada text,
  es_asignada boolean
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH reciente AS (
    SELECT e.id,e.organizacion_id FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
    WHERE m.usuario_id=(SELECT auth.uid()) AND e.estado='completada'
    ORDER BY e.completada_en DESC NULLS LAST LIMIT 1
  ), principal AS (
    SELECT r.evaluacion_id,r.afinidad_codigo FROM public.cuestionario_resultados r
    JOIN reciente e ON e.id=r.evaluacion_id
    ORDER BY r.puntuacion DESC,r.afinidad_codigo LIMIT 1
  )
  SELECT e.organizacion_id,org.nombre::text,r.afinidad_codigo,
    COALESCE(a.nombre,CASE r.afinidad_codigo WHEN 'ALB' THEN 'Coro y música'
      WHEN 'EVA' THEN 'Evangelismo' WHEN 'LOG' THEN 'Logística'
      WHEN 'ENS' THEN 'Enseñanza y discipulado' WHEN 'ADM' THEN 'Multimedia y redes'
      WHEN 'CUI' THEN 'Cocina' ELSE 'Área de servicio' END),
    r.puntuacion,r.nivel_confianza,r.explicacion,
    COALESCE(manual.afinidad_codigo,p.afinidad_codigo),
    r.afinidad_codigo=COALESCE(manual.afinidad_codigo,p.afinidad_codigo)
  FROM reciente e JOIN public.organizaciones org ON org.id=e.organizacion_id
  JOIN public.cuestionario_resultados r ON r.evaluacion_id=e.id
  CROSS JOIN principal p
  LEFT JOIN public.cuestionario_areas_servicio a
    ON a.organizacion_id=e.organizacion_id AND a.codigo=r.afinidad_codigo
  LEFT JOIN public.cuestionario_asignaciones_manual manual ON manual.evaluacion_id=e.id
  ORDER BY r.puntuacion DESC,r.afinidad_codigo;
$$;
REVOKE ALL ON FUNCTION public.coral_mis_afinidades() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_mis_afinidades() TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
