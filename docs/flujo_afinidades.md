# Coral: cuestionario de afinidad configurable

Cada organización cuenta con un cuestionario independiente de hasta 100 preguntas y áreas de servicio configurables. La plantilla actual tiene diez áreas con diez preguntas cada una: Coro y música, Evangelismo, Discipulado, Consolidación y nuevos convertidos, Ayunos y vigilias, Logística, Intercesión, Redes sociales, Decoración y ambientación, y Multimedia y proyección. El primer líder puede agregar, editar, ordenar o quitar preguntas y crear, editar o desactivar áreas. Secretaría, Tesorería y Liderazgo son cargos fijos de la directiva y no forman parte del cuestionario de afinidad.

El resultado ordena las áreas según los puntos de las respuestas. Es una sugerencia para conversar con el líder; no incorpora automáticamente al miembro a un grupo.

## Afinidades y subgrupos

Las respuestas puntúan el área de servicio correspondiente. Algunas preguntas permiten seleccionar varias tareas internas —por ejemplo, voces, instrumentos, sonido y montaje en Coro y música— para orientar la conversación con el encargado del área. La asignación final a un equipo sigue siendo una decisión de coordinación.

## Flujo

Al completar el cuestionario, Supabase calcula y guarda afinidades, porcentajes, nivel de confianza y una explicación. El joven ve los resultados ordenados. La asignación manual por parte del líder y la formación de grupos para una actividad son etapas posteriores.

## Revisión del líder

La pantalla de asignaciones muestra las evaluaciones completadas, las afinidades ordenadas y sus porcentajes. El líder puede mantener la sugerencia o elegir otra área activa de su organización. El cambio guarda el usuario responsable y la fecha. El joven puede ver el área vigente y la explicación desde «Mi área de servicio».

Los titulares de la mesa directiva se asignan manualmente. En los cargos con equipo automático, Coral añade a los miembros activos cuya afinidad principal coincide con la afinidad del cargo. El equipo se actualiza cuando un miembro completa el cuestionario o se activa en la organización.

La agrupación de jóvenes para una actividad aún es una etapa posterior: requiere una actividad y los cupos/roles que necesita.

## Dashboard después del cuestionario

Al finalizar la evaluación, el miembro vuelve al dashboard. El dashboard presenta las afinidades ordenadas, destaca el área vigente y enlaza a «Mi área de servicio» para ver la explicación. El inicio consulta evaluaciones completadas de la versión publicada más reciente y no vuelve a pedir el cuestionario al miembro que ya lo completó.

## Publicación segura de cambios al cuestionario

La migración `20261227_versionado_cuestionario_seguro.sql` añade códigos persistentes a preguntas y mantiene los pesos de afinidad en cada opción. Guardar una edición desde administración crea y publica una versión nueva en una sola operación; no modifica versiones ni resultados anteriores. Una evaluación en curso sigue leyendo su versión original y los nuevos intentos usan la última publicada.
