BEGIN;

CREATE OR REPLACE FUNCTION public.coral_discipulado_puede_gestionar(
  p_organizacion_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.organizacion_miembros m
    JOIN public.organizacion_cargos_directiva c
      ON c.organizacion_id=m.organizacion_id
     AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de discipulado'
    WHERE m.organizacion_id=p_organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
      AND (
        c.asignado_miembro_id=m.id
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos a
          WHERE a.organizacion_id=c.organizacion_id AND a.cargo_id=c.id
            AND a.organizacion_miembro_id=m.id
        )
      )
  );
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_puede_gestionar(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_puede_gestionar(uuid) TO authenticated;

CREATE TABLE IF NOT EXISTS public.discipulado_materiales (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 3 AND 180),
  descripcion text NOT NULL DEFAULT '' CHECK (length(descripcion)<=3000),
  tipo text NOT NULL CHECK (tipo IN ('pdf','revista','audio','video')),
  enlace text NOT NULL CHECK (left(enlace,8)='https://' AND length(enlace)<=2000),
  orden integer NOT NULL DEFAULT 0,
  publicado boolean NOT NULL DEFAULT true,
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_en timestamptz NOT NULL DEFAULT now(),
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT discipulado_material_cargo_fk FOREIGN KEY (cargo_id,organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id,organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS discipulado_materiales_org_orden_idx
  ON public.discipulado_materiales(organizacion_id,orden,creado_en DESC);
ALTER TABLE public.discipulado_materiales ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_materiales FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_materiales TO authenticated;
DROP POLICY IF EXISTS discipulado_materiales_leer ON public.discipulado_materiales;
CREATE POLICY discipulado_materiales_leer ON public.discipulado_materiales
FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id)
  AND (publicado OR public.coral_discipulado_puede_gestionar(organizacion_id)));
DROP POLICY IF EXISTS discipulado_materiales_gestionar ON public.discipulado_materiales;
CREATE POLICY discipulado_materiales_gestionar ON public.discipulado_materiales
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));

CREATE TABLE IF NOT EXISTS public.discipulado_grupos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL,
  nombre text NOT NULL CHECK (length(btrim(nombre)) BETWEEN 3 AND 140),
  descripcion text NOT NULL DEFAULT '' CHECK (length(descripcion)<=3000),
  responsable_miembro_id uuid NOT NULL,
  estado text NOT NULL DEFAULT 'activo' CHECK (estado IN ('activo','pausado','finalizado')),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_en timestamptz NOT NULL DEFAULT now(),
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT discipulado_grupo_id_org_unique UNIQUE (id,organizacion_id),
  CONSTRAINT discipulado_grupo_cargo_fk FOREIGN KEY (cargo_id,organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id,organizacion_id) ON DELETE CASCADE,
  CONSTRAINT discipulado_grupo_responsable_fk FOREIGN KEY (responsable_miembro_id,organizacion_id)
    REFERENCES public.organizacion_miembros(id,organizacion_id) ON DELETE RESTRICT
);
CREATE INDEX IF NOT EXISTS discipulado_grupos_org_estado_idx
  ON public.discipulado_grupos(organizacion_id,estado,creado_en DESC);
ALTER TABLE public.discipulado_grupos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_grupos FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_grupos TO authenticated;
DROP POLICY IF EXISTS discipulado_grupos_leer ON public.discipulado_grupos;
CREATE POLICY discipulado_grupos_leer ON public.discipulado_grupos
FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS discipulado_grupos_gestionar ON public.discipulado_grupos;
CREATE POLICY discipulado_grupos_gestionar ON public.discipulado_grupos
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));

