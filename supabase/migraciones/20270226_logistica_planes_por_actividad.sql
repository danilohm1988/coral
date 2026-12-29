-- Plan de Logística por culto familiar: transporte, materiales e iluminación.
BEGIN;

ALTER TABLE public.cultos_familiares_comisiones
  ADD COLUMN IF NOT EXISTS logistica_transporte text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS logistica_materiales text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS logistica_iluminacion text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS logistica_observaciones text NOT NULL DEFAULT '';

-- Attach the existing Logística portfolio to earlier family-cult events that
-- were created before the person in charge had been assigned.
UPDATE public.cultos_familiares_comisiones cc
SET cargo_id=c.id,
    estado=CASE WHEN cc.estado='sin_equipo' THEN 'pendiente' ELSE cc.estado END
FROM public.organizacion_cargos_directiva c
WHERE cc.codigo='LOG'
  AND cc.organizacion_id=c.organizacion_id
  AND cc.cargo_id IS NULL
  AND translate(lower(btrim(c.nombre)),'áéíóú','aeiou')='encargado de logistica';

INSERT INTO public.cultos_familiares_comisiones(
  organizacion_id, evento_id, codigo, cargo_id, asignados_miembro_ids, estado
)
SELECT e.organizacion_id, e.id, 'LOG', c.id, '{}'::uuid[],
       CASE WHEN c.id IS NULL THEN 'sin_equipo' ELSE 'pendiente' END
FROM public.cultos_familiares_eventos e
LEFT JOIN public.organizacion_cargos_directiva c
  ON c.organizacion_id=e.organizacion_id
 AND translate(lower(btrim(c.nombre)),'áéíóú','aeiou')='encargado de logistica'
WHERE NOT EXISTS (
  SELECT 1 FROM public.cultos_familiares_comisiones cc
  WHERE cc.evento_id=e.id AND cc.codigo='LOG'
);

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_comisiones'::regclass
      AND conname='cultos_logistica_transporte_length_check'
  ) THEN
    ALTER TABLE public.cultos_familiares_comisiones
      ADD CONSTRAINT cultos_logistica_transporte_length_check
      CHECK (length(logistica_transporte)<=2000);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_comisiones'::regclass
      AND conname='cultos_logistica_materiales_length_check'
  ) THEN
    ALTER TABLE public.cultos_familiares_comisiones
      ADD CONSTRAINT cultos_logistica_materiales_length_check
      CHECK (length(logistica_materiales)<=2000);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_comisiones'::regclass
      AND conname='cultos_logistica_iluminacion_length_check'
  ) THEN
    ALTER TABLE public.cultos_familiares_comisiones
      ADD CONSTRAINT cultos_logistica_iluminacion_length_check
      CHECK (length(logistica_iluminacion)<=2000);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.cultos_familiares_comisiones'::regclass
      AND conname='cultos_logistica_observaciones_length_check'
  ) THEN
    ALTER TABLE public.cultos_familiares_comisiones
      ADD CONSTRAINT cultos_logistica_observaciones_length_check
      CHECK (length(logistica_observaciones)<=2000);
  END IF;
END $$;

GRANT UPDATE (
  asignados_miembro_ids, detalle, estado, actualizada_por, actualizada_en,
  logistica_transporte, logistica_materiales, logistica_iluminacion,
  logistica_observaciones
)
ON public.cultos_familiares_comisiones TO authenticated;

-- Retira el flujo invertido de coordinación, si se ejecutó una versión previa.
DO $$ BEGIN
  IF to_regclass('public.organizacion_logistica_coordinaciones') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS coral_logistica_notificar_coordinacion
      ON public.organizacion_logistica_coordinaciones;
    DROP POLICY IF EXISTS organizacion_logistica_coord_leer
      ON public.organizacion_logistica_coordinaciones;
    DROP POLICY IF EXISTS organizacion_logistica_coord_insertar
      ON public.organizacion_logistica_coordinaciones;
  END IF;
