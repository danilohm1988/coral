BEGIN;

-- Cada ensayo conserva su ID como ID del evento compartido para evitar
-- duplicados y mantener sincronizadas las fechas al editarlo.
CREATE OR REPLACE FUNCTION public.coral_coro_ensayo_sync_calendario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_nombre text;
BEGIN
  SELECT CASE
    WHEN length(btrim(COALESCE(p.nombre_completo, ''))) >= 2
      THEN btrim(p.nombre_completo)
    WHEN length(btrim(COALESCE(split_part(u.email, '@', 1), ''))) >= 2
      THEN btrim(split_part(u.email, '@', 1))
    ELSE 'Director del coro'
  END
  INTO v_nombre
  FROM auth.users u
  LEFT JOIN public.perfiles_miembros p ON p.usuario_id = u.id
  WHERE u.id = NEW.creado_por;

  IF v_nombre IS NULL OR length(btrim(v_nombre)) < 2 THEN
    v_nombre := 'Director del coro';
  END IF;

  INSERT INTO public.organizacion_calendario_actividades (
    id,
    organizacion_id,
    titulo,
    descripcion,
    lugar,
    area_responsable,
    empieza_en,
    termina_en,
    estado,
    creado_por,
    creado_por_nombre
  ) VALUES (
    NEW.id,
    NEW.organizacion_id,
    NEW.titulo,
    COALESCE(NEW.notas, ''),
    NEW.lugar,
    'Dirección del coral',
    NEW.inicia_en,
    NEW.termina_en,
    'programada',
    NEW.creado_por,
    v_nombre
  )
  ON CONFLICT (id) DO UPDATE SET
    organizacion_id = EXCLUDED.organizacion_id,
    titulo = EXCLUDED.titulo,
    descripcion = EXCLUDED.descripcion,
    lugar = EXCLUDED.lugar,
    area_responsable = EXCLUDED.area_responsable,
    empieza_en = EXCLUDED.empieza_en,
    termina_en = EXCLUDED.termina_en,
    estado = 'programada',
    updated_at = now();

  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_coro_ensayo_sync_calendario() FROM PUBLIC;

CREATE OR REPLACE FUNCTION public.coral_coro_ensayo_quitar_calendario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  DELETE FROM public.organizacion_calendario_actividades
  WHERE id = OLD.id AND organizacion_id = OLD.organizacion_id;
  RETURN OLD;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_coro_ensayo_quitar_calendario() FROM PUBLIC;

DROP TRIGGER IF EXISTS coral_coro_ensayo_sync_calendario
  ON public.coro_ensayos;
CREATE TRIGGER coral_coro_ensayo_sync_calendario
AFTER INSERT OR UPDATE OF titulo, inicia_en, termina_en, lugar, notas
ON public.coro_ensayos
FOR EACH ROW
EXECUTE FUNCTION public.coral_coro_ensayo_sync_calendario();

DROP TRIGGER IF EXISTS coral_coro_ensayo_quitar_calendario
  ON public.coro_ensayos;
CREATE TRIGGER coral_coro_ensayo_quitar_calendario
AFTER DELETE ON public.coro_ensayos
FOR EACH ROW
EXECUTE FUNCTION public.coral_coro_ensayo_quitar_calendario();

-- Publica también los ensayos que ya estaban programados antes de esta migración.
INSERT INTO public.organizacion_calendario_actividades (
  id,
  organizacion_id,
  titulo,
  descripcion,
  lugar,
  area_responsable,
  empieza_en,
  termina_en,
  estado,
  creado_por,
  creado_por_nombre
)
SELECT
  e.id,
  e.organizacion_id,
  e.titulo,
  COALESCE(e.notas, ''),
  e.lugar,
  'Dirección del coral',
  e.inicia_en,
  e.termina_en,
  'programada',
  e.creado_por,
  CASE
    WHEN length(btrim(COALESCE(p.nombre_completo, ''))) >= 2
      THEN btrim(p.nombre_completo)
    WHEN length(btrim(COALESCE(split_part(u.email, '@', 1), ''))) >= 2
      THEN btrim(split_part(u.email, '@', 1))
    ELSE 'Director del coro'
  END
FROM public.coro_ensayos e
JOIN auth.users u ON u.id = e.creado_por
LEFT JOIN public.perfiles_miembros p ON p.usuario_id = e.creado_por
ON CONFLICT (id) DO UPDATE SET
  organizacion_id = EXCLUDED.organizacion_id,
  titulo = EXCLUDED.titulo,
  descripcion = EXCLUDED.descripcion,
  lugar = EXCLUDED.lugar,
  area_responsable = EXCLUDED.area_responsable,
  empieza_en = EXCLUDED.empieza_en,
  termina_en = EXCLUDED.termina_en,
  estado = 'programada',
  updated_at = now();

NOTIFY pgrst, 'reload schema';
COMMIT;
