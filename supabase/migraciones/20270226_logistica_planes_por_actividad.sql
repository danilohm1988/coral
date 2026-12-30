-- Plan de Logística por culto familiar: transporte, materiales e iluminación.
BEGIN;

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check CHECK (tipo IN (
    'tarea_asignada', 'mensaje_organizacion', 'informe_secretaria',
    'actividad_calendario', 'coro_dos_ausencias',
    'coro_justificacion_pendiente', 'coro_respuesta_justificacion',
    'coro_cancion_publicada', 'coro_cancion_musicos',
    'culto_familiar', 'comision_culto', 'refrigerio_solicitud',
    'logistica_solicitud'
  ));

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
  actividad_id uuid REFERENCES public.organizacion_calendario_actividades(id) ON DELETE SET NULL,
  actividad_nombre text NOT NULL DEFAULT '' CHECK (length(actividad_nombre)<=160),
  solicitante_miembro_id uuid NOT NULL REFERENCES public.organizacion_miembros(id) ON DELETE RESTRICT,
  cargo_solicitante_id uuid REFERENCES public.organizacion_cargos_directiva(id) ON DELETE SET NULL,
  cargo_solicitante_nombre text NOT NULL CHECK (length(btrim(cargo_solicitante_nombre)) BETWEEN 2 AND 120),
  servicios text[] NOT NULL CHECK (
    cardinality(servicios)>0 AND servicios <@ ARRAY['transporte','materiales','iluminacion']::text[]
  ),
  articulo_traslado text NOT NULL DEFAULT '' CHECK (length(articulo_traslado)<=160),
  lugar_origen text NOT NULL DEFAULT '' CHECK (length(lugar_origen)<=300),
  lugar_destino text NOT NULL DEFAULT '' CHECK (length(lugar_destino)<=300),
  fecha_servicio timestamptz,
  entregar_a text NOT NULL DEFAULT '' CHECK (length(entregar_a)<=160),
  detalle text NOT NULL DEFAULT '' CHECK (length(detalle)<=2000),
  estado text NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','aceptada','no_disponible','completada','cancelada')),
  respuesta_logistica text NOT NULL DEFAULT '' CHECK (length(respuesta_logistica)<=2000),
  atendido_por uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  creada_en timestamptz NOT NULL DEFAULT now(),
  actualizada_en timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.organizacion_logistica_solicitudes
  ALTER COLUMN actividad_id DROP NOT NULL,
  ADD COLUMN IF NOT EXISTS actividad_nombre text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS articulo_traslado text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS lugar_origen text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS lugar_destino text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS fecha_servicio timestamptz,
  ADD COLUMN IF NOT EXISTS entregar_a text NOT NULL DEFAULT '';
UPDATE public.organizacion_logistica_solicitudes s
SET actividad_nombre=COALESCE(NULLIF(s.actividad_nombre,''),a.titulo,'Solicitud logística')
FROM public.organizacion_calendario_actividades a
WHERE a.id=s.actividad_id AND s.actividad_nombre='';
UPDATE public.organizacion_logistica_solicitudes
SET actividad_nombre='Solicitud logística'
WHERE actividad_nombre='';
-- Keep the original request description, then detach logistics requests from
-- the shared calendar so they remain an independent inbox item.
UPDATE public.organizacion_logistica_solicitudes
SET actividad_id=NULL
WHERE actividad_id IS NOT NULL;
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