END $$;
DROP FUNCTION IF EXISTS public.coral_logistica_notificar_coordinacion();
DROP FUNCTION IF EXISTS public.coral_logistica_guardar_coordinaciones(uuid,jsonb);
DROP FUNCTION IF EXISTS public.coral_logistica_responder_coordinacion(uuid,text,text,uuid[]);
DROP FUNCTION IF EXISTS public.coral_logistica_puede_responder(uuid);
DROP TABLE IF EXISTS public.organizacion_logistica_coordinaciones;

CREATE OR REPLACE FUNCTION public.coral_logistica_es_titular(p_organizacion_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=p_organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóú','aeiou')='encargado de logistica'
      AND m.usuario_id=(SELECT auth.uid()) AND m.estado='activo'
  );
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_es_titular(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_logistica_es_titular(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_logistica_es_primer_lider_usuario(
  p_organizacion_id uuid, p_usuario_id uuid
) RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_resultado boolean := false;
BEGIN
  IF to_regclass('public.organizacion_miembro_roles') IS NOT NULL
     AND to_regclass('public.organizacion_roles') IS NOT NULL THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        JOIN public.organizacion_miembro_roles mr
          ON mr.organizacion_miembro_id=m.id AND mr.organizacion_id=m.organizacion_id
        JOIN public.organizacion_roles r ON r.id=mr.rol_id
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND r.codigo='propietario'
      )
    $consulta$ INTO v_resultado USING p_organizacion_id,p_usuario_id;
  ELSIF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='organizacion_miembros' AND column_name='rol'
  ) THEN
    EXECUTE $consulta$
      SELECT EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        WHERE m.organizacion_id=$1 AND m.usuario_id=$2 AND m.estado='activo'
          AND m.rol='propietario'
      )
    $consulta$ INTO v_resultado USING p_organizacion_id,p_usuario_id;
  END IF;
  RETURN v_resultado;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_es_primer_lider_usuario(uuid,uuid)
  FROM PUBLIC,authenticated;

-- Solicitudes de apoyo que las otras carteras envían a Logística.
CREATE TABLE IF NOT EXISTS public.organizacion_logistica_solicitudes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  actividad_id uuid NOT NULL REFERENCES public.organizacion_calendario_actividades(id) ON DELETE CASCADE,
  solicitante_miembro_id uuid NOT NULL REFERENCES public.organizacion_miembros(id) ON DELETE RESTRICT,
  cargo_solicitante_id uuid REFERENCES public.organizacion_cargos_directiva(id) ON DELETE SET NULL,
  cargo_solicitante_nombre text NOT NULL CHECK (length(btrim(cargo_solicitante_nombre)) BETWEEN 2 AND 120),
  servicios text[] NOT NULL CHECK (
    cardinality(servicios)>0 AND servicios <@ ARRAY['transporte','materiales','iluminacion']::text[]
  ),
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle)<=2000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aceptada','no_disponible','completada','cancelada')),
  respuesta_logistica text NOT NULL DEFAULT '' CHECK (length(respuesta_logistica)<=2000),
  atendido_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS organizacion_logistica_solicitudes_org_estado_idx
  ON public.organizacion_logistica_solicitudes(organizacion_id,estado,creada_en DESC);
CREATE INDEX IF NOT EXISTS organizacion_logistica_solicitudes_actividad_idx
  ON public.organizacion_logistica_solicitudes(actividad_id,creada_en DESC);
ALTER TABLE public.organizacion_logistica_solicitudes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.organizacion_logistica_solicitudes FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.organizacion_logistica_solicitudes TO authenticated;
DROP POLICY IF EXISTS organizacion_logistica_solicitudes_leer
  ON public.organizacion_logistica_solicitudes;
