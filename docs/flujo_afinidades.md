# Coral: primera versión de afinidades

Esta implementación presenta al joven seis afinidades ordenadas por porcentaje. Es una sugerencia para conversar con un líder; todavía no lo incorpora automáticamente a un grupo.

## Señales de afinidad

- Coro y música: preguntas 16 a 19 y elección de área en la 29.
- Evangelismo: preguntas 20 y 26, más la elección de área en la 29.
- Logística: preguntas 24 y 27, más la elección de área en la 29.
- Cultos familiares: preguntas 20, 21 y 25, más enseñanza u oración en la 29.
- Multimedia: pregunta 22 y elección de área en la 29.
- Cocina: pregunta 23 y actividades económicas en la 29.

La pregunta 29 tiene más peso porque expresa el área que el joven siente como llamado. La pregunta 18 permite marcar varios instrumentos y suma señales musicales por cada opción.

## Disponibilidad y madurez

La disponibilidad modula el porcentaje mediante días posibles (pregunta 1) y horas semanales (pregunta 15). La etapa de crecimiento modula el porcentaje mediante tiempo asistiendo (46), experiencia sirviendo (49) y disposición para servir (59). Estas señales reducen o aumentan la puntuación final; no bloquean la participación.

## Flujo

Al completar el cuestionario, Supabase calcula y guarda afinidades, porcentajes, nivel de confianza y una explicación. El joven ve los resultados ordenados. La asignación manual por parte del líder y la formación de grupos para una actividad son etapas posteriores.

## Revisión del líder

La pantalla de asignaciones muestra las evaluaciones completadas de la organización, la afinidad con mayor puntuación y el porcentaje. Propietario, administrador o líder puede mantener la sugerencia automática o elegir otra de las seis áreas. El cambio guarda el usuario responsable y fecha. El joven puede ver el área vigente y la explicación desde «Mi área de servicio».

Los titulares de la mesa directiva se asignan manualmente. En los cargos con equipo automático, Coral añade a los miembros activos cuya afinidad principal coincide con la afinidad del cargo. El equipo se actualiza cuando un miembro completa el cuestionario o se activa en la organización.

La agrupación de jóvenes para una actividad aún es una etapa posterior: requiere una actividad y los cupos/roles que necesita.

## Dashboard después del cuestionario

Al finalizar la evaluación, el miembro vuelve al dashboard. El dashboard presenta las seis afinidades ordenadas, destaca el área vigente y enlaza a «Mi área de servicio» para ver la explicación. El inicio consulta evaluaciones completadas de la versión publicada más reciente y no vuelve a pedir el cuestionario al miembro que ya lo completó.

## Publicación segura de cambios al cuestionario

La migración `20261227_versionado_cuestionario_seguro.sql` añade códigos persistentes a preguntas y mantiene los pesos de afinidad en cada opción. Guardar una edición desde administración crea y publica una versión nueva en una sola operación; no modifica versiones ni resultados anteriores. Una evaluación en curso sigue leyendo su versión original y los nuevos intentos usan la última publicada.