DROP FUNCTION IF EXISTS public.coral_logistica_crear_solicitud(uuid,uuid,text[],text);
DROP FUNCTION IF EXISTS public.coral_logistica_crear_solicitud(
  uuid,uuid,text[],text,text,text,text,timestamptz,text
);
DROP FUNCTION IF EXISTS public.coral_logistica_crear_solicitud(
  uuid,text[],text,text,text,text,text,timestamptz,text
);
CREATE OR REPLACE FUNCTION public.coral_logistica_crear_solicitud(
  p_cargo_id uuid,
  p_servicios text[],
  p_actividad_nombre text,
  p_detalle text,
  p_articulo_traslado text,
  p_lugar_origen text,
  p_lugar_destino text,
  p_fecha_servicio timestamptz,
  p_entregar_a text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_solicitud_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para solicitar apoyo de Logística.';
  END IF;
  IF p_cargo_id IS NULL THEN
    RAISE EXCEPTION 'Selecciona la cartera desde la que haces la solicitud.';
  END IF;
  SELECT * INTO v_miembro FROM public.organizacion_miembros
  WHERE organizacion_id=(
    SELECT c.organizacion_id FROM public.organizacion_cargos_directiva c
    WHERE c.id=p_cargo_id
  )
    AND usuario_id=(SELECT auth.uid()) AND estado='activo';
  IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere membresía activa.'; END IF;
  IF p_servicios IS NULL OR cardinality(p_servicios)=0
     OR NOT (p_servicios <@ ARRAY['transporte','materiales','iluminacion']::text[]) THEN
    RAISE EXCEPTION 'Selecciona al menos un servicio logístico válido.';
  END IF;
  IF length(btrim(COALESCE(p_actividad_nombre,'')))<2
     OR length(btrim(COALESCE(p_actividad_nombre,'')))>160 THEN
    RAISE EXCEPTION 'Escribe el nombre de la actividad o el motivo del traslado.';
  END IF;
  IF length(COALESCE(p_detalle,''))>2000 THEN
    RAISE EXCEPTION 'El detalle no puede superar 2000 caracteres.';
  END IF;
  IF 'transporte'=ANY(p_servicios) AND (
    length(btrim(COALESCE(p_articulo_traslado,'')))<2
    OR length(btrim(COALESCE(p_lugar_origen,'')))<2
    OR length(btrim(COALESCE(p_lugar_destino,'')))<2
    OR p_fecha_servicio IS NULL
    OR p_fecha_servicio<now()
    OR length(btrim(COALESCE(p_entregar_a,'')))<2
  ) THEN
    RAISE EXCEPTION 'Para solicitar transporte, indica qué se traslada, origen, destino, fecha, hora y quién recibe.';
  END IF;
  IF length(COALESCE(p_articulo_traslado,''))>160
     OR length(COALESCE(p_lugar_origen,''))>300
     OR length(COALESCE(p_lugar_destino,''))>300
     OR length(COALESCE(p_entregar_a,''))>160 THEN
    RAISE EXCEPTION 'Uno de los datos del traslado supera el largo permitido.';
  END IF;
  SELECT c.nombre INTO v_cargo_nombre
  FROM public.organizacion_cargos_directiva c
  WHERE c.id=p_cargo_id AND c.organizacion_id=v_miembro.organizacion_id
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
  INSERT INTO public.organizacion_logistica_solicitudes(
    organizacion_id,actividad_id,actividad_nombre,solicitante_miembro_id,cargo_solicitante_id,
    cargo_solicitante_nombre,servicios,articulo_traslado,lugar_origen,
    lugar_destino,fecha_servicio,entregar_a,detalle
  ) VALUES (
    v_miembro.organizacion_id,NULL,btrim(p_actividad_nombre),v_miembro.id,p_cargo_id,
    v_cargo_nombre,p_servicios,btrim(COALESCE(p_articulo_traslado,'')),
    btrim(COALESCE(p_lugar_origen,'')),btrim(COALESCE(p_lugar_destino,'')),
    p_fecha_servicio,btrim(COALESCE(p_entregar_a,'')),btrim(COALESCE(p_detalle,''))
  ) RETURNING id INTO v_solicitud_id;
  RETURN v_solicitud_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_logistica_crear_solicitud(
  uuid,text[],text,text,text,text,text,timestamptz,text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_logistica_crear_solicitud(
  uuid,text[],text,text,text,text,text,timestamptz,text
) TO authenticated;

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
  v_cargo_logistica public.organizacion_cargos_directiva%ROWTYPE;
  v_usuario_solicitante uuid;
  v_servicios text;
BEGIN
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
      SELECT NEW.organizacion_id,m.usuario_id,'logistica_solicitud',
        'Nueva solicitud de apoyo para Logística',
        left(NEW.cargo_solicitante_nombre || ' solicita ' || v_servicios ||
             ' para ' || NEW.actividad_nombre ||
             CASE WHEN btrim(NEW.articulo_traslado)='' THEN '' ELSE '. Traslado: ' || NEW.articulo_traslado END ||
             CASE WHEN btrim(NEW.lugar_origen)='' THEN '' ELSE '. Desde: ' || NEW.lugar_origen END ||
             CASE WHEN btrim(NEW.lugar_destino)='' THEN '' ELSE '. Hasta: ' || NEW.lugar_destino END ||
             CASE WHEN NEW.fecha_servicio IS NULL THEN '' ELSE '. Fecha: ' || to_char(NEW.fecha_servicio AT TIME ZONE 'America/La_Paz','DD/MM/YYYY HH24:MI') END ||
             CASE WHEN btrim(NEW.entregar_a)='' THEN '' ELSE '. Recibe: ' || NEW.entregar_a END ||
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
        NEW.organizacion_id,v_usuario_solicitante,'logistica_solicitud',
        'Logística respondió a tu solicitud',
        left('Solicitud para ' || NEW.actividad_nombre || ': ' || NEW.estado ||
             CASE WHEN btrim(NEW.respuesta_logistica)='' THEN '' ELSE '. ' || NEW.respuesta_logistica END,2000),
        CASE WHEN NEW.cargo_solicitante_id IS NULL
          THEN '/organizacion/' || NEW.organizacion_id::text
          ELSE '/organizacion/' || NEW.organizacion_id::text || '/cartera/' || NEW.cargo_solicitante_id::text
        END,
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
