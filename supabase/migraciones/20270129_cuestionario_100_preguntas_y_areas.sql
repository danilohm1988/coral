-- Coral admite hasta 100 preguntas y prepara las 10 áreas acordadas.
-- Conserva cualquier área personalizada que la organización ya haya creado.
BEGIN;

ALTER TABLE public.cuestionario_versiones
  DROP CONSTRAINT IF EXISTS cuestionario_versiones_cantidad_preguntas_check;
ALTER TABLE public.cuestionario_versiones
  ADD CONSTRAINT cuestionario_versiones_cantidad_preguntas_check
  CHECK (cantidad_preguntas BETWEEN 1 AND 100);

ALTER TABLE public.cuestionario_preguntas
  DROP CONSTRAINT IF EXISTS cuestionario_preguntas_numero_check;
ALTER TABLE public.cuestionario_preguntas
  ADD CONSTRAINT cuestionario_preguntas_numero_check
  CHECK (numero BETWEEN 1 AND 100);

-- Ajusta solo las áreas base que siguen con su nombre original.
UPDATE public.cuestionario_areas_servicio AS area
SET nombre = 'Discipulado',
    descripcion = 'Enseñanza bíblica y acompañamiento para el crecimiento espiritual.'
WHERE area.codigo = 'ENS' AND area.nombre = 'Enseñanza y discipulado'
  AND NOT EXISTS (
    SELECT 1 FROM public.cuestionario_areas_servicio otra
    WHERE otra.organizacion_id = area.organizacion_id
      AND otra.id <> area.id AND otra.nombre = 'Discipulado'
  );

UPDATE public.cuestionario_areas_servicio AS area
SET nombre = 'Redes sociales',
    descripcion = 'Crear, preparar y organizar contenido para las redes de la organización.'
WHERE area.codigo = 'ADM' AND area.nombre = 'Multimedia y redes'
  AND NOT EXISTS (
    SELECT 1 FROM public.cuestionario_areas_servicio otra
    WHERE otra.organizacion_id = area.organizacion_id
      AND otra.id <> area.id AND otra.nombre = 'Redes sociales'
  );

-- Cocina no forma parte de las áreas acordadas; solo se desactiva si conserva
-- el nombre original de la plantilla. No se toca si el líder la personalizó.
UPDATE public.cuestionario_areas_servicio
SET activo = false
WHERE codigo = 'CUI' AND nombre = 'Cocina';

-- Agrega las áreas que no estaban en la plantilla anterior.
INSERT INTO public.cuestionario_areas_servicio
  (organizacion_id, codigo, nombre, descripcion, orden)
SELECT o.id, a.codigo, a.nombre, a.descripcion, a.orden
FROM public.organizaciones o
CROSS JOIN (VALUES
  ('CON', 'Consolidación y nuevos convertidos', 'Recibir, contactar y acompañar a las personas en sus primeros pasos en la iglesia.', 70),
  ('AYV', 'Ayunos y vigilias', 'Planificar y coordinar jornadas de ayuno, vigilias y oración.', 80),
  ('INT', 'Intercesión', 'Organizar reuniones, peticiones y tiempos de oración con discreción.', 90),
  ('DEC', 'Decoración y ambientación', 'Planificar, preparar y cuidar la ambientación de cultos y actividades.', 100),
  ('MUL', 'Multimedia y proyección', 'Preparar y manejar letras, presentaciones y recursos visuales.', 110)
) AS a(codigo, nombre, descripcion, orden)
WHERE NOT EXISTS (
  SELECT 1 FROM public.cuestionario_areas_servicio existente
  WHERE existente.organizacion_id = o.id
    AND (existente.codigo = a.codigo OR existente.nombre = a.nombre)
)
ON CONFLICT DO NOTHING;

NOTIFY pgrst, 'reload schema';
COMMIT;
