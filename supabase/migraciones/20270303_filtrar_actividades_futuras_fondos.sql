-- Impide elegir actividades canceladas o que ya comenzaron al pedir fondos.
BEGIN;

CREATE OR REPLACE FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  p_cargo_id uuid,
  p_calendario_actividad_id uuid,
  p_actividad_nombre text,
  p_descripcion text,
  p_beneficiario text,
  p_monto numeric
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_miembro public.organizacion_miembros%ROWTYPE;
  v_cargo_nombre text;
  v_actividad_nombre text;
  v_solicitud_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Debes iniciar sesión para solicitar fondos.';
  END IF;

  SELECT c.nombre INTO v_cargo_nombre
  FROM public.organizacion_cargos_directiva c
  WHERE c.id = p_cargo_id
    AND (
      EXISTS (
        SELECT 1 FROM public.organizacion_miembros m
        WHERE m.id = c.asignado_miembro_id
          AND m.organizacion_id = c.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
      )
      OR EXISTS (
        SELECT 1
        FROM public.organizacion_cargo_apoyos ca
        JOIN public.organizacion_miembros m
          ON m.id = ca.organizacion_miembro_id
         AND m.organizacion_id = ca.organizacion_id
        WHERE ca.cargo_id = c.id
          AND ca.organizacion_id = c.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
      )
    );
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Solo una persona asignada a esta cartera puede solicitar fondos.';
  END IF;

  SELECT * INTO v_miembro
  FROM public.organizacion_miembros m
  WHERE m.organizacion_id = (
      SELECT c.organizacion_id
      FROM public.organizacion_cargos_directiva c
      WHERE c.id = p_cargo_id
    )
    AND m.usuario_id = (SELECT auth.uid())
    AND m.estado = 'activo';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Se requiere membresía activa en la organización.';
  END IF;

  IF p_calendario_actividad_id IS NOT NULL THEN
    SELECT a.titulo INTO v_actividad_nombre
    FROM public.organizacion_calendario_actividades a
    WHERE a.id = p_calendario_actividad_id
      AND a.organizacion_id = v_miembro.organizacion_id
      AND a.estado = 'programada'
      AND a.empieza_en >= now();
    IF NOT FOUND THEN
      RAISE EXCEPTION 'La actividad fue cancelada o ya comenzó. Elige una actividad futura del calendario.';
    END IF;
  ELSE
    v_actividad_nombre := btrim(COALESCE(p_actividad_nombre, ''));
  END IF;

  IF length(v_actividad_nombre) NOT BETWEEN 3 AND 160
     OR length(btrim(COALESCE(p_descripcion, ''))) NOT BETWEEN 3 AND 1000
     OR length(btrim(COALESCE(p_beneficiario, ''))) NOT BETWEEN 2 AND 160
     OR p_monto IS NULL OR p_monto <= 0 THEN
    RAISE EXCEPTION 'Completa actividad, motivo, responsable y un monto válido.';
  END IF;

  INSERT INTO public.tesoreria_solicitudes_gasto(
    organizacion_id, actividad_id, calendario_actividad_id, categoria,
    descripcion, beneficiario, monto, solicitado_por, cargo_solicitante_id,
    cargo_solicitante_nombre, es_anticipo, actividad_nombre
  ) VALUES (
    v_miembro.organizacion_id, NULL, p_calendario_actividad_id, 'Anticipo',
    btrim(p_descripcion), btrim(p_beneficiario), p_monto, (SELECT auth.uid()),
    p_cargo_id, v_cargo_nombre, true, v_actividad_nombre
  ) RETURNING id INTO v_solicitud_id;

  RETURN v_solicitud_id;
END;
$$;

REVOKE ALL ON FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  uuid, uuid, text, text, text, numeric
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_solicitar_anticipo_actividad(
  uuid, uuid, text, text, text, numeric
) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