CREATE TABLE IF NOT EXISTS public.discipulado_grupo_miembros (
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  grupo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  rol text NOT NULL DEFAULT 'participante' CHECK (rol IN ('responsable','participante')),
  agregado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  agregado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (grupo_id,miembro_id),
  CONSTRAINT discipulado_grupo_miembro_grupo_fk FOREIGN KEY (grupo_id,organizacion_id)
    REFERENCES public.discipulado_grupos(id,organizacion_id) ON DELETE CASCADE,
  CONSTRAINT discipulado_grupo_miembro_persona_fk FOREIGN KEY (miembro_id,organizacion_id)
    REFERENCES public.organizacion_miembros(id,organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS discipulado_grupo_miembros_miembro_idx
  ON public.discipulado_grupo_miembros(organizacion_id,miembro_id);

CREATE OR REPLACE FUNCTION public.coral_discipulado_es_participante(
  p_organizacion_id uuid,
  p_grupo_id uuid
) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.discipulado_grupo_miembros gm
    JOIN public.organizacion_miembros m
      ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id
    WHERE gm.organizacion_id=p_organizacion_id AND gm.grupo_id=p_grupo_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_es_participante(uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_es_participante(uuid,uuid) TO authenticated;

ALTER TABLE public.discipulado_grupo_miembros ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_grupo_miembros FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_grupo_miembros TO authenticated;
DROP POLICY IF EXISTS discipulado_grupo_miembros_leer ON public.discipulado_grupo_miembros;
CREATE POLICY discipulado_grupo_miembros_leer ON public.discipulado_grupo_miembros
FOR SELECT TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id)
  OR public.coral_discipulado_es_participante(organizacion_id,grupo_id));
DROP POLICY IF EXISTS discipulado_grupo_miembros_gestionar ON public.discipulado_grupo_miembros;
CREATE POLICY discipulado_grupo_miembros_gestionar ON public.discipulado_grupo_miembros
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));
DROP POLICY IF EXISTS discipulado_grupo_unirse ON public.discipulado_grupo_miembros;
CREATE POLICY discipulado_grupo_unirse ON public.discipulado_grupo_miembros
FOR INSERT TO authenticated
WITH CHECK (
  rol='participante'
  AND EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=discipulado_grupo_miembros.miembro_id
      AND m.organizacion_id=discipulado_grupo_miembros.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
  AND EXISTS (
    SELECT 1 FROM public.discipulado_grupos g
    WHERE g.id=discipulado_grupo_miembros.grupo_id
      AND g.organizacion_id=discipulado_grupo_miembros.organizacion_id
      AND g.estado='activo'
  )
);
DROP POLICY IF EXISTS discipulado_grupo_salir ON public.discipulado_grupo_miembros;
CREATE POLICY discipulado_grupo_salir ON public.discipulado_grupo_miembros
FOR DELETE TO authenticated
USING (
  rol='participante'
  AND EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=discipulado_grupo_miembros.miembro_id
      AND m.organizacion_id=discipulado_grupo_miembros.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  )
);

CREATE OR REPLACE FUNCTION public.coral_discipulado_participantes_visibles(
  p_organizacion_id uuid
) RETURNS TABLE (grupo_id uuid,miembro_id uuid,nombre text,rol text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT gm.grupo_id,gm.miembro_id,
    COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro'),gm.rol
  FROM public.discipulado_grupo_miembros gm
  JOIN public.organizacion_miembros m
    ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id AND m.estado='activo'
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE gm.organizacion_id=p_organizacion_id
    AND public.coral_es_miembro_activo(p_organizacion_id)
  ORDER BY gm.grupo_id,pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_participantes_visibles(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_participantes_visibles(uuid) TO authenticated;

CREATE TABLE IF NOT EXISTS public.discipulado_sesiones (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  grupo_id uuid NOT NULL,
  tema text NOT NULL CHECK (length(btrim(tema)) BETWEEN 3 AND 180),
  descripcion text NOT NULL DEFAULT '' CHECK (length(descripcion)<=3000),
  empieza_en timestamptz NOT NULL,
  lugar text NOT NULL DEFAULT '' CHECK (length(lugar)<=300),
  responsable_miembro_id uuid NOT NULL,
  estado text NOT NULL DEFAULT 'programada' CHECK (estado IN ('programada','realizada','cancelada')),
  resultado text NOT NULL DEFAULT '' CHECK (length(resultado)<=3000),
  calendario_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  creado_en timestamptz NOT NULL DEFAULT now(),
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT discipulado_sesion_id_org_unique UNIQUE (id,organizacion_id),
  CONSTRAINT discipulado_sesion_evento_realizado_check CHECK (
    estado<>'realizada' OR length(btrim(resultado))>=3
  ),
  CONSTRAINT discipulado_sesion_grupo_org_fk FOREIGN KEY (grupo_id,organizacion_id)
    REFERENCES public.discipulado_grupos(id,organizacion_id) ON DELETE CASCADE,
  CONSTRAINT discipulado_sesion_responsable_fk FOREIGN KEY (responsable_miembro_id,organizacion_id)
    REFERENCES public.organizacion_miembros(id,organizacion_id) ON DELETE RESTRICT
);
CREATE INDEX IF NOT EXISTS discipulado_sesiones_grupo_fecha_idx
  ON public.discipulado_sesiones(grupo_id,empieza_en);
ALTER TABLE public.discipulado_sesiones ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_sesiones FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_sesiones TO authenticated;
DROP POLICY IF EXISTS discipulado_sesiones_leer ON public.discipulado_sesiones;
CREATE POLICY discipulado_sesiones_leer ON public.discipulado_sesiones
FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS discipulado_sesiones_gestionar ON public.discipulado_sesiones;
CREATE POLICY discipulado_sesiones_gestionar ON public.discipulado_sesiones
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));

