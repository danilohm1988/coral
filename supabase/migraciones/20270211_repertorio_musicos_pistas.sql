BEGIN;

ALTER TABLE public.coro_canciones
  ADD COLUMN IF NOT EXISTS pista_url text,
  ADD COLUMN IF NOT EXISTS archivo_audio_path text,
  ADD COLUMN IF NOT EXISTS archivo_audio_nombre text;

CREATE OR REPLACE FUNCTION public.coral_puede_coordinar_coro_musica(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_puede_gestionar_modulo(p_organizacion_id, 'coro')
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_cargos_directiva c
      JOIN public.organizacion_miembros m
        ON m.id = c.asignado_miembro_id
       AND m.organizacion_id = c.organizacion_id
      WHERE c.organizacion_id = p_organizacion_id
        AND m.usuario_id = (SELECT auth.uid())
        AND m.estado = 'activo'
        AND lower(btrim(c.nombre)) = ANY (ARRAY[
          '1er líder de músicos',
          '1er lider de musicos',
          'primer líder de músicos',
          'primer lider de musicos',
          '2do líder de músicos',
          '2do lider de musicos',
          'segundo líder de músicos',
          'segundo lider de musicos',
          '1ra directora del coral',
          '1er directora del coral',
          'primera directora del coral',
          'primer directora del coral',
          '2da directora del coral',
          '2do directora del coral',
          'segunda directora del coral',
          'segundo directora del coral'
        ])
    );
$$;

