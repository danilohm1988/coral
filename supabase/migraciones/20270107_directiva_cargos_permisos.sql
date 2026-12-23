-- Cargos personalizados de directiva, permisos por módulo y asignación por afinidad.
-- Asegura que exista la tabla de avisos antes de actualizar sus políticas.
CREATE TABLE IF NOT EXISTS public.coro_avisos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  titulo text NOT NULL CHECK (length(btrim(titulo)) BETWEEN 2 AND 120),
  mensaje text NOT NULL CHECK (length(btrim(mensaje)) BETWEEN 2 AND 2000),
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS coro_avisos_organizacion_fecha_idx
  ON public.coro_avisos (organizacion_id, created_at DESC);
ALTER TABLE public.coro_avisos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coro_avisos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.coro_avisos TO authenticated;

CREATE TABLE IF NOT EXISTS public.organizacion_cargos_directiva (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  nombre text NOT NULL CHECK (length(btrim(nombre)) BETWEEN 2 AND 100),
  tareas text NOT NULL DEFAULT '' CHECK (length(tareas) <= 2000),
  afinidad_codigo text CHECK (afinidad_codigo IN ('ALB','EVA','LOG','ENS','ADM','CUI')),
  permisos text[] NOT NULL DEFAULT '{}'::text[],
  asignado_miembro_id uuid,
  equipo_apoyo_automatico boolean NOT NULL DEFAULT false,
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_cargos_directiva_id_org_key UNIQUE (id, organizacion_id),
  CONSTRAINT organizacion_cargos_directiva_permisos_check CHECK (
    permisos <@ ARRAY['miembros','invitaciones','asignaciones','coro','tesoreria']::text[]
  ),
  CONSTRAINT organizacion_cargos_directiva_miembro_fk
    FOREIGN KEY (asignado_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id)
    ON DELETE SET NULL (asignado_miembro_id)
);

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.organizacion_cargos_directiva'::regclass
      AND conname='organizacion_cargos_directiva_id_org_key') THEN
    ALTER TABLE public.organizacion_cargos_directiva
      ADD CONSTRAINT organizacion_cargos_directiva_id_org_key UNIQUE (id, organizacion_id);
  END IF;
END $$;
ALTER TABLE public.organizacion_cargos_directiva
  ADD COLUMN IF NOT EXISTS equipo_apoyo_automatico boolean NOT NULL DEFAULT false;

-- El mismo cargo puede tener más de un puesto (por ejemplo, dos tesoreros).
DROP INDEX IF EXISTS public.organizacion_cargos_directiva_nombre_idx;
CREATE INDEX IF NOT EXISTS organizacion_cargos_directiva_nombre_idx
  ON public.organizacion_cargos_directiva (organizacion_id, lower(nombre));
CREATE INDEX IF NOT EXISTS organizacion_cargos_directiva_afinidad_idx
  ON public.organizacion_cargos_directiva (organizacion_id, afinidad_codigo)
  WHERE asignado_miembro_id IS NULL AND afinidad_codigo IS NOT NULL;