CREATE TABLE IF NOT EXISTS public.discipulado_asistencias (
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  sesion_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  estado text NOT NULL CHECK (estado IN ('asistio','ausente','justificada')),
  observacion text NOT NULL DEFAULT '' CHECK (length(observacion)<=1000),
  registrado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (sesion_id,miembro_id),
  CONSTRAINT discipulado_asistencia_sesion_fk FOREIGN KEY (sesion_id,organizacion_id)
    REFERENCES public.discipulado_sesiones(id,organizacion_id) ON DELETE CASCADE,
  CONSTRAINT discipulado_asistencia_miembro_fk FOREIGN KEY (miembro_id,organizacion_id)
    REFERENCES public.organizacion_miembros(id,organizacion_id) ON DELETE CASCADE
);
ALTER TABLE public.discipulado_asistencias ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_asistencias FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_asistencias TO authenticated;
DROP POLICY IF EXISTS discipulado_asistencias_leer ON public.discipulado_asistencias;
CREATE POLICY discipulado_asistencias_leer ON public.discipulado_asistencias
FOR SELECT TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=discipulado_asistencias.miembro_id
      AND m.organizacion_id=discipulado_asistencias.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  ));
DROP POLICY IF EXISTS discipulado_asistencias_gestionar ON public.discipulado_asistencias;
CREATE POLICY discipulado_asistencias_gestionar ON public.discipulado_asistencias
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));

