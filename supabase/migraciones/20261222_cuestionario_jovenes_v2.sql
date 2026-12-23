-- Coral: cuestionario para jóvenes (versión 2).
-- Ejecutar completo desde Supabase SQL Editor. La operación es atómica e idempotente
-- mientras no existan evaluaciones de la versión 2.
DO $$
DECLARE
  v_semilla jsonb := '[{"numero":1,"bloque":"disponibilidad","texto":"¿Qué días de la semana podés asistir a la iglesia o a actividades?","tipo":"seleccion_multiple","opciones":["Lunes","Martes","Miércoles","Jueves","Viernes","Sábado","Domingo"]},{"numero":2,"bloque":"disponibilidad","texto":"¿En qué horario podés mejor?","tipo":"seleccion_unica","opciones":["Mañana","Tarde","Noche","Solo fin de semana"]},{"numero":3,"bloque":"disponibilidad","texto":"¿Podés asistir a los ensayos del coro entre semana?","tipo":"seleccion_unica","opciones":["Sí siempre","A veces","Casi nunca","No"]},{"numero":4,"bloque":"disponibilidad","texto":"¿Podés asistir los domingos en la mañana al culto?","tipo":"seleccion_unica","opciones":["Sí","A veces","No"]},{"numero":5,"bloque":"disponibilidad","texto":"¿Podés asistir los domingos en la noche?","tipo":"seleccion_unica","opciones":["Sí","A veces","No"]},{"numero":6,"bloque":"disponibilidad","texto":"¿Estudiás o trabajás?","tipo":"seleccion_unica","opciones":["Solo estudio","Solo trabajo","Estudio y trabajo","Ninguno por ahora"]},{"numero":7,"bloque":"disponibilidad","texto":"¿En qué horario estudiás o trabajás?","tipo":"seleccion_unica","opciones":["Mañana","Tarde","Noche","Rotativo"]},{"numero":8,"bloque":"disponibilidad","texto":"¿Tu horario de estudio/trabajo cambia cada semana?","tipo":"seleccion_unica","opciones":["Sí, cambia","No, es fijo"]},{"numero":9,"bloque":"disponibilidad","texto":"¿Vivís lejos o cerca de la iglesia?","tipo":"seleccion_unica","opciones":["Muy cerca, voy caminando","Cerca, 10-15 min","Lejos, 30 min o más","Muy lejos, necesito transporte"]},{"numero":10,"bloque":"disponibilidad","texto":"¿Cómo te movés normalmente para llegar a la iglesia?","tipo":"seleccion_unica","opciones":["Caminando","Micro","Moto","Auto","Me llevan mis papás","Necesito que me recojan"]},{"numero":11,"bloque":"disponibilidad","texto":"¿Tenés permiso de tus papás para salir a actividades de la iglesia?","tipo":"seleccion_unica","opciones":["Sí, siempre","Sí, pero tengo que avisar","A veces me ponen horario","No, tengo que pedir permiso cada vez"]},{"numero":12,"bloque":"disponibilidad","texto":"¿Hasta qué hora te dejan salir en la noche?","tipo":"seleccion_unica","opciones":["Hasta las 8pm","Hasta las 9pm","Hasta las 10pm","Sin horario fijo"]},{"numero":13,"bloque":"disponibilidad","texto":"¿Podés participar en actividades de feriados y paseos?","tipo":"seleccion_unica","opciones":["Sí, casi siempre","Depende del día","Casi nunca"]},{"numero":14,"bloque":"disponibilidad","texto":"¿Podés quedarte después del culto para ayudar a ordenar, guardar cosas, etc.?","tipo":"seleccion_unica","opciones":["Sí","A veces","No, tengo que irme rápido"]},{"numero":15,"bloque":"disponibilidad","texto":"¿Cuántas horas a la semana podés dedicarle a servir en la iglesia de verdad?","tipo":"seleccion_unica","opciones":["1 hora","2-3 horas","4-5 horas","Más de 5 horas"]},{"numero":16,"bloque":"habilidades","texto":"¿Te gusta cantar?","tipo":"seleccion_unica","opciones":["Me encanta","Me gusta","Más o menos","No me gusta"]},{"numero":17,"bloque":"habilidades","texto":"¿Ya cantaste alguna vez en el coro o en público?","tipo":"seleccion_unica","opciones":["Sí, muchas veces","Sí, una que otra vez","Nunca, pero quiero probar","Nunca y me da vergüenza"]},{"numero":18,"bloque":"habilidades","texto":"¿Tocás algún instrumento?","tipo":"seleccion_multiple","opciones":["Guitarra","Piano-Teclado","Batería","Bajo","Otro","Ninguno, pero quiero aprender"]},{"numero":19,"bloque":"habilidades","texto":"¿Qué nivel tenés en ese instrumento?","tipo":"seleccion_unica","opciones":["Principiante","Medio","Avanzado","Profesional"]},{"numero":20,"bloque":"habilidades","texto":"¿Te gusta hablar en público, predicar o dar un testimonio?","tipo":"seleccion_unica","opciones":["Sí, me encanta","Sí, pero me da nervios","No, prefiero no hablar","Nunca lo hice"]},{"numero":21,"bloque":"habilidades","texto":"¿Te gusta enseñar a otros, por ejemplo a niños o a nuevos?","tipo":"seleccion_unica","opciones":["Sí","Más o menos","No"]},{"numero":22,"bloque":"habilidades","texto":"¿Te gusta el área de sonido, cámara, luces, proyector, redes sociales?","tipo":"seleccion_unica","opciones":["Sí, mucho","Me interesa aprender","No me llama"]},{"numero":23,"bloque":"habilidades","texto":"¿Te gusta cocinar o ayudar en la cocina para actividades?","tipo":"seleccion_unica","opciones":["Sí","A veces","No"]},{"numero":24,"bloque":"habilidades","texto":"¿Te gusta recibir a la gente nueva, saludar en la puerta, ser ujier?","tipo":"seleccion_unica","opciones":["Sí","Prefiero estar atrás","No"]},{"numero":25,"bloque":"habilidades","texto":"¿Te gusta orar por otros e interceder?","tipo":"seleccion_unica","opciones":["Sí, es lo que más me gusta","A veces","Casi nunca lo hago"]},{"numero":26,"bloque":"habilidades","texto":"¿Te gusta evangelizar en la calle, invitar gente, hablar de Jesús afuera?","tipo":"seleccion_unica","opciones":["Sí, sin miedo","Me da vergüenza pero quiero hacerlo","No, prefiero dentro de la iglesia"]},{"numero":27,"bloque":"habilidades","texto":"¿Te gusta organizar, hacer listas, coordinar gente, estar a cargo de algo?","tipo":"seleccion_unica","opciones":["Sí, soy organizador","Más o menos","No, prefiero que me digan qué hacer"]},{"numero":28,"bloque":"habilidades","texto":"¿Tenés algún otro talento que no pusimos? Decoracion, actuar, deportes, editar videos, etc.","tipo":"texto","opciones":[]},{"numero":29,"bloque":"habilidades","texto":"¿En qué área creés que Dios te está llamando a servir más?","tipo":"seleccion_unica","opciones":["Coro","Música","Evangelismo","Logística","Enseñanza","Multimedia","actividades economicas","Oración"]},{"numero":30,"bloque":"habilidades","texto":"¿En qué área te gustaría aprender aunque todavía no sepas nada?","tipo":"texto","opciones":[]},{"numero":31,"bloque":"temperamento","texto":"¿Te considerás más...?","tipo":"seleccion_unica","opciones":["Tímido","Normal","Extrovertido","Muy extrovertido"]},{"numero":32,"bloque":"temperamento","texto":"¿Preferís estar al frente o atrás?","tipo":"seleccion_unica","opciones":["Al frente, me gusta que me vean","Atrás, tranquilo","Donde me necesiten"]},{"numero":33,"bloque":"temperamento","texto":"¿Cuando llega alguien nuevo a la iglesia, vos qué hacés?","tipo":"seleccion_unica","opciones":["Voy y lo saludo","Espero que me hable","No me acerco"]},{"numero":34,"bloque":"temperamento","texto":"¿Cómo reaccionás cuando te corrigen?","tipo":"seleccion_unica","opciones":["Lo tomo bien y mejoro","Me molesta un rato pero lo acepto","Me ofendo y me alejo"]},{"numero":35,"bloque":"temperamento","texto":"¿Cuando hay un problema en el grupo, vos qué hacés?","tipo":"seleccion_unica","opciones":["Trato de arreglarlo","Me quedo callado","Me alejo del problema"]},{"numero":36,"bloque":"temperamento","texto":"¿Trabajás mejor solo o en equipo?","tipo":"seleccion_unica","opciones":["Solo","En equipo","En equipo chico de 2-3 personas"]},{"numero":37,"bloque":"temperamento","texto":"¿Te cuesta decir que no cuando te piden algo?","tipo":"seleccion_unica","opciones":["Sí, siempre digo que sí","A veces","No, digo que no tranquilo"]},{"numero":38,"bloque":"temperamento","texto":"¿Cuando estás bajo presión, qué te pasa?","tipo":"seleccion_unica","opciones":["Me concentro más","Me pongo nervioso","Me bloqueo","Me enojo"]},{"numero":39,"bloque":"temperamento","texto":"¿Sos puntual o llegás tarde siempre?","tipo":"seleccion_unica","opciones":["Soy puntual","Llego justo","Llego tarde casi siempre"]},{"numero":40,"bloque":"temperamento","texto":"¿Terminás lo que empezás o dejás las cosas a medias?","tipo":"seleccion_unica","opciones":["Siempre termino","A veces dejo a medias","Casi siempre dejo a medias"]},{"numero":41,"bloque":"temperamento","texto":"¿Te gusta seguir instrucciones o preferís inventar tu forma?","tipo":"seleccion_unica","opciones":["Me gusta que me digan paso a paso","Prefiero hacerlo a mi manera","Un poco de los dos"]},{"numero":42,"bloque":"temperamento","texto":"¿Cómo te sentís cuando te ponen a liderar un grupo?","tipo":"seleccion_unica","opciones":["Me gusta, me siento bien","Me da nervios pero lo hago","No me gusta, prefiero seguir"]},{"numero":43,"bloque":"temperamento","texto":"¿Sos más de hablar o de escuchar?","tipo":"seleccion_unica","opciones":["Hablar","Escuchar","Los dos igual"]},{"numero":44,"bloque":"temperamento","texto":"¿Qué te desanima más rápido?","tipo":"seleccion_unica","opciones":["Que me critiquen","Que nadie me tome en cuenta","Que no salgan las cosas","Que me dejen solo"]},{"numero":45,"bloque":"temperamento","texto":"¿Qué te motiva más a seguir sirviendo?","tipo":"seleccion_unica","opciones":["Que me feliciten","Ver que la gente cambia","Sentirme parte del grupo","Saber que estoy obedeciendo a Dios"]},{"numero":46,"bloque":"compromiso","texto":"¿Hace cuánto asistís a la iglesia?","tipo":"seleccion_unica","opciones":["Menos de 3 meses","3 a 6 meses","6 meses a 1 año","1 a 2 años","Más de 2 años"]},{"numero":47,"bloque":"compromiso","texto":"¿Ya aceptaste a Jesús en tu corazón?","tipo":"seleccion_unica","opciones":["Sí","Todavía no estoy seguro","No, pero quiero saber más"]},{"numero":48,"bloque":"compromiso","texto":"¿Ya te bautizaste?","tipo":"seleccion_unica","opciones":["Sí","No, pero quiero bautizarme","No, todavía no"]},{"numero":49,"bloque":"compromiso","texto":"¿Ya serviste antes en algo en la iglesia?","tipo":"seleccion_unica","opciones":["Sí, en varias cosas","Sí, en una cosa","No, nunca serví"]},{"numero":50,"bloque":"compromiso","texto":"¿Lees la Biblia por tu cuenta?","tipo":"seleccion_unica","opciones":["Todos los días","Varias veces a la semana","Una vez a la semana","Casi nunca"]},{"numero":51,"bloque":"compromiso","texto":"¿Orás por tu cuenta, fuera de la iglesia?","tipo":"seleccion_unica","opciones":["Todos los días","A veces","Solo cuando tengo problemas","Casi nunca"]},{"numero":52,"bloque":"compromiso","texto":"¿Tenés un devocional o tiempo con Dios en la semana?","tipo":"seleccion_unica","opciones":["Sí, todos los días","A veces","No, no sé cómo hacerlo"]},{"numero":53,"bloque":"compromiso","texto":"¿Estás en un discipulado o grupo pequeño?","tipo":"seleccion_unica","opciones":["Sí","No, pero quiero","No"]},{"numero":54,"bloque":"compromiso","texto":"¿Quién te discipula o te guía espiritualmente?","tipo":"seleccion_unica","opciones":["Un líder","Mi papá o mamá","Nadie todavía","Yo solo"]},{"numero":55,"bloque":"compromiso","texto":"¿Cómo está tu relación con tus papás en casa?","tipo":"seleccion_unica","opciones":["Buena","Más o menos","Mala","No vivo con ellos"]},{"numero":56,"bloque":"compromiso","texto":"¿Tenés alguna lucha o tentación que te cuesta vencer y querés ayuda?","tipo":"seleccion_unica","opciones":["Sí, quiero ayuda","Sí, pero me da vergüenza decirlo","No por ahora","Respuesta privada"]},{"numero":57,"bloque":"compromiso","texto":"¿Si te invitan a algo que no está bien, qué hacés?","tipo":"seleccion_unica","opciones":["Digo que no","Me cuesta decir que no","A veces cedo"]},{"numero":58,"bloque":"compromiso","texto":"¿Perdonás fácil o te cuesta perdonar?","tipo":"seleccion_unica","opciones":["Perdono rápido","Me cuesta pero perdono","Me cuesta mucho, guardo rencor"]},{"numero":59,"bloque":"compromiso","texto":"¿Creés que estás listo para servir en el coro o en un ministerio?","tipo":"seleccion_unica","opciones":["Sí, estoy listo","Creo que sí, con ayuda","Todavía no, necesito crecer más"]},{"numero":60,"bloque":"compromiso","texto":"¿Qué esperás de esta app y del coro? ¿Qué querés que cambie en tu vida este año?","tipo":"texto","opciones":[]}]'::jsonb;
  v_version_id uuid;
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.cuestionario_evaluaciones e
    JOIN public.cuestionario_versiones v ON v.id = e.version_id
    WHERE v.numero_version = 2
  ) THEN
    RAISE EXCEPTION 'La versión 2 ya tiene evaluaciones; no se modificó para conservar sus respuestas.';
  END IF;

  SELECT id INTO v_version_id
  FROM public.cuestionario_versiones
  WHERE numero_version = 2;

  IF v_version_id IS NULL THEN
    INSERT INTO public.cuestionario_versiones
      (numero_version, nombre, estado, cantidad_preguntas, publicada_en)
    VALUES (2, 'Cuestionario Coral para Jóvenes', 'borrador', 60, NULL)
    RETURNING id INTO v_version_id;
  ELSE
    UPDATE public.cuestionario_versiones
    SET nombre = 'Cuestionario Coral para Jóvenes', estado = 'borrador', publicada_en = NULL
    WHERE id = v_version_id;
  END IF;

  INSERT INTO public.cuestionario_preguntas
    (version_id, numero, bloque, texto, tipo, obligatoria, configuracion)
  SELECT v_version_id, q.numero, q.bloque, q.texto, q.tipo, true, '{}'::jsonb
  FROM jsonb_to_recordset(v_semilla) AS q(
    numero integer, bloque text, texto text, tipo text, opciones text[]
  )
  ON CONFLICT (version_id, numero) DO UPDATE SET
    bloque = EXCLUDED.bloque,
    texto = EXCLUDED.texto,
    tipo = EXCLUDED.tipo,
    obligatoria = EXCLUDED.obligatoria,
    configuracion = EXCLUDED.configuracion;

  UPDATE public.cuestionario_opciones o
  SET activa = false
  FROM public.cuestionario_preguntas p
  WHERE p.id = o.pregunta_id
    AND p.version_id = v_version_id;

  INSERT INTO public.cuestionario_opciones
    (pregunta_id, codigo, texto, orden, puntuaciones, activa)
  SELECT p.id,
         'P' || q.numero || '_' || opcion.orden,
         opcion.texto,
         opcion.orden::smallint,
         '{}'::jsonb,
         true
  FROM jsonb_to_recordset(v_semilla) AS q(
    numero integer, bloque text, texto text, tipo text, opciones text[]
  )
  JOIN public.cuestionario_preguntas p
    ON p.version_id = v_version_id AND p.numero = q.numero
  CROSS JOIN LATERAL unnest(q.opciones) WITH ORDINALITY AS opcion(texto, orden)
  ON CONFLICT (pregunta_id, codigo) DO UPDATE SET
    texto = EXCLUDED.texto,
    orden = EXCLUDED.orden,
    puntuaciones = EXCLUDED.puntuaciones,
    activa = true;

  UPDATE public.cuestionario_versiones
  SET estado = 'retirada', publicada_en = COALESCE(publicada_en, now())
  WHERE estado = 'publicada' AND id <> v_version_id;

  UPDATE public.cuestionario_versiones
  SET estado = 'publicada', publicada_en = COALESCE(publicada_en, now())
  WHERE id = v_version_id;
END $$;