REVOKE ALL ON FUNCTION public.coral_puede_coordinar_coro_musica(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_coordinar_coro_musica(uuid)
  TO authenticated;

DROP POLICY IF EXISTS coro_cancion_partes_leer
  ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_leer
ON public.coro_cancion_partes FOR SELECT TO authenticated
USING (
  public.coral_es_miembro_activo(organizacion_id)
  OR
  public.coral_puede_coordinar_coro_musica(organizacion_id)
);

DROP POLICY IF EXISTS coro_cancion_partes_insertar
  ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_insertar
ON public.coro_cancion_partes FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_coordinar_coro_musica(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_cancion_partes_actualizar
  ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_actualizar
ON public.coro_cancion_partes FOR UPDATE TO authenticated
USING (public.coral_puede_coordinar_coro_musica(organizacion_id))
WITH CHECK (
  public.coral_puede_coordinar_coro_musica(organizacion_id)
  AND actualizado_por = (SELECT auth.uid())
);

DROP POLICY IF EXISTS coro_cancion_partes_borrar
  ON public.coro_cancion_partes;
CREATE POLICY coro_cancion_partes_borrar
ON public.coro_cancion_partes FOR DELETE TO authenticated
USING (public.coral_puede_coordinar_coro_musica(organizacion_id));

CREATE OR REPLACE FUNCTION public.coral_coro_guardar_solistas(
  p_organizacion_id uuid,
  p_cancion_id uuid,
  p_miembro_ids uuid[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := (SELECT auth.uid());
  v_ids uuid[] := COALESCE(p_miembro_ids, '{}'::uuid[]);
BEGIN
  IF v_usuario_id IS NULL
     OR NOT public.coral_puede_gestionar_modulo(p_organizacion_id, 'coro') THEN
    RAISE EXCEPTION 'Solo las directoras del coral pueden definir los solistas.'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.coro_canciones c
    WHERE c.id = p_cancion_id
      AND c.organizacion_id = p_organizacion_id
  ) THEN
    RAISE EXCEPTION 'No se encontró la canción.' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(v_ids) AS elegido(miembro_id)
    LEFT JOIN public.organizacion_miembros m
      ON m.id = elegido.miembro_id
     AND m.organizacion_id = p_organizacion_id
     AND m.estado = 'activo'
    WHERE m.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Todos los solistas deben ser miembros activos de la organización.'
      USING ERRCODE = '22023';
  END IF;

  DELETE FROM public.coro_cancion_partes p
  WHERE p.organizacion_id = p_organizacion_id
    AND p.cancion_id = p_cancion_id
    AND p.parte = 'solista'
    AND NOT (p.organizacion_miembro_id = ANY(v_ids));

  INSERT INTO public.coro_cancion_partes (
    organizacion_id,
    cancion_id,
    organizacion_miembro_id,
    parte,
    estado_preparacion,
    actualizado_por,
    updated_at
  )
  SELECT DISTINCT
    p_organizacion_id,
    p_cancion_id,
    elegido.miembro_id,
    'solista',
    'pendiente',
    v_usuario_id,
    now()
  FROM unnest(v_ids) AS elegido(miembro_id)
  ON CONFLICT (cancion_id, organizacion_miembro_id) DO UPDATE SET
    parte = 'solista',
    estado_preparacion = CASE
      WHEN public.coro_cancion_partes.parte = 'solista'
        THEN public.coro_cancion_partes.estado_preparacion
      ELSE 'pendiente'
    END,
    actualizado_por = EXCLUDED.actualizado_por,
    updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.coral_coro_guardar_solistas(uuid, uuid, uuid[])
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.coral_coro_guardar_solistas(uuid, uuid, uuid[])
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_coro_lista_solistas(
  p_organizacion_id uuid,
  p_cancion_id uuid
)
RETURNS TABLE (organizacion_miembro_id uuid, nombre text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT m.id,
         COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante')
  FROM public.coro_cancion_partes cp
  JOIN public.organizacion_miembros m
    ON m.id = cp.organizacion_miembro_id
   AND m.organizacion_id = cp.organizacion_id
   AND m.estado = 'activo'
  LEFT JOIN public.perfiles_miembros p ON p.usuario_id = m.usuario_id
  WHERE cp.organizacion_id = p_organizacion_id
    AND cp.cancion_id = p_cancion_id
    AND cp.parte = 'solista'
    AND public.coral_es_miembro_activo(p_organizacion_id)
  ORDER BY COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante');
$$;

REVOKE ALL ON FUNCTION public.coral_coro_lista_solistas(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_coro_lista_solistas(uuid, uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_coro_lista_miembros_para_solistas(
  p_organizacion_id uuid
)
RETURNS TABLE (organizacion_miembro_id uuid, nombre text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT m.id,
         COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante')
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros p ON p.usuario_id = m.usuario_id
  WHERE m.organizacion_id = p_organizacion_id
    AND m.estado = 'activo'
    AND public.coral_puede_gestionar_modulo(p_organizacion_id, 'coro')
  ORDER BY COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante');
$$;

REVOKE ALL ON FUNCTION public.coral_coro_lista_miembros_para_solistas(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_coro_lista_miembros_para_solistas(uuid)
  TO authenticated;

INSERT INTO storage.buckets (
  id, name, public, file_size_limit, allowed_mime_types
) VALUES (
  'coro_pistas',
  'coro_pistas',
  false,
  52428800,
  ARRAY[
    'audio/aac', 'audio/flac', 'audio/mp4', 'audio/mpeg',
    'audio/ogg', 'audio/wav', 'audio/x-wav', 'audio/webm'
  ]
)
ON CONFLICT (id) DO UPDATE SET
  public = false,
  file_size_limit = 52428800,
  allowed_mime_types = ARRAY[
    'audio/aac', 'audio/flac', 'audio/mp4', 'audio/mpeg',
    'audio/ogg', 'audio/wav', 'audio/x-wav', 'audio/webm'
  ];

DROP POLICY IF EXISTS coro_pistas_leer ON storage.objects;
CREATE POLICY coro_pistas_leer
ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'coro_pistas'
  AND public.coral_es_miembro_activo(((storage.foldername(name))[1])::uuid)
);

DROP POLICY IF EXISTS coro_pistas_subir ON storage.objects;
CREATE POLICY coro_pistas_subir
ON storage.objects FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'coro_pistas'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

DROP POLICY IF EXISTS coro_pistas_actualizar ON storage.objects;
CREATE POLICY coro_pistas_actualizar
ON storage.objects FOR UPDATE TO authenticated
USING (
  bucket_id = 'coro_pistas'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
)
WITH CHECK (
  bucket_id = 'coro_pistas'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

DROP POLICY IF EXISTS coro_pistas_eliminar ON storage.objects;
CREATE POLICY coro_pistas_eliminar
ON storage.objects FOR DELETE TO authenticated
USING (
  bucket_id = 'coro_pistas'
  AND public.coral_puede_gestionar_modulo(
    ((storage.foldername(name))[1])::uuid,
    'coro'
  )
);

ALTER TABLE public.coral_notificaciones
  DROP CONSTRAINT IF EXISTS coral_notificaciones_tipo_check;
ALTER TABLE public.coral_notificaciones
  ADD CONSTRAINT coral_notificaciones_tipo_check
  CHECK (tipo IN (
    'tarea_asignada',
    'mensaje_organizacion',
    'informe_secretaria',
    'actividad_calendario',
    'coro_dos_ausencias',
    'coro_justificacion_pendiente',
    'coro_respuesta_justificacion',
    'coro_cancion_publicada',
    'coro_cancion_musicos'
  ));

CREATE OR REPLACE FUNCTION public.coral_notificar_cancion_repertorio()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_titulo_aviso text;
  v_mensaje_aviso text;
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.titulo IS NOT DISTINCT FROM OLD.titulo
       AND NEW.autor IS NOT DISTINCT FROM OLD.autor
       AND NEW.tono_original IS NOT DISTINCT FROM OLD.tono_original
       AND NEW.letra IS NOT DISTINCT FROM OLD.letra
       AND NEW.acordes IS NOT DISTINCT FROM OLD.acordes
       AND NEW.pista_url IS NOT DISTINCT FROM OLD.pista_url
       AND NEW.archivo_audio_path IS NOT DISTINCT FROM OLD.archivo_audio_path
       AND NEW.archivo_audio_nombre IS NOT DISTINCT FROM OLD.archivo_audio_nombre
       AND NEW.archivo_pdf_path IS NOT DISTINCT FROM OLD.archivo_pdf_path
       AND NEW.archivo_pdf_nombre IS NOT DISTINCT FROM OLD.archivo_pdf_nombre THEN
      RETURN NEW;
    END IF;
  END IF;

  IF TG_OP = 'INSERT' THEN
    v_titulo_aviso := 'Nueva canción en el repertorio';
    v_mensaje_aviso := left(
      'Ya está disponible «' || NEW.titulo || '» en el repertorio del coral.',
      2000
    );

    INSERT INTO public.coral_notificaciones (
      organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
    )
    SELECT
      NEW.organizacion_id,
      m.usuario_id,
      'coro_cancion_publicada',
      v_titulo_aviso,
      v_mensaje_aviso,
      '/organizacion/' || NEW.organizacion_id::text || '/coro/repertorio',
      NEW.id
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id = NEW.organizacion_id
      AND m.estado = 'activo'
      AND m.usuario_id <> NEW.actualizado_por
      AND NOT EXISTS (
        SELECT 1
        FROM public.organizacion_cargos_directiva c
        JOIN public.organizacion_miembros musica
          ON musica.id = c.asignado_miembro_id
         AND musica.organizacion_id = c.organizacion_id
         AND musica.estado = 'activo'
        WHERE c.organizacion_id = NEW.organizacion_id
          AND musica.usuario_id = m.usuario_id
          AND lower(btrim(c.nombre)) = ANY (ARRAY[
            '1er líder de músicos', '1er lider de musicos',
            'primer líder de músicos', 'primer lider de musicos',
            '2do líder de músicos', '2do lider de musicos',
            'segundo líder de músicos', 'segundo lider de musicos'
          ])
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.coro_integrantes ci
        WHERE ci.organizacion_id = NEW.organizacion_id
          AND ci.organizacion_miembro_id = m.id
          AND ci.voz = 'musico'
      )
    ON CONFLICT (usuario_id, tipo, referencia_id) DO NOTHING;
  END IF;

  v_titulo_aviso := CASE
    WHEN TG_OP = 'INSERT' THEN 'Nueva canción para preparar con músicos'
    ELSE 'Se actualizó una canción del repertorio'
  END;
  v_mensaje_aviso := left(
    '«' || NEW.titulo || '» · Tono original: ' ||
      COALESCE(NULLIF(btrim(NEW.tono_original), ''), 'no indicado') ||
      '. Abre el repertorio para revisar acordes, letra y materiales.',
    2000
  );

  INSERT INTO public.coral_notificaciones (
    organizacion_id, usuario_id, tipo, titulo, mensaje, ruta, referencia_id
  )
  SELECT DISTINCT
    NEW.organizacion_id,
    m.usuario_id,
    'coro_cancion_musicos',
    v_titulo_aviso,
    v_mensaje_aviso,
    '/organizacion/' || NEW.organizacion_id::text || '/coro/repertorio',
    NEW.id
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id = NEW.organizacion_id
    AND m.estado = 'activo'
    AND m.usuario_id <> COALESCE(NEW.actualizado_por, (SELECT auth.uid()))
    AND (
      EXISTS (
        SELECT 1
        FROM public.organizacion_cargos_directiva c
        WHERE c.organizacion_id = m.organizacion_id
          AND c.asignado_miembro_id = m.id
          AND lower(btrim(c.nombre)) = ANY (ARRAY[
            '1er líder de músicos', '1er lider de musicos',
            'primer líder de músicos', 'primer lider de musicos',
            '2do líder de músicos', '2do lider de musicos',
            'segundo líder de músicos', 'segundo lider de musicos'
          ])
      )
      OR EXISTS (
        SELECT 1
        FROM public.coro_integrantes ci
        WHERE ci.organizacion_id = m.organizacion_id
          AND ci.organizacion_miembro_id = m.id
          AND ci.voz = 'musico'
      )
    )
  ON CONFLICT (usuario_id, tipo, referencia_id) DO UPDATE SET
    titulo = EXCLUDED.titulo,
    mensaje = EXCLUDED.mensaje,
    ruta = EXCLUDED.ruta,
    creada_en = now(),
    leida_en = NULL;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_notificar_cancion_repertorio() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_notificar_cancion_repertorio
  ON public.coro_canciones;
CREATE TRIGGER coral_notificar_cancion_repertorio
AFTER INSERT OR UPDATE OF
  titulo, autor, tono_original, letra, acordes,
  pista_url, archivo_audio_path, archivo_audio_nombre,
  archivo_pdf_path, archivo_pdf_nombre
ON public.coro_canciones
FOR EACH ROW
EXECUTE FUNCTION public.coral_notificar_cancion_repertorio();

NOTIFY pgrst, 'reload schema';
COMMIT;
