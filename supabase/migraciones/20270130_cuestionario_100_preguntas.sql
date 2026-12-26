-- Publica una plantilla inicial de 100 preguntas en cada organización y en la
-- plantilla global. Las versiones previas se conservan para sus evaluaciones.
BEGIN;

CREATE TEMP TABLE coral_preguntas_100 (
  numero integer PRIMARY KEY,
  area_codigo text NOT NULL,
  texto text NOT NULL
) ON COMMIT DROP;

INSERT INTO coral_preguntas_100 (numero, area_codigo, texto) VALUES
-- Coro y música
(1,'ALB','¿En qué equipo del ministerio de alabanza te gustaría servir?'),
(2,'ALB','¿Has cantado antes en algún ministerio de alabanza en la iglesia?'),
(3,'ALB','¿Has sido vocalista principal o de apoyo?'),
(4,'ALB','¿Te gustaría dirigir un grupo del ministerio de alabanza?'),
(5,'ALB','¿Tocas algún instrumento musical?'),
(6,'ALB','¿Qué nivel tienes tocando un instrumento?'),
(7,'ALB','¿Te gustaría formar parte de un grupo de voces para cantar en los cultos?'),
(8,'ALB','¿Te gustaría formar parte de un grupo de músicos para los cultos?'),
(9,'ALB','¿Te interesa apoyar en el sonido durante los cultos o actividades?'),
(10,'ALB','¿Te gustaría ayudar a armar y guardar el sonido o la tarima para actividades al aire libre?'),
-- Evangelismo
(11,'EVA','¿En qué equipo de evangelismo te interesaría participar?'),
(12,'EVA','¿Te sientes cómodo invitando a alguien a una actividad de la iglesia?'),
(13,'EVA','¿Te gustaría conversar con personas de tu comunidad para compartirles un mensaje de fe?'),
(14,'EVA','¿En qué tipo de actividad comunitaria te interesaría participar?'),
(15,'EVA','¿Te gustaría apoyar campañas y actividades evangelísticas?'),
(16,'EVA','¿Te interesa compartir tu testimonio cuando el equipo lo considere apropiado?'),
(17,'EVA','¿Te gustaría acompañar a otros jóvenes en una visita de evangelismo?'),
(18,'EVA','¿Te interesa ayudar a preparar invitaciones y materiales para una salida evangelística?'),
(19,'EVA','¿Te gustaría apoyar en el primer contacto con alguien que se acerque a la iglesia?'),
(20,'EVA','¿Te interesa coordinar con Consolidación para enlazar a una persona después de su primer contacto con la iglesia?'),
-- Discipulado
(21,'ENS','¿En qué equipo de discipulado te gustaría colaborar?'),
(22,'ENS','¿Te interesa ayudar a preparar o compartir una enseñanza bíblica?'),
(23,'ENS','¿Te gustaría facilitar la conversación en un grupo pequeño de discipulado?'),
(24,'ENS','¿Te interesa acompañar personalmente a alguien en su crecimiento espiritual?'),
(25,'ENS','¿Te gustaría preparar o reunir materiales de estudio para el discipulado?'),
(26,'ENS','¿Te interesa dar seguimiento a la participación y avance del grupo?'),
(27,'ENS','¿Te sientes cómodo escuchando preguntas sobre la fe y buscando respuestas junto con el grupo?'),
(28,'ENS','¿Te gustaría ayudar a que los participantes nuevos se integren a un grupo de discipulado?'),
(29,'ENS','¿Te interesa coordinar con el encargado los temas y fechas de las reuniones de discipulado?'),
(30,'ENS','¿Te gustaría apoyar a un facilitador con la preparación y el desarrollo de una reunión?'),
-- Consolidación y nuevos convertidos
(31,'CON','¿En qué tarea de consolidación te gustaría colaborar?'),
(32,'CON','¿Te interesa recibir y dar la bienvenida a una persona que visita la iglesia por primera vez?'),
(33,'CON','¿Te gustaría comunicarte con una persona después de su primer contacto con la iglesia?'),
(34,'CON','¿Te sientes dispuesto a acompañar a una persona en sus primeras visitas a la iglesia?'),
(35,'CON','¿Te interesa escuchar las inquietudes de una persona nueva y orientarla con respeto?'),
(36,'CON','¿Te gustaría ayudar a conectar a una persona nueva con un grupo o área de servicio?'),
(37,'CON','¿Te interesa llevar un registro de los contactos y seguimientos que el equipo debe realizar?'),
(38,'CON','¿Te gustaría coordinar el seguimiento con Evangelismo y Discipulado?'),
(39,'CON','¿Te sientes cómodo recordando una visita o reunión a una persona que está empezando a congregarse?'),
(40,'CON','¿Te gustaría apoyar al encargado en la organización del equipo de consolidación?'),
-- Ayunos y vigilias
(41,'AYV','¿En qué tarea de Ayunos y vigilias te gustaría colaborar?'),
(42,'AYV','¿Has participado antes en la organización de un ayuno o una vigilia?'),
(43,'AYV','¿Te interesa ayudar a definir el propósito y los motivos de oración de una jornada?'),
(44,'AYV','¿Te gustaría buscar y proponer pasajes bíblicos o reflexiones para una vigilia?'),
(45,'AYV','¿Te interesa organizar el orden del programa de una vigilia?'),
(46,'AYV','¿Te gustaría coordinar los tiempos de oración junto con el equipo de Intercesión?'),
(47,'AYV','¿Te interesa preparar y compartir la información de fecha, hora y lugar de un ayuno o vigilia?'),
(48,'AYV','¿Te gustaría ayudar a recibir y orientar a las personas que llegan a una vigilia?'),
(49,'AYV','¿Te interesa coordinar con Logística los materiales y el espacio necesarios?'),
(50,'AYV','¿Te gustaría apoyar al encargado en la organización del equipo de Ayunos y vigilias?'),
-- Logística
(51,'LOG','¿En qué tareas de Logística te gustaría colaborar?'),
(52,'LOG','¿Has ayudado antes a preparar el espacio para una actividad de la iglesia?'),
(53,'LOG','¿Te gustaría ayudar a acomodar el lugar para que esté listo para los participantes?'),
(54,'LOG','¿Has ayudado a trasladar, ordenar o guardar materiales de una actividad?'),
(55,'LOG','¿Te interesa llevar un registro de los materiales que se usan y se guardan?'),
(56,'LOG','¿Te gustaría coordinar el traslado de personas o materiales?'),
(57,'LOG','¿Te interesa preparar una lista de materiales necesarios antes de una actividad?'),
(58,'LOG','¿Has ayudado a armar o desarmar equipos, muebles, carpas o tarimas?'),
(59,'LOG','Si falta un material o cambia el lugar de una actividad, ¿te gustaría ayudar al equipo a buscar una solución?'),
(60,'LOG','¿Te interesa coordinar con otras áreas para atender las necesidades de sus actividades?'),
-- Intercesión
(61,'INT','¿Te interesa ayudar a organizar reuniones de oración?'),
(62,'INT','¿Te sentirías cómodo recibiendo peticiones de oración y tratándolas con discreción?'),
(63,'INT','¿Te gustaría participar en turnos o cadenas de oración por personas, actividades o necesidades?'),
(64,'INT','¿Te interesa apoyar en oración durante cultos y otras actividades?'),
(65,'INT','¿Te gustaría acompañar en oración a personas que soliciten apoyo?'),
(66,'INT','¿Te interesa proponer motivos de oración y textos bíblicos para las reuniones?'),
(67,'INT','¿Te gustaría coordinar actividades de oración junto con el equipo de Ayunos y vigilias?'),
(68,'INT','¿Te interesa consultar, con permiso de la persona, cómo continúa una petición de oración?'),
(69,'INT','¿Te gustaría apoyar en oración antes y durante la preparación de una actividad?'),
(70,'INT','¿Te interesa ayudar a coordinar a las personas del equipo de Intercesión?'),
-- Redes sociales
(71,'ADM','¿Qué tipo de contenido te interesa crear para las redes sociales?'),
(72,'ADM','¿Te interesa redactar textos para publicaciones y anuncios?'),
(73,'ADM','¿Te gustaría tomar fotos durante cultos y actividades?'),
(74,'ADM','¿Te gustaría grabar o editar videos y clips?'),
(75,'ADM','¿Te interesa compartir contenido en vivo durante una actividad?'),
(76,'ADM','¿Te gustaría ayudar a organizar el calendario de publicaciones?'),
(77,'ADM','¿Te interesa preparar anuncios con la fecha, hora y lugar de las actividades?'),
(78,'ADM','¿Te gustaría preparar historias o testimonios para publicar, con autorización de las personas?'),
(79,'ADM','¿Te gustaría hacer o dirigir un podcast?'),
(80,'ADM','¿Te gustaría ser personal de apoyo en el área de Redes sociales?'),
-- Decoración y ambientación
(81,'DEC','¿Qué tareas de decoración te interesan?'),
(82,'DEC','¿Has ayudado antes a decorar un culto o una actividad?'),
(83,'DEC','¿Te gustaría colaborar en la planificación de la decoración según el tema de una actividad?'),
(84,'DEC','¿Te interesa preparar letreros, fondos o elementos decorativos a mano?'),
(85,'DEC','¿Te gustaría ayudar a distribuir y acomodar la decoración en el espacio?'),
(86,'DEC','¿Te interesa reutilizar materiales o proponer opciones económicas para decorar?'),
(87,'DEC','¿Te gustaría cuidar, ordenar y guardar los materiales de decoración después de usarlos?'),
(88,'DEC','¿Te sientes cómodo trabajando en equipo para preparar y retirar la decoración?'),
(89,'DEC','Si durante el montaje algo no resulta como estaba previsto, ¿cómo podrías apoyar?'),
(90,'DEC','¿Te gustaría asumir responsabilidad en la preparación de la decoración de una actividad?'),
-- Multimedia y proyección
(91,'MUL','¿Qué tareas de multimedia te interesan?'),
(92,'MUL','¿Has manejado antes un proyector, una computadora o una pantalla durante una actividad?'),
(93,'MUL','¿Te gustaría preparar las letras de canciones para proyectarlas durante un culto?'),
(94,'MUL','¿Te interesa preparar diapositivas con versículos, anuncios o temas de una actividad?'),
(95,'MUL','¿Podrías revisar antes de la actividad que las letras, imágenes y presentaciones estén listas y en orden?'),
(96,'MUL','¿Te gustaría manejar la proyección durante un culto o actividad?'),
(97,'MUL','Si algo no aparece o falla durante la proyección, ¿cómo apoyarías?'),
(98,'MUL','¿Te interesa organizar los archivos de canciones, imágenes y presentaciones para encontrarlos fácilmente?'),
(99,'MUL','¿Te gustaría coordinar con Música, Redes sociales u otras áreas para recibir el material que se debe proyectar?'),
(100,'MUL','¿Te gustaría asumir responsabilidad en multimedia y proyección durante una actividad?');

