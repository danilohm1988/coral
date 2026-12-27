BEGIN;

-- Las directoras 1 y 2 conservan el permiso coro y el control de asistencia
-- que ya tenían. La directora 3 recibe gestión limitada de integrantes y solistas.
CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_integrantes_coro(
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
        AND (
          'coro_integrantes' = ANY(COALESCE(c.permisos, ARRAY[]::text[]))
          OR translate(lower(btrim(c.nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
            '3ra directora del coral',
            '3er directora del coral',
            'tercera directora del coral',
            'tercer directora del coral'
          ])
        )
    );
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_integrantes_coro(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_integrantes_coro(uuid)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.coral_puede_gestionar_solistas_coro(
  p_organizacion_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT public.coral_puede_gestionar_integrantes_coro(p_organizacion_id);
$$;
REVOKE ALL ON FUNCTION public.coral_puede_gestionar_solistas_coro(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_puede_gestionar_solistas_coro(uuid)
  TO authenticated;

-- Lista solo los datos necesarios para la pantalla de integrantes; el cargo 3
-- no recibe lectura general de las fichas privadas de perfiles.
CREATE OR REPLACE FUNCTION public.coral_coro_lista_integrantes(
  p_organizacion_id uuid
)
RETURNS TABLE (
  organizacion_miembro_id uuid,
  nombre text,
  fecha_nacimiento date,
  foto_path text,
  voz text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT public.coral_puede_gestionar_integrantes_coro(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para gestionar integrantes del coral.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    m.id,
    COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante')::text,
    p.fecha_nacimiento,
    p.foto_path,
    COALESCE(ci.voz, 'pendiente')::text
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros p ON p.usuario_id = m.usuario_id
  LEFT JOIN public.coro_integrantes ci
    ON ci.organizacion_miembro_id = m.id
   AND ci.organizacion_id = m.organizacion_id
  WHERE m.organizacion_id = p_organizacion_id
    AND m.estado = 'activo'
  ORDER BY COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante');
END;
$$;
REVOKE ALL ON FUNCTION public.coral_coro_lista_integrantes(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_coro_lista_integrantes(uuid)
  TO authenticated;

-- El cargo 3 puede mantener rango vocal y clasificación de músicos.
DROP POLICY IF EXISTS coro_integrantes_insertar ON public.coro_integrantes;
CREATE POLICY coro_integrantes_insertar
ON public.coro_integrantes FOR INSERT TO authenticated
WITH CHECK (
  public.coral_puede_gestionar_integrantes_coro(organizacion_id)
  OR organizacion_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

DROP POLICY IF EXISTS coro_integrantes_actualizar ON public.coro_integrantes;
CREATE POLICY coro_integrantes_actualizar
ON public.coro_integrantes FOR UPDATE TO authenticated
USING (
  public.coral_puede_gestionar_integrantes_coro(organizacion_id)
  OR organizacion_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
)
WITH CHECK (
  public.coral_puede_gestionar_integrantes_coro(organizacion_id)
  OR organizacion_miembro_id IN (
    SELECT m.id FROM public.organizacion_miembros m
    WHERE m.id = coro_integrantes.organizacion_miembro_id
      AND m.organizacion_id = coro_integrantes.organizacion_id
      AND m.usuario_id = (SELECT auth.uid())
      AND m.estado = 'activo'
  )
);

DROP POLICY IF EXISTS coro_integrantes_borrar ON public.coro_integrantes;
CREATE POLICY coro_integrantes_borrar
ON public.coro_integrantes FOR DELETE TO authenticated
USING (public.coral_puede_gestionar_integrantes_coro(organizacion_id));

-- Permite a la 3.ª directora ver fotos del listado del coral.
DROP POLICY IF EXISTS coral_foto_miembro_leer ON storage.objects;
CREATE POLICY coral_foto_miembro_leer
ON storage.objects FOR SELECT TO authenticated
USING (
  bucket_id = 'coral_fotos_miembros'
  AND (
    split_part(name, '/', 1) = (SELECT auth.uid())::text
    OR EXISTS (
      SELECT 1
      FROM public.organizacion_miembros m
      WHERE m.usuario_id::text = split_part(storage.objects.name, '/', 1)
        AND m.estado = 'activo'
        AND (
          public.coral_puede_gestionar_modulo(m.organizacion_id, 'miembros')
          OR public.coral_puede_gestionar_integrantes_coro(m.organizacion_id)
        )
    )
  )
);

-- La 3.ª directora puede elegir solistas, pero no crear, editar ni borrar canciones.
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
         COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante')::text
  FROM public.organizacion_miembros m
  LEFT JOIN public.perfiles_miembros p ON p.usuario_id = m.usuario_id
  WHERE m.organizacion_id = p_organizacion_id
    AND m.estado = 'activo'
    AND public.coral_puede_gestionar_solistas_coro(p_organizacion_id)
  ORDER BY COALESCE(NULLIF(btrim(p.nombre_completo), ''), 'Integrante');
$$;
REVOKE ALL ON FUNCTION public.coral_coro_lista_miembros_para_solistas(uuid)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_coro_lista_miembros_para_solistas(uuid)
  TO authenticated;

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
     OR NOT public.coral_puede_gestionar_solistas_coro(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para definir los solistas.'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.coro_canciones c
    WHERE c.id = p_cancion_id AND c.organizacion_id = p_organizacion_id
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
    organizacion_id, cancion_id, organizacion_miembro_id, parte,
    estado_preparacion, actualizado_por, updated_at
  )
  SELECT DISTINCT
    p_organizacion_id, p_cancion_id, elegido.miembro_id, 'solista',
    'pendiente', v_usuario_id, now()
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

CREATE OR REPLACE FUNCTION public.coral_asignar_cargo_coro(
  p_organizacion_id uuid,
  p_organizacion_miembro_id uuid,
  p_cargo text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión.';
  END IF;
  IF p_cargo IS NULL OR p_cargo NOT IN ('integrante', 'director', 'subdirector') THEN
    RAISE EXCEPTION 'El cargo seleccionado no es válido.';
  END IF;
  IF NOT public.coral_puede_gestionar_integrantes_coro(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes permiso para asignar cargos del coro.'
      USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.organizacion_miembros m
    WHERE m.id = p_organizacion_miembro_id
      AND m.organizacion_id = p_organizacion_id
      AND m.estado = 'activo'
  ) THEN
    RAISE EXCEPTION 'El integrante no pertenece a esta organización o no está activo.';
  END IF;
  IF p_cargo IN ('director', 'subdirector') THEN
    UPDATE public.coro_integrantes
    SET cargo = 'integrante', updated_at = now(), actualizado_por = (SELECT auth.uid())
    WHERE organizacion_id = p_organizacion_id
      AND cargo = p_cargo
      AND organizacion_miembro_id <> p_organizacion_miembro_id;
  END IF;
  INSERT INTO public.coro_integrantes (
    organizacion_id, organizacion_miembro_id, cargo, actualizado_por, updated_at
  ) VALUES (
    p_organizacion_id, p_organizacion_miembro_id, p_cargo, (SELECT auth.uid()), now()
  )
  ON CONFLICT (organizacion_miembro_id) DO UPDATE SET
    cargo = EXCLUDED.cargo,
    actualizado_por = EXCLUDED.actualizado_por,
    updated_at = EXCLUDED.updated_at;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_asignar_cargo_coro(uuid, uuid, text)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_asignar_cargo_coro(uuid, uuid, text)
  TO authenticated;

-- Mantiene solo a las directoras 1 y 2 con el módulo completo. La 3 obtiene
-- alcance de integrantes; la 4 coordina sus eventos mediante el calendario común.
UPDATE public.organizacion_cargos_directiva
SET permisos = array_remove(array_remove(COALESCE(permisos, ARRAY[]::text[]), 'coro'), 'coro_integrantes')
      || ARRAY['coro'],
    tareas = 'Dirigir y coordinar el trabajo general del coral; definir el plan de ensayos y presentaciones; coordinar el repertorio con líderes de músicos y alabanza; tomar las decisiones generales.',
    updated_at = now()
WHERE translate(lower(btrim(nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
  '1ra directora del coral', '1er directora del coral',
  'primera directora del coral', 'primer directora del coral'
]);

UPDATE public.organizacion_cargos_directiva
SET permisos = array_remove(array_remove(COALESCE(permisos, ARRAY[]::text[]), 'coro'), 'coro_integrantes')
      || ARRAY['coro'],
    tareas = 'Apoyar y suplir a la primera directora; colaborar en ensayos, asistencia y seguimiento de ausencias, conservando las funciones actuales de dirección.',
    updated_at = now()
WHERE translate(lower(btrim(nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
  '2da directora del coral', '2do directora del coral',
  'segunda directora del coral', 'segundo directora del coral'
]);

UPDATE public.organizacion_cargos_directiva
SET permisos = array_remove(array_remove(COALESCE(permisos, ARRAY[]::text[]), 'coro'), 'coro_integrantes')
    || ARRAY['coro_integrantes'],
    tareas = 'Mantener al día la lista de integrantes, sus rangos de voz y músicos; apoyar la selección y el seguimiento de solistas en coordinación con la primera y segunda directora.',
    updated_at = now()
WHERE translate(lower(btrim(nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
  '3ra directora del coral', '3er directora del coral',
  'tercera directora del coral', 'tercer directora del coral'
]);

UPDATE public.organizacion_cargos_directiva
SET permisos = array_remove(array_remove(COALESCE(permisos, ARRAY[]::text[]), 'coro'), 'coro_integrantes'),
    tareas = 'Coordinar en el calendario general las actividades del coral, las invitaciones de otras iglesias y el aniversario; dar seguimiento a fecha, hora, lugar, responsable y resultado.',
    updated_at = now()
WHERE translate(lower(btrim(nombre)), 'áéíóúü', 'aeiouu') = ANY(ARRAY[
  '4ta directora del coral', '4to directora del coral',
  'cuarta directora del coral', 'cuarto directora del coral'
]);

NOTIFY pgrst, 'reload schema';
COMMIT;
