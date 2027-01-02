BEGIN;

CREATE OR REPLACE FUNCTION public.coral_discipulado_cambiar_responsable(
  p_organizacion_id uuid,
  p_grupo_id uuid,
  p_nuevo_responsable_id uuid
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_discipulado_puede_gestionar(p_organizacion_id) THEN
    RAISE EXCEPTION 'Solo el equipo de Discipulado puede cambiar el responsable.';
  END IF;
  IF NOT EXISTS (
    SELECT 1
    FROM public.discipulado_grupos g
    JOIN public.discipulado_grupo_miembros gm
      ON gm.grupo_id=g.id AND gm.organizacion_id=g.organizacion_id
    JOIN public.organizacion_miembros m
      ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id
    WHERE g.id=p_grupo_id AND g.organizacion_id=p_organizacion_id
      AND gm.miembro_id=p_nuevo_responsable_id AND m.estado='activo'
  ) THEN
    RAISE EXCEPTION 'El nuevo responsable debe ser miembro activo de este grupo.';
  END IF;
  UPDATE public.discipulado_grupos
  SET responsable_miembro_id=p_nuevo_responsable_id,actualizado_en=now()
  WHERE id=p_grupo_id AND organizacion_id=p_organizacion_id;
  UPDATE public.discipulado_grupo_miembros
  SET rol=CASE WHEN miembro_id=p_nuevo_responsable_id THEN 'responsable' ELSE 'participante' END
  WHERE grupo_id=p_grupo_id AND organizacion_id=p_organizacion_id;
  INSERT INTO public.coral_notificaciones(
    organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
  )
  SELECT p_organizacion_id,m.usuario_id,'mensaje_organizacion',
    'Te asignaron como responsable de un grupo',
    left('Ahora eres responsable del grupo "'||g.nombre||'" de Discipulado.',2000),
    '/organizacion/'||p_organizacion_id::text||'/discipulado',gen_random_uuid()
  FROM public.organizacion_miembros m
  JOIN public.discipulado_grupos g
    ON g.id=p_grupo_id AND g.organizacion_id=p_organizacion_id
  WHERE m.id=p_nuevo_responsable_id AND m.organizacion_id=p_organizacion_id
    AND m.usuario_id<>(SELECT auth.uid());
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_cambiar_responsable(uuid,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_discipulado_cambiar_responsable(uuid,uuid,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_discipulado_notificar_cambio_equipo()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_organizacion_id uuid;
  v_grupo_id uuid;
  v_miembro_id uuid;
  v_grupo text;
  v_nombre text;
  v_accion text;
BEGIN
  IF TG_OP='INSERT' THEN
    v_organizacion_id:=NEW.organizacion_id;
    v_grupo_id:=NEW.grupo_id;
    v_miembro_id:=NEW.miembro_id;
    v_accion:='se unió al grupo';
  ELSE
    v_organizacion_id:=OLD.organizacion_id;
    v_grupo_id:=OLD.grupo_id;
    v_miembro_id:=OLD.miembro_id;
    v_accion:='salió del grupo';
    -- La eliminación en cascada al borrar un grupo no genera avisos de salida.
    IF NOT EXISTS (
      SELECT 1 FROM public.discipulado_grupos g
      WHERE g.id=v_grupo_id AND g.organizacion_id=v_organizacion_id
    ) THEN
      RETURN OLD;
    END IF;
  END IF;
  IF TG_OP='INSERT' AND NEW.rol<>'participante' THEN RETURN NEW; END IF;
  SELECT g.nombre INTO v_grupo
  FROM public.discipulado_grupos g
  WHERE g.id=v_grupo_id AND g.organizacion_id=v_organizacion_id;
  SELECT COALESCE(NULLIF(btrim(pm.nombre_completo),''),'Un miembro') INTO v_nombre
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.usuario_id
  WHERE m.id=v_miembro_id AND m.organizacion_id=v_organizacion_id;
  INSERT INTO public.coral_notificaciones(
    organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
  )
  SELECT v_organizacion_id,dirigentes.usuario_id,'mensaje_organizacion',
    CASE WHEN v_accion='se unió al grupo' THEN 'Nuevo integrante en Discipulado'
      ELSE 'Cambio en integrantes de Discipulado' END,
    left(v_nombre||' '||v_accion||' "'||COALESCE(v_grupo,'Grupo de Discipulado')||'".',2000),
    '/organizacion/'||v_organizacion_id::text||'/discipulado',gen_random_uuid()
  FROM (
    SELECT DISTINCT m.usuario_id
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_miembros m
      ON m.id=c.asignado_miembro_id AND m.organizacion_id=c.organizacion_id
    WHERE c.organizacion_id=v_organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de discipulado'
      AND m.estado='activo'
    UNION
    SELECT DISTINCT m.usuario_id
    FROM public.organizacion_cargos_directiva c
    JOIN public.organizacion_cargo_apoyos a
      ON a.cargo_id=c.id AND a.organizacion_id=c.organizacion_id
    JOIN public.organizacion_miembros m
      ON m.id=a.organizacion_miembro_id AND m.organizacion_id=a.organizacion_id
    WHERE c.organizacion_id=v_organizacion_id
      AND translate(lower(btrim(c.nombre)),'áéíóúü','aeiouu')='encargado de discipulado'
      AND m.estado='activo'
  ) dirigentes
  WHERE dirigentes.usuario_id IS NOT NULL
    AND dirigentes.usuario_id<>(SELECT auth.uid());
  IF TG_OP='INSERT' THEN RETURN NEW; END IF;
  RETURN OLD;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_notificar_cambio_equipo() FROM PUBLIC;
DROP TRIGGER IF EXISTS discipulado_notificar_cambio_equipo ON public.discipulado_grupo_miembros;
CREATE TRIGGER discipulado_notificar_cambio_equipo
AFTER INSERT OR DELETE ON public.discipulado_grupo_miembros
FOR EACH ROW EXECUTE FUNCTION public.coral_discipulado_notificar_cambio_equipo();

CREATE OR REPLACE FUNCTION public.coral_discipulado_notificar_estado_grupo()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.estado IS NOT DISTINCT FROM OLD.estado THEN RETURN NEW; END IF;
  INSERT INTO public.coral_notificaciones(
    organizacion_id,usuario_id,tipo,titulo,mensaje,ruta,referencia_id
  )
  SELECT NEW.organizacion_id,m.usuario_id,'mensaje_organizacion',
    CASE NEW.estado WHEN 'pausado' THEN 'Grupo de Discipulado pausado'
      WHEN 'activo' THEN 'Grupo de Discipulado reactivado'
      ELSE 'Estado del grupo de Discipulado actualizado' END,
    left('El grupo "'||NEW.nombre||'" ahora está '||NEW.estado||'.',2000),
    '/organizacion/'||NEW.organizacion_id::text||'/discipulado',gen_random_uuid()
  FROM public.discipulado_grupo_miembros gm
  JOIN public.organizacion_miembros m
    ON m.id=gm.miembro_id AND m.organizacion_id=gm.organizacion_id AND m.estado='activo'
  WHERE gm.grupo_id=NEW.id AND gm.organizacion_id=NEW.organizacion_id
    AND m.usuario_id<>(SELECT auth.uid());
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_discipulado_notificar_estado_grupo() FROM PUBLIC;
DROP TRIGGER IF EXISTS discipulado_notificar_estado_grupo ON public.discipulado_grupos;
CREATE TRIGGER discipulado_notificar_estado_grupo
AFTER UPDATE OF estado ON public.discipulado_grupos
FOR EACH ROW EXECUTE FUNCTION public.coral_discipulado_notificar_estado_grupo();

NOTIFY pgrst,'reload schema';
COMMIT;
