-- Sustituye respuestas genéricas por opciones que corresponden al tipo de
-- pregunta. Actualiza las opciones activas sin borrar IDs referenciados por
-- respuestas que ya se hayan guardado.
BEGIN;

CREATE TEMP TABLE coral_opciones_especificas (
  numero integer PRIMARY KEY,
  opciones jsonb NOT NULL
) ON COMMIT DROP;

INSERT INTO coral_opciones_especificas (numero, opciones) VALUES
(1, '[{"texto":"Voces o canto","puntos":2},{"texto":"Instrumentos","puntos":2},{"texto":"Sonido","puntos":2},{"texto":"Montaje de sonido o tarima","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(2, '[{"texto":"Sí, he cantado varias veces","puntos":5},{"texto":"Sí, he cantado alguna vez","puntos":4},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No me interesa por ahora","puntos":0}]'),
(3, '[{"texto":"Sí, he sido vocalista principal","puntos":5},{"texto":"Sí, he sido vocalista de apoyo","puntos":4},{"texto":"No todavía, pero me gustaría intentarlo","puntos":2},{"texto":"No me interesa por ahora","puntos":0}]'),
(4, '[{"texto":"Sí, me gustaría dirigir un grupo","puntos":5},{"texto":"Me gustaría hacerlo con acompañamiento","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(5, '[{"texto":"Sí, toco uno o más instrumentos","puntos":5},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No, no me interesa por ahora","puntos":0}]'),
(6, '[{"texto":"Principiante: estoy aprendiendo lo básico","puntos":3},{"texto":"Intermedio: puedo tocar varias canciones","puntos":4},{"texto":"Avanzado: puedo tocar con seguridad en un grupo","puntos":5},{"texto":"No toco ningún instrumento todavía","puntos":0}]'),
(7, '[{"texto":"Sí, quiero cantar en un grupo de voces","puntos":5},{"texto":"Sí, me interesa y quiero prepararme","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(8, '[{"texto":"Sí, ya puedo tocar en grupo","puntos":5},{"texto":"Sí, quiero aprender o practicar con el grupo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(9, '[{"texto":"Sí, ya tengo experiencia apoyando con sonido","puntos":5},{"texto":"Me interesa aprender a manejar el sonido","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(10, '[{"texto":"Sí, ya he ayudado a montar o guardar esos equipos","puntos":5},{"texto":"Puedo ayudar junto con el equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(11, '[{"texto":"Invitación y contacto personal","puntos":2},{"texto":"Evangelismo en la comunidad","puntos":2},{"texto":"Testimonio y mensaje","puntos":2},{"texto":"Campañas y actividades evangelísticas","puntos":2},{"texto":"Primer contacto y enlace con Consolidación","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(12, '[{"texto":"Sí, lo hago con frecuencia","puntos":5},{"texto":"Lo he hecho alguna vez","puntos":4},{"texto":"Todavía no, pero me gustaría intentarlo","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(13, '[{"texto":"Sí, puedo conversar con confianza","puntos":5},{"texto":"Sí, si voy acompañado por alguien del equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(14, '[{"texto":"Visitar hogares","puntos":5},{"texto":"Conversar en plazas o calles","puntos":5},{"texto":"Visitar la cárcel","puntos":5},{"texto":"Apoyar en una actividad comunitaria","puntos":5},{"texto":"No por ahora","puntos":0}]'),
(15, '[{"texto":"Sí, me gustaría ayudar a planificar y realizar campañas","puntos":5},{"texto":"Sí, puedo apoyar en las tareas que me asignen","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(16, '[{"texto":"Sí, puedo compartir mi testimonio","puntos":5},{"texto":"Sí, con preparación y acompañamiento","puntos":3},{"texto":"Prefiero apoyar en otra tarea","puntos":0}]'),
(17, '[{"texto":"Sí, puedo acompañar a otros en una visita","puntos":5},{"texto":"Sí, junto con alguien con experiencia","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(18, '[{"texto":"Puedo preparar invitaciones o materiales","puntos":5},{"texto":"Puedo ayudar a repartirlos","puntos":4},{"texto":"Puedo apoyar si me dan indicaciones","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(19, '[{"texto":"Sí, puedo recibir y saludar a la persona","puntos":5},{"texto":"Sí, puedo conversar y orientarla con apoyo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(20, '[{"texto":"Sí, puedo coordinar el enlace con Consolidación","puntos":5},{"texto":"Puedo entregar la información al encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(21, '[{"texto":"Enseñanza bíblica","puntos":2},{"texto":"Facilitar grupos pequeños","puntos":2},{"texto":"Acompañamiento personal","puntos":2},{"texto":"Preparar materiales de estudio","puntos":2},{"texto":"Seguimiento del grupo","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(22, '[{"texto":"Sí, ya he preparado o compartido enseñanzas","puntos":5},{"texto":"Puedo ayudar a preparar una enseñanza","puntos":4},{"texto":"Quiero aprender a hacerlo","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(23, '[{"texto":"Sí, puedo facilitar la conversación","puntos":5},{"texto":"Sí, con una guía del encargado","puntos":3},{"texto":"Quiero aprender primero","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(24, '[{"texto":"Sí, ya tengo experiencia acompañando a alguien","puntos":5},{"texto":"Sí, con orientación del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(25, '[{"texto":"Puedo crear o adaptar materiales de estudio","puntos":5},{"texto":"Puedo ordenar y preparar materiales existentes","puntos":4},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(26, '[{"texto":"Puedo llevar seguimiento y comunicar avances","puntos":5},{"texto":"Puedo apoyar usando una lista o registro","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(27, '[{"texto":"Sí, puedo escuchar e investigar respuestas con el grupo","puntos":5},{"texto":"Sí, buscando orientación del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(28, '[{"texto":"Sí, puedo ayudar a integrar a una persona nueva","puntos":5},{"texto":"Sí, junto con el facilitador del grupo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(29, '[{"texto":"Sí, puedo coordinar temas y fechas","puntos":5},{"texto":"Puedo ayudar a organizar esa información","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(30, '[{"texto":"Sí, puedo apoyar antes y durante la reunión","puntos":5},{"texto":"Puedo ayudar con tareas específicas","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(31, '[{"texto":"Recibir y dar la bienvenida","puntos":2},{"texto":"Contactar después de la primera visita","puntos":2},{"texto":"Acompañar las primeras visitas","puntos":2},{"texto":"Conectar con grupos de la iglesia","puntos":2},{"texto":"Registrar y coordinar seguimientos","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(32, '[{"texto":"Sí, me siento cómodo dando la bienvenida","puntos":5},{"texto":"Sí, con una orientación sobre qué decir","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(33, '[{"texto":"Sí, puedo llamar a la persona","puntos":5},{"texto":"Sí, puedo escribirle un mensaje respetuoso","puntos":4},{"texto":"Sí, con apoyo del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(34, '[{"texto":"Sí, puedo acompañarla en sus primeras visitas","puntos":5},{"texto":"Sí, junto con otra persona del equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(35, '[{"texto":"Sí, puedo escuchar y orientar con respeto","puntos":5},{"texto":"Puedo escuchar y consultar al encargado si hace falta","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(36, '[{"texto":"Sí, puedo ayudarle a encontrar un grupo adecuado","puntos":5},{"texto":"Puedo presentarla al encargado de un grupo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(37, '[{"texto":"Sí, puedo mantener un registro de los contactos","puntos":5},{"texto":"Puedo hacerlo usando un formato o lista","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(38, '[{"texto":"Sí, puedo coordinar el seguimiento entre esas áreas","puntos":5},{"texto":"Puedo comunicarme con ellas siguiendo indicaciones","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(39, '[{"texto":"Sí, puedo enviar un recordatorio acordado con la persona","puntos":5},{"texto":"Puedo hacerlo con orientación del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(40, '[{"texto":"Sí, puedo coordinar tareas del equipo","puntos":5},{"texto":"Puedo apoyar al encargado con la organización","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(41, '[{"texto":"Planificar ayunos y vigilias","puntos":2},{"texto":"Preparar programa y reflexiones","puntos":2},{"texto":"Coordinar tiempos de oración","puntos":2},{"texto":"Informar y recibir participantes","puntos":2},{"texto":"Coordinar materiales y espacio","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(42, '[{"texto":"Sí, he ayudado a organizarlos varias veces","puntos":5},{"texto":"Sí, he participado o ayudado alguna vez","puntos":4},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(43, '[{"texto":"Sí, puedo aportar motivos y ayudar a definir el propósito","puntos":5},{"texto":"Puedo hacerlo junto con el encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(44, '[{"texto":"Sí, puedo buscar y proponer pasajes o reflexiones","puntos":5},{"texto":"Puedo ayudar a buscarlos con orientación","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(45, '[{"texto":"Sí, puedo organizar el orden del programa","puntos":5},{"texto":"Puedo ayudar a prepararlo con el equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(46, '[{"texto":"Sí, puedo coordinar los tiempos con Intercesión","puntos":5},{"texto":"Puedo ayudar a coordinar siguiendo el programa","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(47, '[{"texto":"Puedo preparar y compartir el anuncio completo","puntos":5},{"texto":"Puedo ayudar a difundir la información","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(48, '[{"texto":"Sí, puedo recibir y orientar a los participantes","puntos":5},{"texto":"Sí, junto con alguien del equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(49, '[{"texto":"Sí, puedo coordinar esos requerimientos con Logística","puntos":5},{"texto":"Puedo ayudar a preparar la lista de requerimientos","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(50, '[{"texto":"Sí, puedo hacerme responsable de una tarea de organización","puntos":5},{"texto":"Puedo apoyar al encargado en las tareas que asigne","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(51, '[{"texto":"Preparar espacios","puntos":2},{"texto":"Organizar materiales e inventario","puntos":2},{"texto":"Coordinar traslados","puntos":2},{"texto":"Armar y guardar equipos","puntos":2},{"texto":"Resolver necesidades durante actividades","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(52, '[{"texto":"Sí, lo hago con frecuencia","puntos":5},{"texto":"Sí, lo he hecho alguna vez","puntos":4},{"texto":"Todavía no, pero quiero aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(53, '[{"texto":"Sí, puedo organizar el espacio según la actividad","puntos":5},{"texto":"Sí, trabajando junto con el equipo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(54, '[{"texto":"Sí, lo he hecho varias veces","puntos":5},{"texto":"Sí, alguna vez","puntos":4},{"texto":"No, pero puedo aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(55, '[{"texto":"Sí, puedo llevar un registro de entradas y salidas","puntos":5},{"texto":"Puedo hacerlo con una lista preparada","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(56, '[{"texto":"Puedo coordinar personas o materiales para el traslado","puntos":5},{"texto":"Puedo apoyar en la coordinación aunque no tenga vehículo","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(57, '[{"texto":"Sí, puedo preparar la lista antes de cada actividad","puntos":5},{"texto":"Puedo revisarla con el encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(58, '[{"texto":"Sí, tengo experiencia en montaje o desmontaje","puntos":5},{"texto":"No tengo experiencia, pero quiero aprender","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(59, '[{"texto":"Propondría una alternativa y la coordinaría con el equipo","puntos":5},{"texto":"Avisaría al encargado y seguiría sus indicaciones","puntos":3},{"texto":"Prefiero recibir una tarea concreta","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(60, '[{"texto":"Sí, puedo coordinar directamente las necesidades","puntos":5},{"texto":"Puedo ayudar a comunicarlas con apoyo del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(61, '[{"texto":"Sí, me gustaría ayudar a organizarlas","puntos":5},{"texto":"Sí, con orientación sobre cómo prepararlas","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(62, '[{"texto":"Sí, puedo recibirlas y mantener la confidencialidad","puntos":5},{"texto":"Sí, con orientación sobre el manejo discreto","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(63, '[{"texto":"Sí, puedo participar con regularidad","puntos":5},{"texto":"Sí, según mi disponibilidad","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(64, '[{"texto":"Sí, puedo apoyar durante esas actividades","puntos":5},{"texto":"Sí, cuando mi disponibilidad lo permita","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(65, '[{"texto":"Sí, puedo acompañar en oración","puntos":5},{"texto":"Sí, junto con alguien con experiencia","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(66, '[{"texto":"Sí, puedo proponer motivos y textos bíblicos","puntos":5},{"texto":"Me interesa aprender a prepararlos","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(67, '[{"texto":"Sí, puedo coordinar con Ayunos y vigilias","puntos":5},{"texto":"Sí, como apoyo de coordinación","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(68, '[{"texto":"Sí, puedo consultar con permiso y cuidar su privacidad","puntos":5},{"texto":"Sí, con orientación del encargado","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(69, '[{"texto":"Sí, puedo apoyar en oración antes y durante la preparación","puntos":5},{"texto":"Sí, cuando mi disponibilidad lo permita","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(70, '[{"texto":"Sí, me gustaría coordinar al equipo","puntos":5},{"texto":"Sí, como apoyo de coordinación","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(71, '[{"texto":"Afiches, invitaciones e imágenes","puntos":2},{"texto":"Textos, anuncios y descripciones","puntos":2},{"texto":"Fotografías","puntos":2},{"texto":"Videos o clips","puntos":2},{"texto":"Contenido en vivo","puntos":2},{"texto":"Ninguno por ahora","puntos":0}]'),
(72, '[{"texto":"Sí, puedo redactarlos","puntos":5},{"texto":"Sí, con una guía o revisión","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(73, '[{"texto":"Sí, ya tengo experiencia tomando fotos","puntos":5},{"texto":"Sí, quiero aprender a hacerlo mejor","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(74, '[{"texto":"Puedo grabar y editar videos","puntos":5},{"texto":"Me interesa aprender una de esas tareas","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(75, '[{"texto":"Sí, puedo compartir contenido en vivo","puntos":5},{"texto":"Sí, con apoyo de otra persona","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(76, '[{"texto":"Sí, puedo organizar fechas y publicaciones","puntos":5},{"texto":"Puedo ayudar a completar el calendario","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(77, '[{"texto":"Sí, puedo redactar anuncios con esos datos","puntos":5},{"texto":"Puedo prepararlos si el encargado revisa la información","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(78, '[{"texto":"Sí, puedo preparar historias con autorización","puntos":5},{"texto":"Sí, con orientación y autorización previa","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(79, '[{"texto":"Sí, me gustaría hacerlo o dirigirlo","puntos":5},{"texto":"Sí, con apoyo o capacitación","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(80, '[{"texto":"Sí, quiero apoyar al equipo","puntos":5},{"texto":"Sí, con orientación sobre las tareas","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(81, '[{"texto":"Proponer ideas y temas","puntos":2},{"texto":"Preparar fondos, letreros o carteles","puntos":2},{"texto":"Decorar mesas y espacios","puntos":2},{"texto":"Colocar y retirar adornos","puntos":2},{"texto":"Reutilizar y guardar materiales","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(82, '[{"texto":"Sí, varias veces","puntos":5},{"texto":"Sí, alguna vez","puntos":4},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(83, '[{"texto":"Sí, puedo aportar ideas para el tema","puntos":5},{"texto":"Sí, puedo trabajar siguiendo las indicaciones","puntos":4},{"texto":"Me gustaría aprender a planificarla","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(84, '[{"texto":"Sí, tengo experiencia preparándolos","puntos":5},{"texto":"Sí, con orientación del equipo","puntos":3},{"texto":"Me interesa aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(85, '[{"texto":"Sí, puedo acomodar los elementos","puntos":5},{"texto":"Sí, junto con otras personas","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(86, '[{"texto":"Sí, puedo proponer formas de reutilizar materiales","puntos":5},{"texto":"Me interesa aprender opciones económicas","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(87, '[{"texto":"Sí, puedo ordenar y guardar los materiales","puntos":5},{"texto":"Sí, con una lista o indicaciones","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(88, '[{"texto":"Sí, me siento cómodo trabajando en equipo","puntos":5},{"texto":"Sí, si tenemos tareas claras","puntos":3},{"texto":"Me gustaría intentarlo","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(89, '[{"texto":"Ayudaría a buscar una solución con el equipo","puntos":5},{"texto":"Consultaría al encargado antes de cambiar algo","puntos":4},{"texto":"Preferiría recibir una tarea concreta","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(90, '[{"texto":"Sí, podría coordinar una tarea","puntos":5},{"texto":"Sí, como parte del equipo","puntos":4},{"texto":"Me gustaría aprender primero","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(91, '[{"texto":"Proyectar letras de canciones","puntos":2},{"texto":"Proyectar versículos y presentaciones","puntos":2},{"texto":"Preparar diapositivas o material visual","puntos":2},{"texto":"Organizar archivos antes de una actividad","puntos":2},{"texto":"Apoyar con sonido o equipos multimedia","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'),
(92, '[{"texto":"Sí, varias veces","puntos":5},{"texto":"Sí, alguna vez","puntos":4},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(93, '[{"texto":"Sí, puedo prepararlas y revisarlas","puntos":5},{"texto":"Sí, con una lista e indicaciones","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(94, '[{"texto":"Sí, tengo experiencia preparando diapositivas","puntos":5},{"texto":"Sí, usando una plantilla o guía","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(95, '[{"texto":"Sí, puedo revisar que todo esté listo y ordenado","puntos":5},{"texto":"Sí, con apoyo de otra persona","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(96, '[{"texto":"Sí, puedo manejar la proyección durante la actividad","puntos":5},{"texto":"Sí, junto con alguien con experiencia","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(97, '[{"texto":"Buscaría una solución básica y avisaría al encargado","puntos":5},{"texto":"Pediría apoyo antes de cambiar algo","puntos":4},{"texto":"Preferiría instrucciones paso a paso","puntos":3},{"texto":"No por ahora","puntos":0}]'),
(98, '[{"texto":"Sí, puedo organizarlos para encontrarlos fácilmente","puntos":5},{"texto":"Sí, usando una estructura definida","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(99, '[{"texto":"Sí, puedo coordinar directamente con esas áreas","puntos":5},{"texto":"Sí, con apoyo del encargado","puntos":3},{"texto":"Me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'),
(100, '[{"texto":"Sí, podría coordinar una tarea de multimedia","puntos":5},{"texto":"Sí, como parte del equipo","puntos":4},{"texto":"Me gustaría aprender primero","puntos":2},{"texto":"No por ahora","puntos":0}]');

DO $$
DECLARE
  v_version record;
  v_seed record;
  v_pregunta record;
  v_opcion jsonb;
  v_orden smallint;
BEGIN
  IF (SELECT count(*) FROM coral_opciones_especificas) <> 100 THEN
    RAISE EXCEPTION 'Se esperaban opciones para las 100 preguntas.';
  END IF;

  FOR v_version IN
    SELECT id
    FROM public.cuestionario_versiones
    WHERE estado = 'publicada' AND cantidad_preguntas = 100
  LOOP
    UPDATE public.cuestionario_opciones opcion
    SET activa = false
    FROM public.cuestionario_preguntas pregunta
    WHERE opcion.pregunta_id = pregunta.id
      AND pregunta.version_id = v_version.id;

    FOR v_seed IN SELECT * FROM coral_opciones_especificas ORDER BY numero LOOP
      SELECT id, bloque INTO v_pregunta
      FROM public.cuestionario_preguntas
      WHERE version_id = v_version.id AND numero = v_seed.numero;
      IF NOT FOUND THEN CONTINUE; END IF;

      v_orden := 0;
      FOR v_opcion IN SELECT value FROM jsonb_array_elements(v_seed.opciones) LOOP
        v_orden := v_orden + 1;
        INSERT INTO public.cuestionario_opciones
          (pregunta_id, codigo, texto, orden, puntuaciones, activa)
        VALUES (
          v_pregunta.id,
          'rev_20270202_' || v_seed.numero::text || '_' || v_orden::text,
          v_opcion->>'texto',
          v_orden,
          jsonb_build_object(
            v_pregunta.bloque,
            COALESCE((v_opcion->>'puntos')::numeric, 0)
          ),
          true
        )
        ON CONFLICT (pregunta_id, orden) DO UPDATE
        SET texto = EXCLUDED.texto,
            activa = true;
      END LOOP;

      IF v_seed.numero = 5 THEN
        UPDATE public.cuestionario_opciones
        SET puntuaciones = jsonb_build_object(
          v_pregunta.bloque,
          CASE orden WHEN 1 THEN 5 WHEN 2 THEN 2 ELSE 0 END
        )
        WHERE pregunta_id = v_pregunta.id AND orden BETWEEN 1 AND 3;
      END IF;
    END LOOP;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
