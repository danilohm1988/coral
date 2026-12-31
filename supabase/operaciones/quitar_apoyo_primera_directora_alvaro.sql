-- Quita solo la asignación de apoyo de Alvaro en la primera directora.
-- Conserva su cargo titular de 2da directora del coral.
DELETE FROM public.organizacion_cargo_apoyos a
USING public.organizacion_cargos_directiva c,
      public.organizacion_miembros m,
      public.perfiles_miembros p
WHERE a.cargo_id = c.id
  AND a.organizacion_id = c.organizacion_id
  AND a.organizacion_miembro_id = m.id
  AND m.organizacion_id = a.organizacion_id
  AND p.usuario_id = m.usuario_id
  AND a.organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
  AND lower(btrim(c.nombre)) = '1er directora del coral'
  AND lower(btrim(p.nombre_completo)) = 'alvaro machado cuellar'
RETURNING c.nombre AS cargo, p.nombre_completo AS persona;
