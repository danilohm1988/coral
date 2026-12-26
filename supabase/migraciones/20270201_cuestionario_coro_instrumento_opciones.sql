-- Alinea las respuestas de Coro y música, pregunta 5, con la pregunta
-- sobre si el miembro toca un instrumento. Conserva los IDs de opciones.
BEGIN;

UPDATE public.cuestionario_opciones AS opcion
SET texto = CASE opcion.orden
      WHEN 1 THEN 'Sí, toco uno o más instrumentos'
      WHEN 2 THEN 'No, pero me gustaría aprender'
      WHEN 3 THEN 'No, no me interesa por ahora'
    END,
    puntuaciones = jsonb_build_object(
      'ALB', CASE opcion.orden WHEN 1 THEN 5 WHEN 2 THEN 2 ELSE 0 END
    )
FROM public.cuestionario_preguntas AS pregunta
JOIN public.cuestionario_versiones AS version
  ON version.id = pregunta.version_id
WHERE opcion.pregunta_id = pregunta.id
  AND pregunta.numero = 5
  AND pregunta.bloque = 'ALB'
  AND version.estado = 'publicada'
  AND version.cantidad_preguntas = 100
  AND opcion.orden BETWEEN 1 AND 3;

NOTIFY pgrst, 'reload schema';
COMMIT;