DO $$
DECLARE
  v_objetivo record;
  v_pregunta record;
  v_opciones jsonb;
  v_opcion jsonb;
  v_pregunta_id uuid;
  v_version_id uuid;
  v_version_num integer;
  v_orden smallint;
  v_codigo text;
  v_puntos integer;
BEGIN
  IF (SELECT count(*) FROM coral_preguntas_100) <> 100 THEN
    RAISE EXCEPTION 'La plantilla debe contener exactamente 100 preguntas.';
  END IF;

  FOR v_objetivo IN
    SELECT NULL::uuid AS organizacion_id
    UNION ALL
    SELECT id FROM public.organizaciones ORDER BY 1
  LOOP
    -- No crea otra copia si este SQL se vuelve a ejecutar.
    IF EXISTS (
      SELECT 1 FROM public.cuestionario_versiones v
      WHERE v.organizacion_id IS NOT DISTINCT FROM v_objetivo.organizacion_id
        AND v.estado = 'publicada' AND v.cantidad_preguntas = 100
        AND (SELECT count(*) FROM public.cuestionario_preguntas p WHERE p.version_id = v.id) = 100
    ) THEN
      CONTINUE;
    END IF;

    UPDATE public.cuestionario_versiones
    SET estado = 'retirada', publicada_en = COALESCE(publicada_en, now())
    WHERE organizacion_id IS NOT DISTINCT FROM v_objetivo.organizacion_id
      AND estado = 'publicada';

    SELECT COALESCE(max(numero_version), 0) + 1 INTO v_version_num
    FROM public.cuestionario_versiones;

    INSERT INTO public.cuestionario_versiones
      (organizacion_id, numero_version, nombre, estado, cantidad_preguntas, publicada_en)
    VALUES (v_objetivo.organizacion_id, v_version_num,
      CASE WHEN v_objetivo.organizacion_id IS NULL
        THEN 'Cuestionario Coral · 100 preguntas'
        ELSE 'Cuestionario de organización · 100 preguntas' END,
      'borrador', 100, NULL)
    RETURNING id INTO v_version_id;

    FOR v_pregunta IN SELECT * FROM coral_preguntas_100 ORDER BY numero LOOP
      v_codigo := lower(v_pregunta.area_codigo) || '_' ||
        lpad((((v_pregunta.numero - 1) % 10) + 1)::text, 2, '0');
      INSERT INTO public.cuestionario_preguntas
        (version_id, codigo, numero, bloque, texto, tipo, obligatoria, configuracion)
      VALUES (v_version_id, v_codigo, v_pregunta.numero, v_pregunta.area_codigo,
        v_pregunta.texto,
        CASE WHEN v_pregunta.numero IN (1, 11, 21, 31, 41, 51, 71, 81, 91)
          THEN 'seleccion_multiple' ELSE 'seleccion_unica' END,
        true, '{}'::jsonb)
      RETURNING id INTO v_pregunta_id;

      IF v_pregunta.numero IN (1, 11, 21, 31, 41, 51, 71, 81, 91) THEN
        v_opciones := CASE v_pregunta.area_codigo
          WHEN 'ALB' THEN '[{"texto":"Voces o canto","puntos":2},{"texto":"Instrumentos","puntos":2},{"texto":"Sonido","puntos":2},{"texto":"Montaje de sonido o tarima","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'EVA' THEN '[{"texto":"Invitación y contacto personal","puntos":2},{"texto":"Evangelismo en la comunidad","puntos":2},{"texto":"Testimonio y mensaje","puntos":2},{"texto":"Campañas evangelísticas","puntos":2},{"texto":"Primer contacto y enlace con Consolidación","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'ENS' THEN '[{"texto":"Enseñanza bíblica","puntos":2},{"texto":"Facilitar grupos pequeños","puntos":2},{"texto":"Acompañamiento personal","puntos":2},{"texto":"Preparar materiales de estudio","puntos":2},{"texto":"Seguimiento del grupo","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'CON' THEN '[{"texto":"Recibir y dar la bienvenida","puntos":2},{"texto":"Contactar después de la primera visita","puntos":2},{"texto":"Acompañar las primeras visitas","puntos":2},{"texto":"Conectar con la iglesia y sus grupos","puntos":2},{"texto":"Registrar y coordinar seguimientos","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'AYV' THEN '[{"texto":"Planificar ayunos y vigilias","puntos":2},{"texto":"Preparar el programa y las reflexiones","puntos":2},{"texto":"Coordinar los tiempos de oración","puntos":2},{"texto":"Informar y recibir participantes","puntos":2},{"texto":"Coordinar materiales y espacio","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'LOG' THEN '[{"texto":"Preparar espacios","puntos":2},{"texto":"Organizar materiales e inventario","puntos":2},{"texto":"Coordinar traslados","puntos":2},{"texto":"Armar y guardar equipos","puntos":2},{"texto":"Resolver necesidades durante actividades","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'INT' THEN '[{"texto":"Organizar reuniones de oración","puntos":2},{"texto":"Recibir peticiones con discreción","puntos":2},{"texto":"Coordinar turnos de oración","puntos":2},{"texto":"Apoyar actividades en oración","puntos":2},{"texto":"Acompañar y dar seguimiento a peticiones","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'ADM' THEN '[{"texto":"Afiches, invitaciones e imágenes","puntos":2},{"texto":"Textos y anuncios","puntos":2},{"texto":"Fotografías","puntos":2},{"texto":"Videos o contenido en vivo","puntos":2},{"texto":"Calendario de publicaciones","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'DEC' THEN '[{"texto":"Proponer ideas y temas","puntos":2},{"texto":"Preparar fondos, letreros o carteles","puntos":2},{"texto":"Decorar mesas y espacios","puntos":2},{"texto":"Colocar y retirar adornos","puntos":2},{"texto":"Reutilizar y guardar materiales","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
          WHEN 'MUL' THEN '[{"texto":"Proyectar letras de canciones","puntos":2},{"texto":"Proyectar versículos y presentaciones","puntos":2},{"texto":"Preparar diapositivas","puntos":2},{"texto":"Organizar archivos antes de una actividad","puntos":2},{"texto":"Apoyar con equipos multimedia","puntos":2},{"texto":"No estoy seguro todavía","puntos":0}]'::jsonb
        END;
      ELSIF v_pregunta.area_codigo = 'ALB' AND v_pregunta.numero = 6 THEN
        v_opciones := '[{"texto":"Principiante","puntos":3},{"texto":"Intermedio","puntos":4},{"texto":"Avanzado","puntos":5},{"texto":"Todavía no toco un instrumento","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'ALB' AND v_pregunta.numero = 2 THEN
        v_opciones := '[{"texto":"Sí, varias veces","puntos":5},{"texto":"Sí, alguna vez","puntos":4},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No por ahora","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'ALB' AND v_pregunta.numero = 3 THEN
        v_opciones := '[{"texto":"Sí, vocalista principal","puntos":5},{"texto":"Sí, vocalista de apoyo","puntos":4},{"texto":"Todavía no, pero me interesa","puntos":2},{"texto":"No por ahora","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'ALB' AND v_pregunta.numero = 5 THEN
        v_opciones := '[{"texto":"Sí, toco uno o más instrumentos","puntos":5},{"texto":"No, pero me gustaría aprender","puntos":2},{"texto":"No, no me interesa por ahora","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'EVA' AND v_pregunta.numero = 14 THEN
        v_opciones := '[{"texto":"Visitar hogares","puntos":5},{"texto":"Conversar en plazas o calles","puntos":5},{"texto":"Visitar la cárcel","puntos":5},{"texto":"Apoyar en una actividad comunitaria","puntos":5},{"texto":"No por ahora","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'ADM' AND v_pregunta.numero = 79 THEN
        v_opciones := '[{"texto":"Sí, me gustaría hacerlo o dirigirlo","puntos":5},{"texto":"Sí, con apoyo o capacitación","puntos":3},{"texto":"No por ahora","puntos":0}]'::jsonb;
      ELSIF v_pregunta.area_codigo = 'ADM' AND v_pregunta.numero = 80 THEN
        v_opciones := '[{"texto":"Sí","puntos":5},{"texto":"Sí, con orientación","puntos":3},{"texto":"No por ahora","puntos":0}]'::jsonb;
      ELSE
        v_opciones := '[{"texto":"Sí, puedo colaborar","puntos":5},{"texto":"Sí, con orientación o apoyo","puntos":3},{"texto":"No por ahora","puntos":0}]'::jsonb;
      END IF;

      v_orden := 0;
      FOR v_opcion IN SELECT value FROM jsonb_array_elements(v_opciones) LOOP
        v_orden := v_orden + 1;
        v_puntos := (v_opcion->>'puntos')::integer;
        INSERT INTO public.cuestionario_opciones
          (pregunta_id, codigo, texto, orden, puntuaciones, activa)
        VALUES (v_pregunta_id,
          'op_' || lpad(v_pregunta.numero::text, 3, '0') || '_' || v_orden::text,
          v_opcion->>'texto', v_orden,
          jsonb_build_object(v_pregunta.area_codigo, v_puntos), true);
      END LOOP;
    END LOOP;

    UPDATE public.cuestionario_versiones
    SET estado = 'publicada', publicada_en = now()
    WHERE id = v_version_id;
  END LOOP;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