CREATE TABLE IF NOT EXISTS public.organizacion_cargo_apoyos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  cargo_id uuid NOT NULL REFERENCES public.organizacion_cargos_directiva(id) ON DELETE CASCADE,
  organizacion_miembro_id uuid NOT NULL,
  permisos text[] NOT NULL DEFAULT '{}'::text[],
  creado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizacion_cargo_apoyos_unique UNIQUE (cargo_id, organizacion_miembro_id),
  CONSTRAINT organizacion_cargo_apoyos_permisos_check CHECK (
    permisos <@ ARRAY['miembros','invitaciones','asignaciones','coro','tesoreria']::text[]
  ),
  CONSTRAINT organizacion_cargo_apoyos_cargo_fk FOREIGN KEY (cargo_id, organizacion_id)
    REFERENCES public.organizacion_cargos_directiva(id, organizacion_id) ON DELETE CASCADE,
  CONSTRAINT organizacion_cargo_apoyos_miembro_fk FOREIGN KEY (organizacion_miembro_id, organizacion_id)
    REFERENCES public.organizacion_miembros(id, organizacion_id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS organizacion_cargo_apoyos_miembro_idx
  ON public.organizacion_cargo_apoyos(organizacion_id, organizacion_miembro_id);
ALTER TABLE public.organizacion_cargo_apoyos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_cargo_apoyos FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.organizacion_cargo_apoyos TO authenticated;
DROP POLICY IF EXISTS organizacion_cargo_apoyos_leer ON public.organizacion_cargo_apoyos;
CREATE POLICY organizacion_cargo_apoyos_leer ON public.organizacion_cargo_apoyos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS organizacion_cargo_apoyos_gestionar ON public.organizacion_cargo_apoyos;
CREATE POLICY organizacion_cargo_apoyos_gestionar ON public.organizacion_cargo_apoyos FOR ALL TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (public.coral_puede_gestionar_asignaciones(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_directiva_validar_miembro_activo()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF NEW.asignado_miembro_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=NEW.asignado_miembro_id AND m.organizacion_id=NEW.organizacion_id AND m.estado='activo'
  ) THEN
    RAISE EXCEPTION 'Solo puedes asignar cargos a miembros activos de esta organización.';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_directiva_validar_miembro_activo ON public.organizacion_cargos_directiva;
CREATE TRIGGER coral_directiva_validar_miembro_activo
BEFORE INSERT OR UPDATE OF asignado_miembro_id, organizacion_id ON public.organizacion_cargos_directiva
FOR EACH ROW EXECUTE FUNCTION public.coral_directiva_validar_miembro_activo();

ALTER TABLE public.organizacion_cargos_directiva ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_cargos_directiva FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.organizacion_cargos_directiva TO authenticated;

DROP POLICY IF EXISTS organizacion_cargos_directiva_leer ON public.organizacion_cargos_directiva;
CREATE POLICY organizacion_cargos_directiva_leer ON public.organizacion_cargos_directiva
FOR SELECT TO authenticated USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS organizacion_cargos_directiva_gestionar ON public.organizacion_cargos_directiva;
CREATE POLICY organizacion_cargos_directiva_gestionar ON public.organizacion_cargos_directiva
FOR ALL TO authenticated
USING (public.coral_puede_gestionar_asignaciones(organizacion_id))
WITH CHECK (public.coral_puede_gestionar_asignaciones(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_modulo(
  p_organizacion_id uuid, p_modulo text
) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_gestion_general boolean := false;
BEGIN
  IF to_regclass('public.organizacion_miembro_roles') IS NOT NULL
     AND to_regclass('public.organizacion_roles') IS NOT NULL THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        JOIN public.organizacion_miembro_roles mr ON mr.organizacion_miembro_id=m.id AND mr.organizacion_id=m.organizacion_id
        JOIN public.organizacion_roles r ON r.id=mr.rol_id
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND r.codigo IN ('propietario','administrador','lider')
      )
    $consulta$ INTO v_gestion_general USING p_organizacion_id, (SELECT auth.uid());
  ELSIF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
      AND table_name='organizacion_miembros' AND column_name='rol') THEN
    EXECUTE $consulta$
      SELECT EXISTS (SELECT 1 FROM public.organizacion_miembros m
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND m.rol IN ('propietario','administrador','lider'))
    $consulta$ INTO v_gestion_general USING p_organizacion_id, (SELECT auth.uid());
  END IF;
  IF v_gestion_general THEN RETURN true; END IF;
  RETURN EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id AND m.usuario_id=(SELECT auth.uid())
      AND m.estado='activo' AND p_modulo=ANY(c.permisos)
  );
END;
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_modulo(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_modulo(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_asignaciones(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_puede_gestionar_modulo(p_organizacion_id, 'asignaciones');
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_asignaciones(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_asignaciones(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_es_lider_org(p_organizacion_id uuid)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_resultado boolean := false;
BEGIN
  IF to_regclass('public.organizacion_miembro_roles') IS NOT NULL
     AND to_regclass('public.organizacion_roles') IS NOT NULL THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        JOIN public.organizacion_miembro_roles mr ON mr.organizacion_miembro_id=m.id AND mr.organizacion_id=m.organizacion_id
        JOIN public.organizacion_roles r ON r.id=mr.rol_id
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND r.codigo IN ('propietario','administrador','lider')
      )
    $consulta$ INTO v_resultado USING p_organizacion_id, (SELECT auth.uid());
  ELSIF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public'
      AND table_name='organizacion_miembros' AND column_name='rol') THEN
    EXECUTE $consulta$
      SELECT EXISTS (SELECT 1 FROM public.organizacion_miembros m
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND m.rol IN ('propietario','administrador','lider'))
    $consulta$ INTO v_resultado USING p_organizacion_id, (SELECT auth.uid());
  END IF;
  RETURN v_resultado;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_es_lider_org(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_es_lider_org(uuid) TO authenticated;
DROP POLICY IF EXISTS organizacion_cargos_directiva_gestionar ON public.organizacion_cargos_directiva;
CREATE POLICY organizacion_cargos_directiva_gestionar ON public.organizacion_cargos_directiva
FOR ALL TO authenticated USING (public.coral_es_lider_org(organizacion_id))
WITH CHECK (public.coral_es_lider_org(organizacion_id));
DROP POLICY IF EXISTS organizacion_cargo_apoyos_gestionar ON public.organizacion_cargo_apoyos;
CREATE POLICY organizacion_cargo_apoyos_gestionar ON public.organizacion_cargo_apoyos FOR ALL TO authenticated
USING (public.coral_es_lider_org(organizacion_id)) WITH CHECK (public.coral_es_lider_org(organizacion_id));

ALTER TABLE public.organizacion_cargos_directiva DROP CONSTRAINT IF EXISTS organizacion_cargos_directiva_permisos_check;
ALTER TABLE public.organizacion_cargos_directiva ADD CONSTRAINT organizacion_cargos_directiva_permisos_check
  CHECK (permisos <@ ARRAY['miembros','invitaciones','asignaciones','coro','tesoreria']::text[]);
ALTER TABLE public.organizacion_cargo_apoyos DROP CONSTRAINT IF EXISTS organizacion_cargo_apoyos_permisos_check;
ALTER TABLE public.organizacion_cargo_apoyos ADD CONSTRAINT organizacion_cargo_apoyos_permisos_check
  CHECK (permisos <@ ARRAY['miembros','invitaciones','asignaciones','coro','tesoreria']::text[]);
UPDATE public.organizacion_cargos_directiva
SET permisos=ARRAY(SELECT DISTINCT unnest(permisos || ARRAY['tesoreria']::text[]))
WHERE lower(btrim(nombre)) LIKE 'tesorero%' OR lower(btrim(nombre)) LIKE 'tesorera%';
UPDATE public.organizacion_cargos_directiva
SET permisos=ARRAY['tesoreria']::text[]
WHERE lower(btrim(nombre)) NOT LIKE 'tesorero%' AND lower(btrim(nombre)) NOT LIKE 'tesorera%';
UPDATE public.organizacion_cargo_apoyos SET permisos='{}'::text[];

-- Libro de caja: los líderes pueden consultar; solo el cargo Tesorería edita.
CREATE TABLE IF NOT EXISTS public.tesoreria_movimientos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  tipo text NOT NULL CHECK (tipo IN ('ingreso','gasto')),
  categoria text NOT NULL CHECK (length(btrim(categoria)) BETWEEN 2 AND 100),
  descripcion text NOT NULL CHECK (length(btrim(descripcion)) BETWEEN 2 AND 1000),
  monto numeric(14,2) NOT NULL CHECK (monto > 0),
  fecha date NOT NULL DEFAULT current_date,
  referencia text CHECK (referencia IS NULL OR length(referencia) <= 200),
  registrado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  actualizado_por uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tesoreria_movimientos_org_fecha_idx
  ON public.tesoreria_movimientos(organizacion_id, fecha DESC, created_at DESC);

CREATE TABLE IF NOT EXISTS public.tesoreria_movimientos_auditoria (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  movimiento_id uuid NOT NULL,
  accion text NOT NULL CHECK (accion IN ('insertar','actualizar','eliminar')),
  antes jsonb,
  despues jsonb,
  actor_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ocurrido_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS tesoreria_auditoria_org_fecha_idx
  ON public.tesoreria_movimientos_auditoria(organizacion_id, ocurrido_en DESC);

ALTER TABLE public.tesoreria_movimientos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tesoreria_movimientos_auditoria ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tesoreria_movimientos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.tesoreria_movimientos_auditoria FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tesoreria_movimientos TO authenticated;
GRANT SELECT ON public.tesoreria_movimientos_auditoria TO authenticated;
REVOKE INSERT, UPDATE ON public.tesoreria_movimientos FROM authenticated;
GRANT INSERT (organizacion_id,tipo,categoria,descripcion,monto,fecha,referencia,registrado_por,actualizado_por,updated_at)
  ON public.tesoreria_movimientos TO authenticated;
GRANT UPDATE (tipo,categoria,descripcion,monto,fecha,referencia,actualizado_por,updated_at)
  ON public.tesoreria_movimientos TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_tesoreria(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
      AND 'tesoreria'=ANY(c.permisos)
  ) OR EXISTS (
    SELECT 1 FROM public.organizacion_cargo_apoyos a
    JOIN public.organizacion_miembros m ON m.id=a.organizacion_miembro_id AND m.organizacion_id=a.organizacion_id
    WHERE a.organizacion_id=p_organizacion_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
      AND 'tesoreria'=ANY(a.permisos)
  );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_tesoreria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_tesoreria(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_ver_tesoreria(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.coral_es_lider_org(p_organizacion_id)
    OR public.coral_puede_gestionar_tesoreria(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_ver_tesoreria(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_ver_tesoreria(uuid) TO authenticated;

DROP POLICY IF EXISTS tesoreria_movimientos_leer ON public.tesoreria_movimientos;
CREATE POLICY tesoreria_movimientos_leer ON public.tesoreria_movimientos FOR SELECT TO authenticated
USING (public.coral_puede_ver_tesoreria(organizacion_id));
DROP POLICY IF EXISTS tesoreria_movimientos_insertar ON public.tesoreria_movimientos;
CREATE POLICY tesoreria_movimientos_insertar ON public.tesoreria_movimientos FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_tesoreria(organizacion_id) AND registrado_por=(SELECT auth.uid()) AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS tesoreria_movimientos_actualizar ON public.tesoreria_movimientos;
CREATE POLICY tesoreria_movimientos_actualizar ON public.tesoreria_movimientos FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_tesoreria(organizacion_id))
WITH CHECK (public.coral_puede_gestionar_tesoreria(organizacion_id) AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS tesoreria_movimientos_eliminar ON public.tesoreria_movimientos;
CREATE POLICY tesoreria_movimientos_eliminar ON public.tesoreria_movimientos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_tesoreria(organizacion_id));
DROP POLICY IF EXISTS tesoreria_auditoria_leer ON public.tesoreria_movimientos_auditoria;
CREATE POLICY tesoreria_auditoria_leer ON public.tesoreria_movimientos_auditoria FOR SELECT TO authenticated
USING (public.coral_puede_ver_tesoreria(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_tesoreria_auditar()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP='INSERT' THEN
    INSERT INTO public.tesoreria_movimientos_auditoria(organizacion_id,movimiento_id,accion,despues,actor_id)
    VALUES (NEW.organizacion_id,NEW.id,'insertar',to_jsonb(NEW),(SELECT auth.uid()));
    RETURN NEW;
  ELSIF TG_OP='UPDATE' THEN
    INSERT INTO public.tesoreria_movimientos_auditoria(organizacion_id,movimiento_id,accion,antes,despues,actor_id)
    VALUES (NEW.organizacion_id,NEW.id,'actualizar',to_jsonb(OLD),to_jsonb(NEW),(SELECT auth.uid()));
    RETURN NEW;
  ELSE
    INSERT INTO public.tesoreria_movimientos_auditoria(organizacion_id,movimiento_id,accion,antes,actor_id)
    VALUES (OLD.organizacion_id,OLD.id,'eliminar',to_jsonb(OLD),(SELECT auth.uid()));
    RETURN OLD;
  END IF;
END;
$$;
DROP TRIGGER IF EXISTS coral_tesoreria_auditar ON public.tesoreria_movimientos;
CREATE TRIGGER coral_tesoreria_auditar AFTER INSERT OR UPDATE OR DELETE ON public.tesoreria_movimientos
FOR EACH ROW EXECUTE FUNCTION public.coral_tesoreria_auditar();

CREATE OR REPLACE FUNCTION public.coral_actualizar_apoyos_automaticos(p_organizacion_id uuid)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_cargo record; v_cambios integer := 0; v_filas integer := 0;
BEGIN
  FOR v_cargo IN SELECT c.id,c.afinidad_codigo,c.asignado_miembro_id
    FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=p_organizacion_id AND c.equipo_apoyo_automatico AND c.afinidad_codigo IS NOT NULL
  LOOP
    DELETE FROM public.organizacion_cargo_apoyos a
    WHERE a.cargo_id=v_cargo.id AND NOT EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      JOIN LATERAL (
        SELECT e.id FROM public.cuestionario_evaluaciones e
        WHERE e.organizacion_miembro_id=m.id AND e.organizacion_id=m.organizacion_id AND e.estado='completada'
        ORDER BY e.completada_en DESC NULLS LAST LIMIT 1
      ) evaluacion ON true
      JOIN public.cuestionario_resultados r ON r.evaluacion_id=evaluacion.id AND r.afinidad_codigo=v_cargo.afinidad_codigo AND r.puntuacion>0
      WHERE m.id=a.organizacion_miembro_id AND m.estado='activo'
        AND (SELECT count(*) FROM public.cuestionario_resultados rr WHERE rr.evaluacion_id=evaluacion.id AND rr.puntuacion>r.puntuacion)=0
        AND (v_cargo.asignado_miembro_id IS NULL OR m.id<>v_cargo.asignado_miembro_id)
    );
    INSERT INTO public.organizacion_cargo_apoyos(organizacion_id,cargo_id,organizacion_miembro_id,permisos,creado_por)
    SELECT p_organizacion_id,v_cargo.id,m.id,'{}'::text[],
      COALESCE((SELECT c.creado_por FROM public.organizacion_cargos_directiva c WHERE c.id=v_cargo.id),(SELECT auth.uid()))
    FROM public.organizacion_miembros m
    JOIN LATERAL (
      SELECT e.id FROM public.cuestionario_evaluaciones e
      WHERE e.organizacion_miembro_id=m.id AND e.organizacion_id=m.organizacion_id AND e.estado='completada'
      ORDER BY e.completada_en DESC NULLS LAST LIMIT 1
    ) evaluacion ON true
    JOIN public.cuestionario_resultados r ON r.evaluacion_id=evaluacion.id AND r.afinidad_codigo=v_cargo.afinidad_codigo AND r.puntuacion>0
    WHERE m.organizacion_id=p_organizacion_id AND m.estado='activo'
      AND (SELECT count(*) FROM public.cuestionario_resultados rr WHERE rr.evaluacion_id=evaluacion.id AND rr.puntuacion>r.puntuacion)=0
      AND (v_cargo.asignado_miembro_id IS NULL OR m.id<>v_cargo.asignado_miembro_id)
    ON CONFLICT (cargo_id,organizacion_miembro_id) DO NOTHING;
    GET DIAGNOSTICS v_filas = ROW_COUNT;
    v_cambios := v_cambios + v_filas;
  END LOOP;
  RETURN v_cambios;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_actualizar_apoyos_automaticos(uuid) FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.coral_directiva_vacante_insertada()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM public.coral_actualizar_apoyos_automaticos(NEW.organizacion_id);
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_directiva_autocompletar_cargo ON public.organizacion_cargos_directiva;
CREATE TRIGGER coral_directiva_autocompletar_cargo
AFTER INSERT OR UPDATE OF afinidad_codigo,equipo_apoyo_automatico,asignado_miembro_id ON public.organizacion_cargos_directiva
FOR EACH ROW WHEN (NEW.equipo_apoyo_automatico AND NEW.afinidad_codigo IS NOT NULL)
EXECUTE FUNCTION public.coral_directiva_vacante_insertada();
DROP FUNCTION IF EXISTS public.coral_asignar_vacantes_directiva(uuid);

CREATE OR REPLACE FUNCTION public.coral_directiva_cargo_eliminado()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM public.coral_actualizar_apoyos_automaticos(OLD.organizacion_id);
  RETURN OLD;
END;
$$;
DROP TRIGGER IF EXISTS coral_directiva_rellenar_al_eliminar ON public.organizacion_cargos_directiva;
CREATE TRIGGER coral_directiva_rellenar_al_eliminar
AFTER DELETE ON public.organizacion_cargos_directiva
FOR EACH ROW EXECUTE FUNCTION public.coral_directiva_cargo_eliminado();

CREATE OR REPLACE FUNCTION public.coral_directiva_cuestionario_completado()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_organizacion_id uuid;
BEGIN
  SELECT e.organizacion_id INTO v_organizacion_id
  FROM public.cuestionario_evaluaciones e WHERE e.id = NEW.evaluacion_id;
  IF v_organizacion_id IS NOT NULL THEN
    PERFORM public.coral_actualizar_apoyos_automaticos(v_organizacion_id);
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_directiva_auto_asignar_al_cuestionario ON public.cuestionario_resultados;
CREATE CONSTRAINT TRIGGER coral_directiva_auto_asignar_al_cuestionario
AFTER INSERT OR UPDATE ON public.cuestionario_resultados
DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION public.coral_directiva_cuestionario_completado();

CREATE OR REPLACE FUNCTION public.coral_directiva_miembro_activado()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.estado='activo' THEN
    PERFORM public.coral_actualizar_apoyos_automaticos(NEW.organizacion_id);
  ELSE
    DELETE FROM public.organizacion_cargo_apoyos
    WHERE organizacion_id=NEW.organizacion_id AND organizacion_miembro_id=NEW.id;
    UPDATE public.organizacion_cargos_directiva
    SET asignado_miembro_id=NULL, updated_at=now()
    WHERE organizacion_id=NEW.organizacion_id AND asignado_miembro_id=NEW.id;
    PERFORM public.coral_actualizar_apoyos_automaticos(NEW.organizacion_id);
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS coral_directiva_auto_asignar_al_activar ON public.organizacion_miembros;
CREATE TRIGGER coral_directiva_auto_asignar_al_activar
AFTER INSERT OR UPDATE OF estado ON public.organizacion_miembros
FOR EACH ROW WHEN (NEW.estado IN ('activo','suspendido','retirado'))
EXECUTE FUNCTION public.coral_directiva_miembro_activado();

-- La plantilla anterior usaba cargos sin numerar y podía asignar titulares por afinidad.
WITH puestos AS (
  SELECT id, lower(btrim(nombre)) AS puesto,
    row_number() OVER (PARTITION BY lower(btrim(nombre)) ORDER BY created_at,id) AS numero
  FROM public.organizacion_cargos_directiva
  WHERE lower(btrim(nombre)) IN ('tesorero','tesorera','secretaria','secretario')
)
UPDATE public.organizacion_cargos_directiva c
SET nombre=CASE WHEN puestos.puesto LIKE 'tesorer%' THEN 'Tesorero ' ELSE 'Secretaria ' END || puestos.numero::text,
    afinidad_codigo=NULL, equipo_apoyo_automatico=false, asignado_miembro_id=NULL,
    permisos=CASE WHEN puestos.puesto LIKE 'tesorer%' THEN ARRAY['tesoreria']::text[] ELSE '{}'::text[] END
FROM puestos WHERE c.id=puestos.id;

UPDATE public.organizacion_cargos_directiva
SET afinidad_codigo=NULL, equipo_apoyo_automatico=false,
    permisos=CASE WHEN lower(btrim(nombre)) LIKE 'tesorero%' OR lower(btrim(nombre)) LIKE 'tesorera%'
      THEN ARRAY['tesoreria']::text[] ELSE '{}'::text[] END
WHERE lower(btrim(nombre)) LIKE 'tesorero%' OR lower(btrim(nombre)) LIKE 'tesorera%'
   OR lower(btrim(nombre)) LIKE 'secretaria%' OR lower(btrim(nombre)) LIKE 'secretario%'
   OR lower(btrim(nombre)) IN ('segundo líder','tercer líder','segundo lider','tercer lider');

UPDATE public.organizacion_cargos_directiva
SET equipo_apoyo_automatico=(afinidad_codigo IS NOT NULL),
    permisos='{}'::text[]
WHERE lower(btrim(nombre)) LIKE 'encargado de%' AND NOT equipo_apoyo_automatico;

DO $$ DECLARE v_org uuid; BEGIN
  FOR v_org IN SELECT DISTINCT organizacion_id FROM public.organizacion_cargos_directiva LOOP
    PERFORM public.coral_actualizar_apoyos_automaticos(v_org);
  END LOOP;
END $$;

DROP POLICY IF EXISTS coral_perfil_lider_leer ON public.perfiles_miembros;
CREATE POLICY coral_perfil_lider_leer ON public.perfiles_miembros FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.organizacion_miembros m
  WHERE m.usuario_id = perfiles_miembros.usuario_id AND m.estado = 'activo'
    AND public.coral_puede_gestionar_modulo(m.organizacion_id, 'miembros')
));

DROP POLICY IF EXISTS coral_foto_miembro_leer ON storage.objects;
CREATE POLICY coral_foto_miembro_leer ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id='coral_fotos_miembros' AND (
    split_part(name,'/',1)=(SELECT auth.uid())::text OR EXISTS (
      SELECT 1 FROM public.organizacion_miembros m
      WHERE m.usuario_id::text=split_part(storage.objects.name,'/',1) AND m.estado='activo'
        AND public.coral_puede_gestionar_modulo(m.organizacion_id,'miembros')
    )
  )
);

-- Coro: dirección general conserva acceso; cargos pueden recibir solo este módulo.
DO $$ DECLARE pol record; BEGIN
  FOR pol IN SELECT tablename, policyname FROM pg_policies
    WHERE schemaname = 'public' AND tablename IN
      ('coro_integrantes','coro_ensayos','coro_asistencias','coro_canciones','coro_cancion_partes','coro_avisos')
      AND (qual LIKE '%coral_puede_gestionar_asignaciones%' OR with_check LIKE '%coral_puede_gestionar_asignaciones%')
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', pol.policyname, pol.tablename);
  END LOOP;
END $$;

DROP POLICY IF EXISTS coro_integrantes_insertar ON public.coro_integrantes;
DROP POLICY IF EXISTS coro_integrantes_actualizar ON public.coro_integrantes;
DROP POLICY IF EXISTS coro_integrantes_borrar ON public.coro_integrantes;
DROP POLICY IF EXISTS coro_integrantes_leer ON public.coro_integrantes;
CREATE POLICY coro_integrantes_insertar ON public.coro_integrantes FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') OR organizacion_miembro_id IN
  (SELECT m.id FROM public.organizacion_miembros m WHERE m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'));
CREATE POLICY coro_integrantes_actualizar ON public.coro_integrantes FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro') OR organizacion_miembro_id IN
  (SELECT m.id FROM public.organizacion_miembros m WHERE m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'))
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') OR organizacion_miembro_id IN
  (SELECT m.id FROM public.organizacion_miembros m WHERE m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'));
-- Miembros pueden guardar su voz, pero los cargos se cambian solo mediante RPC.
REVOKE INSERT, UPDATE ON public.coro_integrantes FROM authenticated;
GRANT INSERT (organizacion_id, organizacion_miembro_id, voz, actualizado_por, updated_at)
  ON public.coro_integrantes TO authenticated;
GRANT UPDATE (voz, actualizado_por, updated_at)
  ON public.coro_integrantes TO authenticated;
CREATE POLICY coro_integrantes_borrar ON public.coro_integrantes FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
CREATE POLICY coro_integrantes_leer ON public.coro_integrantes FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS coro_ensayos_leer ON public.coro_ensayos;
CREATE POLICY coro_ensayos_leer ON public.coro_ensayos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

DROP POLICY IF EXISTS coro_ensayos_insertar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_insertar ON public.coro_ensayos FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND creado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_ensayos_actualizar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_actualizar ON public.coro_ensayos FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro')) WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_ensayos_borrar ON public.coro_ensayos;
CREATE POLICY coro_ensayos_borrar ON public.coro_ensayos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_asistencias_leer ON public.coro_asistencias;
CREATE POLICY coro_asistencias_leer ON public.coro_asistencias FOR SELECT TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro') OR EXISTS (
  SELECT 1 FROM public.organizacion_miembros m WHERE m.id=coro_asistencias.organizacion_miembro_id
    AND m.organizacion_id=coro_asistencias.organizacion_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
));
DROP POLICY IF EXISTS coro_asistencias_insertar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_insertar ON public.coro_asistencias FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND marcado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_asistencias_actualizar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_actualizar ON public.coro_asistencias FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'))
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND marcado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_asistencias_borrar ON public.coro_asistencias;
CREATE POLICY coro_asistencias_borrar ON public.coro_asistencias FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_canciones_leer ON public.coro_canciones;
CREATE POLICY coro_canciones_leer ON public.coro_canciones FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));
DROP POLICY IF EXISTS coro_canciones_insertar ON public.coro_canciones;
CREATE POLICY coro_canciones_insertar ON public.coro_canciones FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_canciones_actualizar ON public.coro_canciones;
CREATE POLICY coro_canciones_actualizar ON public.coro_canciones FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'))
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_canciones_borrar ON public.coro_canciones;
CREATE POLICY coro_canciones_borrar ON public.coro_canciones FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_cancion_partes_leer ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_leer ON public.coro_cancion_partes FOR SELECT TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro') OR EXISTS (
  SELECT 1 FROM public.organizacion_miembros m WHERE m.id=coro_cancion_partes.organizacion_miembro_id
    AND m.organizacion_id=coro_cancion_partes.organizacion_id AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
));
DROP POLICY IF EXISTS coro_cancion_partes_insertar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_insertar ON public.coro_cancion_partes FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_cancion_partes_actualizar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_actualizar ON public.coro_cancion_partes FOR UPDATE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'))
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND actualizado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_cancion_partes_borrar ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_borrar ON public.coro_cancion_partes FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_avisos_publicar ON public.coro_avisos;
CREATE POLICY coro_avisos_publicar ON public.coro_avisos FOR INSERT TO authenticated
WITH CHECK (public.coral_puede_gestionar_modulo(organizacion_id,'coro') AND creado_por=(SELECT auth.uid()));
DROP POLICY IF EXISTS coro_avisos_borrar ON public.coro_avisos;
CREATE POLICY coro_avisos_borrar ON public.coro_avisos FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'coro'));
DROP POLICY IF EXISTS coro_avisos_leer ON public.coro_avisos;
CREATE POLICY coro_avisos_leer ON public.coro_avisos FOR SELECT TO authenticated
USING (public.coral_es_miembro_activo(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_asignar_cargo_coro(
  p_organizacion_id uuid, p_organizacion_miembro_id uuid, p_cargo text
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN RAISE EXCEPTION 'Debes iniciar sesión.'; END IF;
  IF p_cargo IS NULL OR p_cargo NOT IN ('integrante','director','subdirector') THEN
    RAISE EXCEPTION 'El cargo seleccionado no es válido.';
  END IF;
  IF NOT public.coral_puede_gestionar_modulo(p_organizacion_id,'coro') THEN
    RAISE EXCEPTION 'No tienes permiso para asignar cargos del coro.' USING errcode='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.organizacion_miembros m WHERE m.id=p_organizacion_miembro_id
    AND m.organizacion_id=p_organizacion_id AND m.estado='activo') THEN
    RAISE EXCEPTION 'El integrante no pertenece a esta organización o no está activo.';
  END IF;
  IF p_cargo IN ('director','subdirector') THEN
    UPDATE public.coro_integrantes SET cargo='integrante', updated_at=now(), actualizado_por=(SELECT auth.uid())
    WHERE organizacion_id=p_organizacion_id AND cargo=p_cargo AND organizacion_miembro_id<>p_organizacion_miembro_id;
  END IF;
  INSERT INTO public.coro_integrantes(organizacion_id,organizacion_miembro_id,cargo,actualizado_por,updated_at)
  VALUES (p_organizacion_id,p_organizacion_miembro_id,p_cargo,(SELECT auth.uid()),now())
  ON CONFLICT (organizacion_miembro_id) DO UPDATE SET cargo=EXCLUDED.cargo,
    actualizado_por=EXCLUDED.actualizado_por, updated_at=EXCLUDED.updated_at;
END;
$$;
GRANT EXECUTE ON FUNCTION public.coral_asignar_cargo_coro(uuid,uuid,text) TO authenticated;

-- Directiva con permiso de invitaciones puede invitar y revocar códigos.
DROP POLICY IF EXISTS coral_invites_admin_read ON public.organizacion_invitaciones;
CREATE POLICY coral_invites_admin_read ON public.organizacion_invitaciones FOR SELECT TO authenticated
USING (public.coral_puede_gestionar_modulo(organizacion_id,'invitaciones'));
-- Solicitudes de ingreso tiene nombres y RPC distintos entre esquemas.
-- Si está disponible el esquema normalizado, extiende su lectura por permiso.
DO $$ BEGIN
  IF to_regclass('public.organizacion_solicitudes') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS coral_requests_directiva_read ON public.organizacion_solicitudes';
    EXECUTE 'CREATE POLICY coral_requests_directiva_read ON public.organizacion_solicitudes FOR SELECT TO authenticated USING (public.coral_puede_gestionar_modulo(organizacion_id, ''invitaciones''))';
  ELSIF to_regclass('public.solicitudes_ingreso') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS coral_requests_directiva_read ON public.solicitudes_ingreso';
    EXECUTE 'CREATE POLICY coral_requests_directiva_read ON public.solicitudes_ingreso FOR SELECT TO authenticated USING (public.coral_puede_gestionar_modulo(organizacion_id, ''invitaciones''))';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.coral_crear_invitacion(
  p_organizacion_id uuid, p_email text, p_rol_codigo text, p_token_hash text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_rol smallint; v_id uuid; v_usuario uuid := (SELECT auth.uid());
BEGIN
  IF v_usuario IS NULL OR NOT public.coral_puede_gestionar_modulo(p_organizacion_id,'invitaciones') THEN
    RAISE EXCEPTION 'No tienes permiso para invitar en esta organización' USING errcode='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.organizaciones o WHERE o.id=p_organizacion_id AND o.estado='activa') THEN
    RAISE EXCEPTION 'La organización no está activa' USING errcode='23514';
  END IF;
  IF p_email IS NULL OR position('@' in p_email)<2 THEN RAISE EXCEPTION 'Correo no válido' USING errcode='22023'; END IF;
  IF p_token_hash IS NULL OR length(p_token_hash)<>64 OR p_token_hash !~ '^[a-fA-F0-9]+$' THEN
    RAISE EXCEPTION 'El hash del token debe ser SHA-256 hexadecimal' USING errcode='22023';
  END IF;
  IF p_rol_codigo NOT IN ('lider','miembro') THEN RAISE EXCEPTION 'Solo se pueden invitar líderes o miembros' USING errcode='22023'; END IF;
  IF to_regclass('public.organizacion_roles') IS NULL THEN
    RAISE EXCEPTION 'Esta instalación usa el flujo de invitaciones anterior; genera la invitación desde el módulo de invitaciones.';
  END IF;
  SELECT id INTO STRICT v_rol FROM public.organizacion_roles WHERE codigo=p_rol_codigo;
  INSERT INTO public.organizacion_invitaciones(organizacion_id,email,rol_id,token_hash,creado_por)
  VALUES (p_organizacion_id,lower(btrim(p_email)),v_rol,lower(p_token_hash),v_usuario) RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.coral_crear_invitacion(uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_revocar_invitacion(p_invitacion_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_org uuid;
BEGIN
  SELECT organizacion_id INTO v_org FROM public.organizacion_invitaciones WHERE id=p_invitacion_id;
  IF v_org IS NULL OR NOT public.coral_puede_gestionar_modulo(v_org,'invitaciones') THEN
    RAISE EXCEPTION 'No tienes permiso para revocar esta invitación' USING errcode='42501';
  END IF;
  UPDATE public.organizacion_invitaciones SET estado='revocada' WHERE id=p_invitacion_id AND estado='pendiente';
END;
$$;
GRANT EXECUTE ON FUNCTION public.coral_revocar_invitacion(uuid) TO authenticated;