CREATE TABLE IF NOT EXISTS public.discipulado_avances (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  grupo_id uuid NOT NULL,
  miembro_id uuid NOT NULL,
  tema text NOT NULL CHECK (length(btrim(tema)) BETWEEN 2 AND 180),
  estado text NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente','en_curso','completado')),
  nota text NOT NULL DEFAULT '' CHECK (length(nota)<=2000),
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT discipulado_avance_unico UNIQUE (grupo_id,miembro_id,tema),
  CONSTRAINT discipulado_avance_grupo_fk FOREIGN KEY (grupo_id,organizacion_id)
    REFERENCES public.discipulado_grupos(id,organizacion_id) ON DELETE CASCADE,
  CONSTRAINT discipulado_avance_miembro_fk FOREIGN KEY (miembro_id,organizacion_id)
    REFERENCES public.organizacion_miembros(id,organizacion_id) ON DELETE CASCADE
);
ALTER TABLE public.discipulado_avances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.discipulado_avances FROM PUBLIC,anon,authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.discipulado_avances TO authenticated;
DROP POLICY IF EXISTS discipulado_avances_leer ON public.discipulado_avances;
CREATE POLICY discipulado_avances_leer ON public.discipulado_avances
FOR SELECT TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=discipulado_avances.miembro_id
      AND m.organizacion_id=discipulado_avances.organizacion_id
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  ));
DROP POLICY IF EXISTS discipulado_avances_gestionar ON public.discipulado_avances;
CREATE POLICY discipulado_avances_gestionar ON public.discipulado_avances
FOR ALL TO authenticated
USING (public.coral_discipulado_puede_gestionar(organizacion_id))
WITH CHECK (public.coral_discipulado_puede_gestionar(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_discipulado_lista_miembros(
  p_organizacion_id uuid
) RETURNS TABLE (miembro_id uuid,nombre text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT m.id,COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro')
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
    AND public.coral_discipulado_puede_gestionar(p_organizacion_id)
  ORDER BY COALESCE(pm.nombre_completo,'Miembro');
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_lista_miembros(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_lista_miembros(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_discipulado_sugerencias_afinidad(
  p_organizacion_id uuid
) RETURNS TABLE (miembro_id uuid,nombre text,puntuacion numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  WITH codigo AS (
    SELECT COALESCE(
      (SELECT c.afinidad_codigo FROM public.organizacion_cargos_directiva c
       WHERE c.organizacion_id=p_organizacion_id
         AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de discipulado'
         AND c.afinidad_codigo IS NOT NULL LIMIT 1),
      (SELECT a.codigo FROM public.cuestionario_areas_servicio a
       WHERE a.organizacion_id=p_organizacion_id AND a.activo
         AND translate(lower(btrim(a.nombre)),'áéíóúü','aeiouu')='discipulado' LIMIT 1),
      'ENS'
    ) AS valor
  ), recientes AS (
    SELECT DISTINCT ON (e.organizacion_miembro_id) e.id,e.organizacion_miembro_id
    FROM public.cuestionario_evaluaciones e
    JOIN public.organizacion_miembros m
      ON m.id=e.organizacion_miembro_id AND m.organizacion_id=e.organizacion_id
      AND m.estado='activo'
    WHERE e.organizacion_id=p_organizacion_id AND e.estado='completada'
    ORDER BY e.organizacion_miembro_id,e.completada_en DESC NULLS LAST,e.id DESC
  ), resultado AS (
    SELECT e.organizacion_miembro_id,r.puntuacion
    FROM recientes e
    CROSS JOIN codigo c
    JOIN public.cuestionario_resultados r
      ON r.evaluacion_id=e.id AND r.afinidad_codigo=c.valor
    WHERE r.puntuacion>0 AND r.puntuacion>=ALL (
      SELECT otro.puntuacion FROM public.cuestionario_resultados otro
      WHERE otro.evaluacion_id=e.id
    )
  )
  SELECT m.id,COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Miembro'),r.puntuacion
  FROM resultado r
  JOIN public.organizacion_miembros m
    ON m.id=r.organizacion_miembro_id AND m.organizacion_id=p_organizacion_id
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE public.coral_discipulado_puede_gestionar(p_organizacion_id)
  ORDER BY r.puntuacion DESC,pm.nombre_completo;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_sugerencias_afinidad(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_sugerencias_afinidad(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_discipulado_reflejar_calendario()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_nombre text;
  v_grupo text;
BEGIN
  SELECT g.nombre INTO v_grupo FROM public.discipulado_grupos g
  WHERE g.id=NEW.grupo_id AND g.organizacion_id=NEW.organizacion_id;
  SELECT COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Discipulado')
    INTO v_nombre
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE m.organizacion_id=NEW.organizacion_id AND m.usuario_id=NEW.creado_por;
  IF NEW.calendario_id IS NULL THEN
    INSERT INTO public.organizacion_calendario_actividades(
      organizacion_id,titulo,descripcion,lugar,area_responsable,empieza_en,termina_en,
      estado,resultado,creado_por,creado_por_nombre
    ) VALUES (
      NEW.organizacion_id,NEW.tema,
      left('Sesión del grupo de Discipulado: '||COALESCE(v_grupo,'Grupo'),5000),
      NEW.lugar,'Discipulado',NEW.empieza_en,NEW.empieza_en+interval '1 hour',
      CASE NEW.estado WHEN 'cancelada' THEN 'cancelada' WHEN 'realizada' THEN 'realizada' ELSE 'programada' END,
      NEW.resultado,NEW.creado_por,COALESCE(v_nombre,'Discipulado')
    ) RETURNING id INTO NEW.calendario_id;
    UPDATE public.discipulado_sesiones SET calendario_id=NEW.calendario_id WHERE id=NEW.id;
  ELSE
    UPDATE public.organizacion_calendario_actividades
    SET titulo=NEW.tema,
        descripcion=left('Sesión del grupo de Discipulado: '||COALESCE(v_grupo,'Grupo')||E'\n'||NEW.descripcion,5000),
        lugar=NEW.lugar,area_responsable='Discipulado',empieza_en=NEW.empieza_en,
        termina_en=NEW.empieza_en+interval '1 hour',
        estado=CASE NEW.estado WHEN 'cancelada' THEN 'cancelada' WHEN 'realizada' THEN 'realizada' ELSE 'programada' END,
        resultado=NEW.resultado,updated_at=now()
    WHERE id=NEW.calendario_id;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_reflejar_calendario() FROM PUBLIC;
DROP TRIGGER IF EXISTS discipulado_sesion_reflejar_calendario ON public.discipulado_sesiones;
CREATE TRIGGER discipulado_sesion_reflejar_calendario
AFTER INSERT OR UPDATE OF tema,descripcion,empieza_en,lugar,estado,resultado
ON public.discipulado_sesiones FOR EACH ROW
EXECUTE FUNCTION public.coral_discipulado_reflejar_calendario();

CREATE OR REPLACE FUNCTION public.coral_discipulado_quitar_calendario()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF OLD.calendario_id IS NOT NULL THEN
    DELETE FROM public.organizacion_calendario_actividades
    WHERE id=OLD.calendario_id AND organizacion_id=OLD.organizacion_id;
  END IF;
  RETURN OLD;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_quitar_calendario() FROM PUBLIC;
DROP TRIGGER IF EXISTS discipulado_sesion_quitar_calendario ON public.discipulado_sesiones;
CREATE TRIGGER discipulado_sesion_quitar_calendario
AFTER DELETE ON public.discipulado_sesiones FOR EACH ROW
EXECUTE FUNCTION public.coral_discipulado_quitar_calendario();

CREATE OR REPLACE FUNCTION public.coral_discipulado_notificar_material()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP='INSERT' THEN
    IF NOT NEW.publicado THEN RETURN NEW; END IF;
  ELSIF NOT NEW.publicado OR OLD.publicado IS NOT DISTINCT FROM NEW.publicado THEN
    RETURN NEW;
  END IF;
  IF NEW.publicado THEN
    INSERT INTO public.coral_notificaciones(
      organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
    )
    SELECT NEW.organizacion_id,m.usuario_id,'mensaje_organizacion','Nuevo material de Discipulado',
      left(NEW.titulo||CASE WHEN NEW.descripcion<>'' THEN ': '||NEW.descripcion ELSE '' END,2000),
      '/organizacion/'||NEW.organizacion_id::text||'/discipulado',NEW.id
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
    ON CONFLICT (usuario_id,tipo,referencia_id) DO UPDATE SET
      titulo=EXCLUDED.titulo,mensaje=EXCLUDED.mensaje,ruta=EXCLUDED.ruta,
      creada_en=now(),leida_en=NULL,push_enviado_en=NULL;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_notificar_material() FROM PUBLIC;
DROP TRIGGER IF EXISTS discipulado_material_notificar_miembros ON public.discipulado_materiales;
CREATE TRIGGER discipulado_material_notificar_miembros
AFTER INSERT OR UPDATE OF publicado ON public.discipulado_materiales
FOR EACH ROW EXECUTE FUNCTION public.coral_discipulado_notificar_material();

CREATE OR REPLACE FUNCTION public.coral_discipulado_crear_grupos_automaticos(
  p_organizacion_id uuid,
  p_prefijo text,
  p_tamano_grupo integer,
  p_solo_afinidad boolean DEFAULT true
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_responsable uuid;
  v_cargo_id uuid;
  v_miembros uuid[];
  v_grupo_id uuid;
  v_inicio integer := 1;
  v_numero integer;
  v_capacidad integer;
  v_cantidad_actual integer;
  v_cantidad_base integer;
  v_grupos_extra integer;
  v_cantidad_grupos integer;
  v_total_grupos integer := 0;
  v_org_grupo_numero integer;
BEGIN
  IF NOT public.coral_discipulado_puede_gestionar(p_organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo de Discipulado puede formar grupos.';
  END IF;
  IF p_tamano_grupo < 2 OR p_tamano_grupo > 20 THEN
    RAISE EXCEPTION 'El tamaño del grupo debe estar entre 2 y 20 personas.';
  END IF;
  v_capacidad:=p_tamano_grupo-1;
  IF length(btrim(COALESCE(p_prefijo,''))) < 2 OR length(btrim(p_prefijo)) > 100 THEN
    RAISE EXCEPTION 'Escribe un nombre base de entre 2 y 100 caracteres.';
  END IF;

  SELECT m.id INTO v_responsable
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=p_organizacion_id
    AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo';
  SELECT c.id INTO v_cargo_id
  FROM public.organizacion_cargos_directiva c
  WHERE c.organizacion_id=p_organizacion_id
    AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de discipulado'
  ORDER BY c.created_at,c.id LIMIT 1;
  IF v_responsable IS NULL OR v_cargo_id IS NULL THEN
    RAISE EXCEPTION 'No se encontró la membresía o el cargo de Discipulado.';
  END IF;

  SELECT COALESCE(array_agg(m.id ORDER BY random()),'{}'::uuid[])
  INTO v_miembros
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
    AND m.id<>v_responsable
    AND NOT EXISTS (
      SELECT 1
      FROM public.discipulado_grupo_miembros gm
      JOIN public.discipulado_grupos g
        ON g.id=gm.grupo_id AND g.organizacion_id=gm.organizacion_id
      WHERE gm.organizacion_id=p_organizacion_id AND gm.miembro_id=m.id
        AND g.estado='activo'
    )
    AND (
      NOT COALESCE(p_solo_afinidad,true)
      OR EXISTS (
        SELECT 1 FROM public.coral_discipulado_sugerencias_afinidad(p_organizacion_id) s
        WHERE s.miembro_id=m.id
      )
    );
  IF cardinality(v_miembros)=0 THEN
    RAISE EXCEPTION 'No hay miembros disponibles para formar grupos con ese criterio.';
  END IF;
  v_cantidad_grupos:=ceil(cardinality(v_miembros)::numeric/v_capacidad)::integer;
  v_cantidad_base:=cardinality(v_miembros)/v_cantidad_grupos;
  v_grupos_extra:=cardinality(v_miembros)%v_cantidad_grupos;

  SELECT count(*)::integer INTO v_org_grupo_numero
  FROM public.discipulado_grupos g WHERE g.organizacion_id=p_organizacion_id;
  WHILE v_inicio <= cardinality(v_miembros) LOOP
    v_cantidad_actual:=v_cantidad_base+CASE WHEN v_total_grupos<v_grupos_extra THEN 1 ELSE 0 END;
    v_numero:=v_org_grupo_numero+v_total_grupos+1;
    INSERT INTO public.discipulado_grupos(
      organizacion_id,cargo_id,nombre,descripcion,responsable_miembro_id,creado_por
    ) VALUES (
      p_organizacion_id,v_cargo_id,btrim(p_prefijo)||' '||v_numero,
      CASE WHEN COALESCE(p_solo_afinidad,true)
        THEN 'Formado automáticamente con miembros cuya afinidad principal es Discipulado.'
        ELSE 'Formado automáticamente con miembros activos disponibles de la organización.'
      END,
      v_responsable,(SELECT auth.uid())
    ) RETURNING id INTO v_grupo_id;
    INSERT INTO public.discipulado_grupo_miembros(
      organizacion_id,grupo_id,miembro_id,rol,agregado_por
    ) VALUES (
      p_organizacion_id,v_grupo_id,v_responsable,'responsable',(SELECT auth.uid())
    );
    INSERT INTO public.discipulado_grupo_miembros(
      organizacion_id,grupo_id,miembro_id,rol,agregado_por
    )
    SELECT p_organizacion_id,v_grupo_id,miembro_id,'participante',(SELECT auth.uid())
    FROM unnest(v_miembros[v_inicio:v_inicio+v_cantidad_actual-1]) AS miembros(miembro_id);
    v_inicio:=v_inicio+v_cantidad_actual;
    v_total_grupos:=v_total_grupos+1;
  END LOOP;
  RETURN v_total_grupos;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_crear_grupos_automaticos(uuid,text,integer,boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_crear_grupos_automaticos(uuid,text,integer,boolean) TO authenticated;

NOTIFY pgrst,'reload schema';
COMMIT;
