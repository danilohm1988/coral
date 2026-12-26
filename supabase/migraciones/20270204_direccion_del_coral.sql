-- Sustituye el nombre genérico del área sin alterar preguntas ni resultados.
BEGIN;

UPDATE public.cuestionario_areas_servicio
SET nombre = 'Dirección del coral',
    descripcion = 'Coordinación de las directoras, líderes de músicos y líderes de alabanza.'
WHERE codigo = 'ALB'
  AND nombre = 'Coro y música';

UPDATE public.cuestionario_resultados
SET explicacion = replace(explicacion, 'Coro y música', 'Dirección del coral')
WHERE afinidad_codigo = 'ALB'
  AND explicacion LIKE '%Coro y música%';

NOTIFY pgrst, 'reload schema';
COMMIT;
