-- Permite a líderes y tesoreros identificar quién registró cada movimiento.
CREATE OR REPLACE FUNCTION public.coral_tesoreria_nombres_registradores(
  p_organizacion_id uuid
)
RETURNS TABLE (usuario_id uuid, nombre text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.coral_puede_ver_tesoreria(p_organizacion_id) THEN
    RAISE EXCEPTION 'No tienes acceso al detalle de Tesorería.';
  END IF;

  RETURN QUERY
  SELECT DISTINCT m.registrado_por,
    COALESCE(
      NULLIF(btrim(pm.nombre_completo), ''),
      NULLIF(btrim(u.nombre), ''),
      NULLIF(btrim(u.usuario), ''),
      'Usuario ' || left(m.registrado_por::text, 8)
    )::text
  FROM public.tesoreria_movimientos m
  LEFT JOIN public.perfiles_miembros pm ON pm.usuario_id=m.registrado_por
  LEFT JOIN public.usuarios u ON u.id=m.registrado_por
  WHERE m.organizacion_id=p_organizacion_id;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_tesoreria_nombres_registradores(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.coral_tesoreria_nombres_registradores(uuid) TO authenticated;
