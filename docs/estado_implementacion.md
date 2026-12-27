# Estado de implementación de Coral

Este documento acompaña la lista completa de producto en `vision_producto_coral.md`.

## Regla de mantenimiento acordada

- Cuando un arreglo o cambio ya funciona y fue confirmado, se considera estable y no se vuelve a modificar sin una necesidad concreta o una petición explícita del usuario.
- Las mejoras nuevas deben hacerse en el área solicitada con el menor cambio posible; evitar refactorizar o alterar pantallas, rutas, consultas y permisos que ya funcionan.
- Antes de tocar una parte estable, revisar sus dependencias y el motivo específico del cambio. Después, comprobar el flujo afectado y señalar con claridad qué se verificó y qué no.
- No publicar una APK nueva hasta terminar y revisar el grupo de cambios pendiente.

## Implementado en el proyecto

- Registro, perfil del miembro y cuestionario de 60 preguntas.
- Afinidades automáticas, resultados para el miembro y revisión/asignación manual del líder.
- Organizaciones, solicitudes e invitaciones de ingreso.
- Suscripciones y panel de inicio.
- Panel comercial global del dueño: organizaciones y líder propietario, suscripción/vencimiento, conteo mensual de pagos confirmados, registro del pago de Bs 70, renovación mensual y revisión de solicitudes nuevas con aviso visual en el panel.
- Publicación versionada del cuestionario para conservar las evaluaciones anteriores.
- Panel del líder: consulta y búsqueda de miembros activos con rol y datos de contacto básicos.
- Panel del líder: directiva con cargos repetibles y tareas personalizables, titulares y ayudantes elegidos manualmente o por afinidad, plantilla de mesa directiva y equipos automáticos que se actualizan al completar cuestionarios.
- Tesorería: libro de ingresos y gastos en Bs, saldo acumulado, edición por titulares/ayudantes autorizados y consulta de solo lectura para la dirección, con auditoría de cambios.
- Secretaría: actas con horario y orden del día, seguimiento de informes faltantes por cargo, asistencia por miembro con motivo de ausencia, tareas vinculadas y firmas electrónicas manuscritas autenticadas en el PDF.
- Secretaría: cada titular puede corregir su informe mientras el acta está en borrador; al enviar un informe, se crea una notificación para Secretaría.
- Calendario general: actividades compartidas por fecha/hora para todos los miembros activos; titulares y apoyos de carteras pueden agendar, y el primer líder, Secretaría 1/2 o quien creó el evento pueden editarlo y registrar su resultado. Crear, reprogramar o cancelar genera una notificación en Coral y push Android si está configurado.
- Secretaría: cliente FCM y función Edge preparados para recordatorios de reuniones e informes pendientes. La entrega real en segundo plano requiere configurar el proyecto Firebase/APNs y programar la función según `docs/configurar_notificaciones_firebase.md`.
- Notificaciones: bandeja personal de tareas asignadas y avisos del coro, contador de pendientes dentro de Coral y envío push por Firebase. iOS nativo requiere APNs; como alternativa sin membresía Apple, se puede usar la versión web instalada en la pantalla de inicio en iOS 16.4 o posterior.
- Módulo del coro en progreso: registro de voz, lista por voz con foto y edad, cargos de director/subdirector, programación, edición y cancelación de ensayos, asistencia manual por ensayo, repertorio editable con letra/acordes/tonos, asignación de partes/estado de preparación y avisos publicados por dirección para los integrantes.
- Dirección del coral: la 1.ª y 2.ª directora conservan sus permisos actuales; la 3.ª gestiona integrantes, voces y solistas; la 4.ª coordina actividades, invitaciones y aniversario desde el calendario general. La plantilla evita duplicar cargos existentes.

## Trabajo pendiente de la lista

1. Completar el módulo del coro: asistencia QR, notificaciones automáticas de recordatorio, pistas y recursos de audio/video.
2. Panel del líder: estadísticas de la organización y actividades con roles requeridos, grupos equilibrados y confirmación de asistencia.
3. Seguimiento de asistencia, alertas y motivos de ausencia.
4. Grupos y chat por actividad.
5. Devocional, discipulado, peticiones, testimonios, insignias y acompañamiento a nuevos.
6. Fondo común, inventario, transporte y pagos de eventos.
7. Panel de liderazgo, mapa de evangelismo y biblioteca de recursos.

## Siguiente paso

Continuar con recordatorios automáticos de ensayos y canciones; dejar carga de pistas/audio/video para una fase posterior desde la app.