CREATE POLICY organizacion_logistica_solicitudes_leer
ON public.organizacion_logistica_solicitudes FOR SELECT TO authenticated
USING (
  public.coral_logistica_es_titular(organizacion_id)
  OR EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id=organizacion_logistica_solicitudes.solicitante_miembro_id
      AND m.organizacion_id=organizacion_logistica_solicitudes.organizacion_id
      AND m.usuario_id=(SELECT auth.uid())
  )
);

CREATE OR REPLACE FUNCTION public.coral_logistica_crear_solicitud(
  p_actividad_id uuid,
  p_cargo_id uuid,
  p_servicios text[],
  p_detalle text DEFAULT ''
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_actividad public.organizacion_calendario_actividades%ROWTYPE;
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_solicitud_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para solicitar apoyo de Logística.';
  END IF;
  SELECT * INTO v_actividad FROM public.organizacion_calendario_actividades
  WHERE id=p_actividad_id AND estado<>'cancelada';
  IF NOT FOUND THEN RAISE EXCEPTION 'No se encontró una actividad vigente.'; END IF;
  SELECT * INTO v_miembro FROM public.organizacion_miembros
  WHERE organizacion_id=v_actividad.organizacion_id
    AND usuario_id=(SELECT auth.uid()) AND estado='activo';
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere membresía activa.'; END IF;
  IF p_servicios IS NULL OR cardinality(p_servicios)=0
     OR NOT (p_servicios <@ ARRAY['transporte','materiales','iluminacion']::text[]) THEN
    RAISE EXCEPTION 'Selecciona al menos un servicio logístico válido.';
  END IF;
  IF length(COALESCE(p_detalle,''))>2000 THEN
    RAISE EXCEPTION 'El detalle no puede superar 2000 caracteres.';
  END IF;
  IF p_cargo_id IS NULL THEN
    IF NOT public.coral_logistica_es_primer_lider_usuario(
      v_actividad.organizacion_id,(SELECT auth.uid())
    ) THEN
      RAISE EXCEPTION 'Selecciona la cartera desde la que haces la solicitud.';
    END IF;
    v_cargo_nombre := 'Primer líder';
  ELSE
    SELECT c.nombre INTO v_cargo_nombre
    FROM public.organizacion_cargos_directiva c
    WHERE c.id=p_cargo_id AND c.organizacion_id=v_actividad.organizacion_id
      AND (
        c.asignado_miembro_id=v_miembro.id
        OR EXISTS (
          SELECT 1 FROM public.organizacion_cargo_apoyos ca
          WHERE ca.cargo_id=c.id AND ca.organizacion_id=c.organizacion_id
            AND ca.organizacion_miembro_id=v_miembro.id
        )
      );
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Solo puedes solicitar desde una cartera a la que estás asignado.';
    END IF;
  END IF;
  INSERT INTO public.organizacion_logistica_solicitudes(
    organizacion_id,actividad_id,solicitante_miembro_id,cargo_solicitante_id,
    cargo_solicitante_nombre,servicios,detalle
  ) VALUES (
    v_actividad.organizacion_id,v_actividad.id,v_miembro.id,p_cargo_id,
    v_cargo_nombre,p_servicios,btrim(COALESCE(p_detalle,''))
  ) RETURNING id INTO v_solicitud_id;
  RETURN v_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_crear_solicitud(uuid,uuid,text[],text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_logistica_crear_solicitud(uuid,uuid,text[],text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_logistica_responder_solicitud(
  p_solicitud_id uuid,
  p_estado text,
  p_respuesta text DEFAULT ''
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_solicitud public.organizacion_logistica_solicitudes%ROWTYPE;
BEGIN
  SELECT * INTO v_solicitud FROM public.organizacion_logistica_solicitudes
  WHERE id=p_solicitud_id FOR UPDATE;
  IF NOT FOUND OR NOT public.coral_logistica_es_titular(v_solicitud.organizacion_id) THEN
    RAISE EXCEPTION 'Solo el titular de Logística puede responder esta solicitud.';
  END IF;
  IF p_estado NOT IN ('aceptada','no_disponible','completada') THEN
    RAISE EXCEPTION 'El estado de respuesta no es válido.';
  END IF;
  IF v_solicitud.estado='cancelada' THEN
    RAISE EXCEPTION 'La solicitud fue cancelada.';
  END IF;
  IF length(COALESCE(p_respuesta,''))>2000 THEN
    RAISE EXCEPTION 'La respuesta no puede superar 2000 caracteres.';
  END IF;
  UPDATE public.organizacion_logistica_solicitudes
  SET estado=p_estado,respuesta_logistica=btrim(COALESCE(p_respuesta,'')),
      atendido_por=(SELECT auth.uid()),actualizada_en=now()
  WHERE id=p_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_responder_solicitud(uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_logistica_responder_solicitud(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_logistica_notificar_solicitud()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_actividad public.organizacion_calendario_actividades%ROWTYPE;
  v_cargo_logistica public.organizacion_cargos_directiva%ROWTYPE;
  v_usuario_solicitante uuid;
  v_servicios text;
BEGIN
  SELECT * INTO v_actividad FROM public.organizacion_calendario_actividades
  WHERE id=NEW.actividad_id AND organizacion_id=NEW.organizacion_id;
  v_servicios := array_to_string(NEW.servicios,', ');
  IF TG_OP='INSERT' THEN
    SELECT * INTO v_cargo_logistica FROM public.organizacion_cargos_directiva c
    WHERE c.organizacion_id=NEW.organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóú','aeiou')='encargado de logistica'
    LIMIT 1;
    IF v_cargo_logistica.asignado_miembro_id IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
      )
      SELECT NEW.organizacion_id,m.usuario_id,'actividad_calendario',
        'Nueva solicitud de apoyo para Logística',
        left(NEW.cargo_solicitante_nombre || ' solicita ' || v_servicios ||
             ' para ' || v_actividad.titulo ||
             CASE WHEN btrim(NEW.detalle)='' THEN '' ELSE '. ' || NEW.detalle END,2000),
        '/organizacion/' || NEW.organizacion_id::text || '/logistica/' || v_cargo_logistica.id::text,
        NEW.id
      FROM public.organizacion_miembros m
      WHERE m.id=v_cargo_logistica.asignado_miembro_id AND m.estado='activo'
      ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
    END IF;
  ELSIF OLD.estado IS DISTINCT FROM NEW.estado
     OR OLD.respuesta_logistica IS DISTINCT FROM NEW.respuesta_logistica THEN
    SELECT m.usuario_id INTO v_usuario_solicitante
    FROM public.organizacion_miembros m
    WHERE m.id=NEW.solicitante_miembro_id AND m.organizacion_id=NEW.organizacion_id;
    IF v_usuario_solicitante IS NOT NULL THEN
      INSERT INTO public.coral_notificaciones(
        organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
      ) VALUES (
        NEW.organizacion_id,v_usuario_solicitante,'actividad_calendario',
        'Logística respondió a tu solicitud',
        left('Solicitud para ' || v_actividad.titulo || ': ' || NEW.estado ||
             CASE WHEN btrim(NEW.respuesta_logistica)='' THEN '' ELSE '. ' || NEW.respuesta_logistica END,2000),
        '/organizacion/' || NEW.organizacion_id::text || '/calendario?evento=' || NEW.actividad_id::text,
        NEW.id
      ) ON CONFLICT (usuario_id,tipo,referencia_id) DO NOTHING;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_notificar_solicitud() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_logistica_notificar_solicitud
  ON public.organizacion_logistica_solicitudes;
CREATE TRIGGER coral_logistica_notificar_solicitud
AFTER INSERT OR UPDATE OF estado,respuesta_logistica
ON public.organizacion_logistica_solicitudes FOR EACH ROW
EXECUTE FUNCTION public.coral_logistica_notificar_solicitud();

NOTIFY pgrst, 'reload schema';
COMMIT;
