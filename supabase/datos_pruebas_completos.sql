SET session_replication_role = replica;

--
-- PostgreSQL database dump
--

-- \restrict hqwd1kl4RW3QpS5dPgRUg6GzHUSaje92tqcjEd92CLa6FYC27NWscBsfVO6fhgY

-- Dumped from database version 17.11
-- Dumped by pg_dump version 17.11

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: cuestionario_versiones; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."cuestionario_versiones" ("id", "numero_version", "nombre", "estado", "cantidad_preguntas", "publicada_en", "created_at") VALUES
	('d3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 1, 'Cuestionario Coral 1.0', 'borrador', 60, NULL, '2026-11-02 17:41:51.122204+00');


--
-- Data for Name: organizaciones; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."organizaciones" ("id", "nombre", "slug", "propietario_id", "estado", "created_at", "updated_at") VALUES
	('38869cb6-5edb-4abf-be65-b5b4de4ba0d6', 'Coral Organización de Prueba', 'coral-prueba-tecnica-664d48f5', '664d48f5-6dd1-4df7-96b1-a8968d1f91a0', 'activa', '2026-11-02 15:20:05.315199+00', '2026-11-02 15:20:05.315199+00'),
	('047cd5f9-0fe8-49c9-98b8-8af1af861174', 'Coral Segunda Organización de Prueba', 'coral-segunda-organizacion-prueba', 'cc0e1079-4e0e-48e5-b038-89e475306a78', 'activa', '2026-11-02 16:46:38.75476+00', '2026-11-02 16:46:38.75476+00');


--
-- Data for Name: organizacion_miembros; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."organizacion_miembros" ("id", "organizacion_id", "usuario_id", "estado", "incorporado_en", "created_at") VALUES
	('427c5103-e60f-4f60-b4ed-72f7ee6612e4', '38869cb6-5edb-4abf-be65-b5b4de4ba0d6', '664d48f5-6dd1-4df7-96b1-a8968d1f91a0', 'activo', '2026-11-02 15:20:05.315199+00', '2026-11-02 15:20:05.315199+00'),
	('ab49ee03-3fbe-472a-a2b4-b71da3d36948', '047cd5f9-0fe8-49c9-98b8-8af1af861174', 'cc0e1079-4e0e-48e5-b038-89e475306a78', 'activo', NULL, '2026-11-02 16:46:38.75476+00');


--
-- Data for Name: cuestionario_evaluaciones; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: cuestionario_preguntas; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."cuestionario_preguntas" ("id", "version_id", "numero", "bloque", "texto", "tipo", "obligatoria", "configuracion", "created_at") VALUES
	('05600b96-fdc1-49b3-b7e3-966421fdb62d', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 11, 'disponibilidad', '¿Puedes mantener un horario de participación constante?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('ae6d46c8-65bb-472f-baaf-0cad07dd8f0b', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 12, 'disponibilidad', '¿Desde cuándo podrías comenzar a participar?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('19be98c3-bd1f-40c1-ab31-e037a6ee2f0d', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 10, 'disponibilidad', '¿Qué modalidad de participación puedes realizar?', 'seleccion_multiple', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 2, 'disponibilidad', '¿Qué días de la semana tienes disponibilidad?', 'seleccion_multiple', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('93f76072-c01b-4f10-bafb-beb5b07be54e', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 5, 'disponibilidad', '¿Con cuánta anticipación necesitas conocer una actividad programada?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('a30d6aff-2fc5-4910-868b-b8df61aee9cb', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 8, 'disponibilidad', '¿Puedes participar en actividades que requieren preparación previa?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('0bd29436-0ca5-4591-92f9-4511da1d6178', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 6, 'disponibilidad', '¿Puedes participar en actividades con horarios previamente establecidos?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 4, 'disponibilidad', '¿Tienes disponibilidad durante los fines de semana?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('8068eda6-cc1d-4e81-803e-9433429d4b01', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 1, 'disponibilidad', '¿Cuántas horas semanales puedes dedicar a las actividades de Coral?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('bc673670-396a-4076-bcaf-adf447e77888', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 3, 'disponibilidad', '¿En qué horarios puedes participar habitualmente?', 'seleccion_multiple', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('e33ab243-977b-4593-837d-bfecc19282bf', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 9, 'disponibilidad', '¿Tienes disponibilidad para actividades extraordinarias ocasionales?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('94dfb8f9-966b-42d5-a9c4-3f7f6369f186', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 7, 'disponibilidad', '¿Con qué frecuencia cambia tu disponibilidad semanal?', 'seleccion_unica', true, '{}', '2026-11-02 17:45:04.413491+00'),
	('65de742c-1888-4cd2-814d-563cba0320df', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 20, 'habilidades', '¿Cómo verificas que una tarea esté correctamente terminada?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('e67b879b-799a-4b5e-a695-58e26c33df36', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 25, 'habilidades', '¿Qué tan cómodo te sientes siguiendo procedimientos establecidos?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('22171c73-f9ef-49cf-9ac1-6045bdaeeb80', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 26, 'habilidades', '¿Cómo actúas cuando detectas un error en una tarea?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('cf03b61a-a226-4138-9127-431378c1eda7', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 27, 'habilidades', '¿Qué facilidad tienes para coordinar actividades con otras personas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('2ceb2faa-8ce2-41f9-8982-bb898c59da03', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 17, 'habilidades', '¿Qué facilidad tienes para explicar instrucciones a otras personas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('420e04bb-cc02-4ede-bc84-0f5724f01f10', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 33, 'habilidades', '¿Qué tan cómodo te sientes dando apoyo o instrucciones a alguien?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('de2c9029-3402-40fd-9e3f-76f0e6f18ad8', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 31, 'habilidades', '¿Qué facilidad tienes para aprender mediante la práctica?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('52eaa11d-cc46-4b2d-b284-520ad345d3d7', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 34, 'habilidades', '¿En qué habilidad consideras que necesitas desarrollarte más?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('7a531a7b-4269-4ede-bb94-5e73621caa59', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 18, 'habilidades', '¿Cómo manejas varias tareas al mismo tiempo?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('0fbf221c-1995-4e62-8654-dfe4fb431995', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 15, 'habilidades', '¿Qué tan cómodo te sientes aprendiendo herramientas nuevas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('b6b6c294-e237-45d7-9a7e-1e7102c1a85f', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 13, 'habilidades', '¿Qué tipo de tareas se te facilita realizar?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('58b4edbb-5823-43a7-bece-26f6fbbff8c9', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 21, 'habilidades', '¿Qué tan cómodo te sientes tomando decisiones operativas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('e17a3f6c-7297-4b47-b4d5-6e80a704dc63', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 19, 'habilidades', '¿Qué experiencia tienes trabajando con otras personas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('9785edac-ab18-4532-93b7-5e1663354390', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 32, 'habilidades', '¿Cómo respondes ante una dificultad que requiere perseverancia?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('6c873895-603c-437f-96e7-3a6f9652a7df', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 24, 'habilidades', '¿Cómo manejas herramientas digitales para organizar tu trabajo?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('ffc6b64f-b518-48ee-a255-65bec258c520', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 28, 'habilidades', '¿Cómo administras el tiempo para cumplir tus tareas?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('d6cb8caa-c4e7-4497-b61f-047991b132de', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 30, 'habilidades', '¿Cómo manejas información que requiere cuidado y precisión?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('bf24e414-57c0-464c-8d85-c11cb25446dc', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 29, 'habilidades', '¿Qué tan cómodo te sientes trabajando de manera autónoma?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('517200cf-05bf-475f-8ec6-c8baa5bf2971', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 16, 'habilidades', '¿Cómo reaccionas cuando debes resolver un problema inesperado?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('e34c650c-b9af-4e52-8fb0-9dae31fc5ebc', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 23, 'habilidades', '¿Qué facilidad tienes para comunicar información importante?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('87d623d3-3c03-4be4-b04a-39ae4e21a677', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 22, 'habilidades', '¿Cómo te adaptas cuando cambian las prioridades?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('dafe21eb-c96e-445c-881e-bf108d519ace', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 14, 'habilidades', '¿Cómo organizas las tareas que tienes pendientes?', 'seleccion_unica', true, '{}', '2026-11-02 17:46:55.866067+00'),
	('0f95a43e-c4a6-4c74-abd1-395e9b3f894d', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 39, 'temperamento', '¿Cómo te comportas cuando debes trabajar con personas nuevas?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('b4f221bf-e447-4db4-9075-eee3989d9114', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 47, 'temperamento', '¿Qué actitud mantienes cuando trabajas en equipo?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('79aa7288-ecf7-4ff5-8bd1-b72a6310a0d8', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 46, 'temperamento', '¿Cómo manejas los momentos de frustración?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('7f71a02a-82ce-4b3e-9e9b-86e58077eb25', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 40, 'temperamento', '¿Cómo reaccionas ante cambios inesperados?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('66371d2a-514c-412a-a0b3-02e82feb143c', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 37, 'temperamento', '¿Cómo manejas los desacuerdos con otras personas?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('9218f3c9-ac7d-4ff2-b284-1ae3296faca9', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 38, 'temperamento', '¿Qué haces cuando una situación no resulta como esperabas?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('11348790-45b2-49d7-82de-22f627424882', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 48, 'temperamento', '¿Cómo reaccionas cuando debes salir de tu zona de comodidad?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('7e937aa6-748c-4e5c-a35b-2bd475dd8a25', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 42, 'temperamento', '¿Cómo manejas una tarea que requiere mucha paciencia?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('e839c256-1b30-4efa-9c1d-d41c7f4b3f93', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 41, 'temperamento', '¿Qué importancia das a escuchar antes de responder?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('d78f4a3a-c940-4c28-ab74-5a484902d90f', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 36, 'temperamento', '¿Cómo sueles actuar cuando recibes una crítica?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('13146afd-9bfe-4b0c-a095-c01081598e4d', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 44, 'temperamento', '¿Cómo sueles expresar tus emociones en el entorno de trabajo?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('e7d0d837-06ea-4880-9251-6e4b52612bb9', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 45, 'temperamento', '¿Cómo actúas cuando debes tomar una decisión difícil?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('6c81e18a-6b1e-4393-8eee-f809e4227d48', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 43, 'temperamento', '¿Cómo respondes cuando alguien necesita tu apoyo?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('eb75a5d3-59d7-4d65-9da5-3f38f3e8d1e3', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 35, 'temperamento', '¿Cómo reaccionas cuando trabajas bajo presión?', 'seleccion_unica', true, '{}', '2026-11-02 17:48:53.0077+00'),
	('90be014a-1548-44b7-b8ec-681c260d4994', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 57, 'compromiso', '¿Qué importancia das al respeto de las normas y acuerdos de Coral?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('d6349bc4-bc82-4d4a-ac0a-7ebc7485a4cb', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 56, 'compromiso', '¿Cómo mantienes tu participación cuando aparecen dificultades?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('19dca846-f637-4858-a99c-d2b45ffce2b9', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 52, 'compromiso', '¿Qué haces cuando no puedes cumplir una actividad acordada?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('732853d6-4f89-4d3d-808d-8034414f0c0f', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 55, 'compromiso', '¿Qué tan dispuesto estás a recibir retroalimentación sobre tu participación?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('1cbba18e-533f-46c1-b92d-8641dea1634a', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 50, 'compromiso', '¿Qué importancia tiene para ti cumplir los compromisos asumidos?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('20b52ff2-bcb6-4267-809c-d8bba25ac14c', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 51, 'compromiso', '¿Cómo actúas cuando una responsabilidad depende de ti?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('ace9346e-9fcd-436c-88e7-a39ed6ad6876', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 59, 'compromiso', '¿Qué disposición tienes para asumir nuevas responsabilidades?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('ac8da13b-882c-4d3f-aa9b-572168266220', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 54, 'compromiso', '¿Cómo contribuyes al cumplimiento de los objetivos del equipo?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('6bbe732d-0fd0-4040-aef3-b533f8fac864', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 53, 'compromiso', '¿Qué disposición tienes para aprender y mejorar dentro de Coral?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('c7454c2d-6ca4-4767-a860-2823650e952a', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 58, 'compromiso', '¿Cómo actuarías si observas que un compromiso del equipo no se está cumpliendo?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('b236859a-67f9-4cc1-a03c-a113307e9d16', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 49, 'compromiso', '¿Qué te motiva a participar en Coral?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00'),
	('3109d952-a02e-4884-a98a-761bef88f038', 'd3fd1bff-e43f-4cd4-9d4d-05d8fe61daf5', 60, 'compromiso', '¿Cómo imaginas tu participación y crecimiento dentro de Coral?', 'seleccion_unica', true, '{}', '2026-11-02 17:50:23.104566+00');


--
-- Data for Name: cuestionario_opciones; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."cuestionario_opciones" ("id", "pregunta_id", "codigo", "texto", "orden", "puntuaciones", "activa") VALUES
	('4ffad7f0-ddc9-4a38-825f-9c20b955ef84', '8068eda6-cc1d-4e81-803e-9433429d4b01', 'H1', 'Menos de 4 horas', 1, '{}', true),
	('83834122-2f82-4b1a-b309-56848a2295fc', '8068eda6-cc1d-4e81-803e-9433429d4b01', 'H2', 'Entre 4 y 6 horas', 2, '{}', true),
	('0529a29f-0954-4d7f-9d3d-ee7bdaf34585', '8068eda6-cc1d-4e81-803e-9433429d4b01', 'H3', 'Entre 7 y 10 horas', 3, '{}', true),
	('30afbf71-7f5d-4a5a-9ad9-3b90919c0cd5', '8068eda6-cc1d-4e81-803e-9433429d4b01', 'H4', 'Entre 11 y 15 horas', 4, '{}', true),
	('8cd2d630-c67f-402f-8558-5f66e349dab5', '8068eda6-cc1d-4e81-803e-9433429d4b01', 'H5', 'Más de 15 horas', 5, '{}', true),
	('d8729283-a79d-4435-b580-8609aa02318e', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D1', 'Lunes', 1, '{}', true),
	('4728e01c-4f80-47e0-b3b4-a540e321d0df', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D2', 'Martes', 2, '{}', true),
	('138803e1-3a7b-46f3-b93c-54756960975a', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D3', 'Miércoles', 3, '{}', true),
	('a26a5e0c-970c-4c61-b8fe-12ebb2e67f3a', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D4', 'Jueves', 4, '{}', true),
	('f542d009-fe08-4328-ade6-6e7a197914ff', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D5', 'Viernes', 5, '{}', true),
	('be83fa30-0eb4-4813-8608-c712e64f887b', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D6', 'Sábado', 6, '{}', true),
	('dc0f1f7a-4f57-4d61-a26e-b089b4bb48a8', 'a0783b86-e207-49ef-9f1c-d5ad2a43cc8f', 'D7', 'Domingo', 7, '{}', true),
	('8f19de31-5f2c-4e59-951b-1845ad0e0048', 'bc673670-396a-4076-bcaf-adf447e77888', 'T1', 'Mañana', 1, '{}', true),
	('4b77caf1-b41a-4c8a-84dd-705a96754594', 'bc673670-396a-4076-bcaf-adf447e77888', 'T2', 'Tarde', 2, '{}', true),
	('e73a29c3-fc65-48ee-975c-bc932d5e4580', 'bc673670-396a-4076-bcaf-adf447e77888', 'T3', 'Noche', 3, '{}', true),
	('b4821ef4-5629-448f-8f82-33935ce8a94f', 'bc673670-396a-4076-bcaf-adf447e77888', 'T4', 'Horarios variables', 4, '{}', true),
	('7456f287-9d23-4558-a0c3-36c51579bb0d', '47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'F1', 'Sí, ambos días', 1, '{}', true),
	('31da1d43-df5c-4ad3-9ce9-b58908a75ffa', '47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'F2', 'Solo sábado', 2, '{}', true),
	('5fb51bc3-fbd0-4f71-90db-f5028ca6c044', '47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'F3', 'Solo domingo', 3, '{}', true),
	('0eec6429-7b53-4241-b4e7-306eb8a5a322', '47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'F4', 'Ocasionalmente', 4, '{}', true),
	('5eecd4d0-edde-40ef-83ba-f46c419072c7', '47e4f94e-e8e9-4735-ac21-8e3a0e402263', 'F5', 'No', 5, '{}', true),
	('d776d6ba-bc28-4820-99e6-33ce3bcda272', '93f76072-c01b-4f10-bafb-beb5b07be54e', 'A1', 'El mismo día', 1, '{}', true),
	('194e6e6e-7724-411c-bc9f-7f0ec19fa37d', '93f76072-c01b-4f10-bafb-beb5b07be54e', 'A2', 'Con 1 o 2 días', 2, '{}', true),
	('d69bb884-5a38-4767-906a-a58dac023e2f', '93f76072-c01b-4f10-bafb-beb5b07be54e', 'A3', 'Con 3 a 5 días', 3, '{}', true),
	('19f871b3-b627-4669-8139-b3b699e20ba3', '93f76072-c01b-4f10-bafb-beb5b07be54e', 'A4', 'Con una semana o más', 4, '{}', true),
	('8e937484-d09f-44f0-b001-3f70180adeca', '0bd29436-0ca5-4591-92f9-4511da1d6178', 'E1', 'Sí, sin inconvenientes', 1, '{}', true),
	('e5593c3b-8452-4485-be50-8242cf15395d', '0bd29436-0ca5-4591-92f9-4511da1d6178', 'E2', 'Sí, si recibo aviso previo', 2, '{}', true),
	('4550320b-0fc7-4a8a-9634-bd49557ef8d1', '0bd29436-0ca5-4591-92f9-4511da1d6178', 'E3', 'Depende de la actividad', 3, '{}', true),
	('7723c2c2-e0d5-4567-8e72-0a78020f189f', '0bd29436-0ca5-4591-92f9-4511da1d6178', 'E4', 'No habitualmente', 4, '{}', true),
	('a795cbfb-de33-483e-bc20-d9bccbb75d3c', '94dfb8f9-966b-42d5-a9c4-3f7f6369f186', 'C1', 'Casi nunca cambia', 1, '{}', true),
	('fed52caa-1198-4c40-a2af-6d98a1f8628e', '94dfb8f9-966b-42d5-a9c4-3f7f6369f186', 'C2', 'Cambia ocasionalmente', 2, '{}', true),
	('8c6b27de-8487-446a-834b-4eacf8979267', '94dfb8f9-966b-42d5-a9c4-3f7f6369f186', 'C3', 'Cambia con frecuencia', 3, '{}', true),
	('db5ae64d-5940-45b1-b215-597ca5db5513', '94dfb8f9-966b-42d5-a9c4-3f7f6369f186', 'C4', 'Es muy variable', 4, '{}', true),
	('1c1709e3-3e97-4819-8882-1e03c23e7bbc', 'a30d6aff-2fc5-4910-868b-b8df61aee9cb', 'P1', 'Sí, puedo prepararme con anticipación', 1, '{}', true),
	('2f67efe6-4a01-4f21-9005-810276003e5b', 'a30d6aff-2fc5-4910-868b-b8df61aee9cb', 'P2', 'Sí, si la preparación es breve', 2, '{}', true),
	('514e1ac6-9014-425d-9fb4-9b2f573f3dc6', 'a30d6aff-2fc5-4910-868b-b8df61aee9cb', 'P3', 'Depende del tiempo requerido', 3, '{}', true),
	('eb15060f-4678-4cbc-8856-50c2fde58fc3', 'a30d6aff-2fc5-4910-868b-b8df61aee9cb', 'P4', 'No actualmente', 4, '{}', true),
	('c7be3d2c-29f3-4144-9355-d5b7e33c7066', 'e33ab243-977b-4593-837d-bfecc19282bf', 'X1', 'Sí, habitualmente', 1, '{}', true),
	('31c9c028-aba3-4c50-be86-983c5ce81cd7', 'e33ab243-977b-4593-837d-bfecc19282bf', 'X2', 'Sí, con aviso previo', 2, '{}', true),
	('27519bfc-c5f5-4a38-866e-427de462cd33', 'e33ab243-977b-4593-837d-bfecc19282bf', 'X3', 'Solo en ocasiones puntuales', 3, '{}', true),
	('e5ad677a-e238-4c70-95da-6d604367a8d0', 'e33ab243-977b-4593-837d-bfecc19282bf', 'X4', 'No', 4, '{}', true),
	('fa55add2-ee18-402e-a0c0-22d76f0f8749', '19be98c3-bd1f-40c1-ab31-e037a6ee2f0d', 'M1', 'Presencial', 1, '{}', true),
	('93c1967d-c9c7-4ed6-a131-f9fd9b2884b1', '19be98c3-bd1f-40c1-ab31-e037a6ee2f0d', 'M2', 'Remota o virtual', 2, '{}', true),
	('3a247812-c929-4c5a-808e-829fc06fb019', '19be98c3-bd1f-40c1-ab31-e037a6ee2f0d', 'M3', 'Híbrida', 3, '{}', true),
	('a5df4936-def0-47bf-8454-a214154ed186', '19be98c3-bd1f-40c1-ab31-e037a6ee2f0d', 'M4', 'Según la actividad', 4, '{}', true),
	('b91cba2c-214b-4372-a463-149893bc2c62', '05600b96-fdc1-49b3-b7e3-966421fdb62d', 'K1', 'Sí, puedo mantenerlo', 1, '{}', true),
	('96b1b2c4-eed6-4bb3-b19e-9daf7d0a6757', '05600b96-fdc1-49b3-b7e3-966421fdb62d', 'K2', 'Generalmente, con algunos cambios', 2, '{}', true),
	('68f1ef6a-c408-4827-9d63-879fb623ed6f', '05600b96-fdc1-49b3-b7e3-966421fdb62d', 'K3', 'Depende de la semana', 3, '{}', true),
	('4505c1bb-277c-4bdd-91b7-53316f3ea004', '05600b96-fdc1-49b3-b7e3-966421fdb62d', 'K4', 'No por ahora', 4, '{}', true),
	('a34da363-362a-4710-b524-40022198776e', 'ae6d46c8-65bb-472f-baaf-0cad07dd8f0b', 'I1', 'Inmediatamente', 1, '{}', true),
	('367e9c5e-9916-44c2-8463-d31d4ed2334d', 'ae6d46c8-65bb-472f-baaf-0cad07dd8f0b', 'I2', 'Dentro de una semana', 2, '{}', true),
	('9967806e-f19e-4f31-9067-dd3f124c94e2', 'ae6d46c8-65bb-472f-baaf-0cad07dd8f0b', 'I3', 'Dentro de 2 a 4 semanas', 3, '{}', true),
	('a14ae0b8-3465-49e2-ab7c-e1a9045eae32', 'ae6d46c8-65bb-472f-baaf-0cad07dd8f0b', 'I4', 'En una fecha posterior por coordinar', 4, '{}', true),
	('a9eadcbd-e594-497d-8d7b-ed0b129888f7', 'b6b6c294-e237-45d7-9a7e-1e7102c1a85f', 'H13A', 'Tareas prácticas y de ejecución', 1, '{}', true),
	('89fab03c-d865-4bb9-a8c5-adc760c2694d', 'b6b6c294-e237-45d7-9a7e-1e7102c1a85f', 'H13B', 'Tareas de organización y planificación', 2, '{}', true),
	('2bf7eb58-c8cd-4b9c-9276-7f0fdd6978a1', 'b6b6c294-e237-45d7-9a7e-1e7102c1a85f', 'H13C', 'Tareas de comunicación y apoyo', 3, '{}', true),
	('861f0280-30f8-48b0-b28f-58848dd34642', 'b6b6c294-e237-45d7-9a7e-1e7102c1a85f', 'H13D', 'Tareas de análisis y resolución', 4, '{}', true),
	('d0ba3a81-2f4a-4d3f-8dca-335ec9e01bfd', 'dafe21eb-c96e-445c-881e-bf108d519ace', 'H14A', 'Establezco prioridades y un plan', 1, '{}', true),
	('93f3d419-aaff-468b-906e-95ebaadd1ea3', 'dafe21eb-c96e-445c-881e-bf108d519ace', 'H14B', 'Resuelvo primero lo más urgente', 2, '{}', true),
	('03c02c2b-5603-4b5b-9fc7-124e8eefb54b', 'dafe21eb-c96e-445c-881e-bf108d519ace', 'H14C', 'Organizo las tareas según el tiempo disponible', 3, '{}', true),
	('93f47cb0-1e89-4f96-bb44-1c3dd70946dd', 'dafe21eb-c96e-445c-881e-bf108d519ace', 'H14D', 'Voy organizándolas conforme avanzan', 4, '{}', true),
	('2a806445-f92f-4720-a7b0-6a063b09394a', '0fbf221c-1995-4e62-8654-dfe4fb431995', 'H15A', 'Me resulta fácil y disfruto aprenderlas', 1, '{}', true),
	('6547aea5-7590-40a1-ad5e-be7518a440c5', '0fbf221c-1995-4e62-8654-dfe4fb431995', 'H15B', 'Aprendo con práctica y orientación', 2, '{}', true),
	('56d1af41-31c1-4d1f-bc87-f94cea93cabf', '0fbf221c-1995-4e62-8654-dfe4fb431995', 'H15C', 'Necesito tiempo para familiarizarme', 3, '{}', true),
	('e71459df-57a0-47a8-b65a-ef869308b25b', '0fbf221c-1995-4e62-8654-dfe4fb431995', 'H15D', 'Prefiero utilizar herramientas conocidas', 4, '{}', true),
	('32d413cd-626c-480b-ba84-f45d54675d1c', '517200cf-05bf-475f-8ec6-c8baa5bf2971', 'H16A', 'Analizo la situación antes de actuar', 1, '{}', true),
	('4371aa36-0a05-4e9d-a9c4-f90a2d91d130', '517200cf-05bf-475f-8ec6-c8baa5bf2971', 'H16B', 'Busco alternativas y pruebo soluciones', 2, '{}', true),
	('15b2d957-18dc-4de3-a1be-d9c589d8a2ff', '517200cf-05bf-475f-8ec6-c8baa5bf2971', 'H16C', 'Pido orientación para resolverlo', 3, '{}', true),
	('28fb0c7c-16bd-4d1c-8f59-4aede4f09d99', '517200cf-05bf-475f-8ec6-c8baa5bf2971', 'H16D', 'Actúo de inmediato según mi experiencia', 4, '{}', true),
	('233a7bd9-a42a-4424-bfd1-60691e7a11a8', '2ceb2faa-8ce2-41f9-8982-bb898c59da03', 'H17A', 'Explico con claridad y ejemplos', 1, '{}', true),
	('6c80d126-d55a-4c3b-a59d-2aab5601fdd0', '2ceb2faa-8ce2-41f9-8982-bb898c59da03', 'H17B', 'Explico paso a paso', 2, '{}', true),
	('93c0d0bb-3e6e-4e8c-85be-23c5e117193e', '2ceb2faa-8ce2-41f9-8982-bb898c59da03', 'H17C', 'Prefiero demostrar cómo se hace', 3, '{}', true),
	('c30593cf-ff90-4ac0-87ed-c1272e36c14a', '2ceb2faa-8ce2-41f9-8982-bb898c59da03', 'H17D', 'Necesito apoyo para explicar instrucciones', 4, '{}', true),
	('141fcf5e-7d90-4667-9eb9-28b6a9b855f3', '7a531a7b-4269-4ede-bb94-5e73621caa59', 'H18A', 'Priorizo y avanzo de forma organizada', 1, '{}', true),
	('802fac4d-0724-4854-b7cb-c74d37908153', '7a531a7b-4269-4ede-bb94-5e73621caa59', 'H18B', 'Alterno entre tareas según su urgencia', 2, '{}', true),
	('738c25bb-5df2-4e70-8285-050d153e15b9', '7a531a7b-4269-4ede-bb94-5e73621caa59', 'H18C', 'Me concentro en una tarea a la vez', 3, '{}', true),
	('d4480e05-662b-4404-befd-b910cf977411', '7a531a7b-4269-4ede-bb94-5e73621caa59', 'H18D', 'Necesito ayuda para organizar varias tareas', 4, '{}', true),
	('558bbea8-f69a-483a-8574-7c569321912c', 'e17a3f6c-7297-4b47-b4d5-6e80a704dc63', 'H19A', 'Tengo amplia experiencia colaborando', 1, '{}', true),
	('e25809a8-eab0-4b9d-96ba-640785142c6b', 'e17a3f6c-7297-4b47-b4d5-6e80a704dc63', 'H19B', 'He trabajado en equipos pequeños', 2, '{}', true),
	('99e1d24a-5ee0-460a-a7db-964fc8d008ba', 'e17a3f6c-7297-4b47-b4d5-6e80a704dc63', 'H19C', 'Tengo poca experiencia, pero disposición', 3, '{}', true),
	('b605c7cc-6c30-407b-9781-adae9547bde5', 'e17a3f6c-7297-4b47-b4d5-6e80a704dc63', 'H19D', 'Prefiero trabajar individualmente', 4, '{}', true),
	('c263a821-ae08-4dc8-b37b-b3679dd885be', '65de742c-1888-4cd2-814d-563cba0320df', 'H20A', 'Reviso cada detalle y verifico el resultado', 1, '{}', true),
	('87a24ffa-b1e4-4477-9aa5-48dde81f6d32', '65de742c-1888-4cd2-814d-563cba0320df', 'H20B', 'Compruebo que se cumplan los requisitos', 2, '{}', true),
	('326cb7aa-8240-45f0-b4e9-f7f979c5ea0b', '65de742c-1888-4cd2-814d-563cba0320df', 'H20C', 'Solicito una segunda revisión cuando hace falta', 3, '{}', true),
	('56cd2ff1-d3c5-441a-8d80-4ac565f161db', '65de742c-1888-4cd2-814d-563cba0320df', 'H20D', 'Verifico principalmente que esté terminada', 4, '{}', true),
	('fe42eb84-d1a0-4d61-b61f-dc842245507e', '58b4edbb-5823-43a7-bece-26f6fbbff8c9', 'H21A', 'Me siento cómodo y asumo responsabilidad', 1, '{}', true),
	('a4a110d5-e5b3-4591-a4c7-7d9104e32029', '58b4edbb-5823-43a7-bece-26f6fbbff8c9', 'H21B', 'Decido cuando tengo información suficiente', 2, '{}', true),
	('ec3b1734-13dd-4c41-a85e-5be593f0fb30', '58b4edbb-5823-43a7-bece-26f6fbbff8c9', 'H21C', 'Prefiero consultar decisiones importantes', 3, '{}', true),
	('1f7e939a-e8d6-4aa6-a52f-0071bd3abc99', '58b4edbb-5823-43a7-bece-26f6fbbff8c9', 'H21D', 'Necesito orientación para decidir', 4, '{}', true),
	('a1b5188c-621a-4662-86c7-25ed7886c704', '87d623d3-3c03-4be4-b04a-39ae4e21a677', 'H22A', 'Me adapto y reorganizo rápidamente', 1, '{}', true),
	('5a43941b-2952-4822-a4f9-fad281c90b87', '87d623d3-3c03-4be4-b04a-39ae4e21a677', 'H22B', 'Evalúo los cambios antes de reorganizarme', 2, '{}', true),
	('961fb116-4ed0-4e67-a8fc-3a4672bc1f56', '87d623d3-3c03-4be4-b04a-39ae4e21a677', 'H22C', 'Me adapto con algo de tiempo', 3, '{}', true),
	('7cf6b561-81b4-4cb0-8321-8db63c763d76', '87d623d3-3c03-4be4-b04a-39ae4e21a677', 'H22D', 'Me cuesta cambiar el plan inicial', 4, '{}', true),
	('a175df05-0557-4d11-9506-1b5a944b3923', 'e34c650c-b9af-4e52-8fb0-9dae31fc5ebc', 'H23A', 'Comunico información con claridad y precisión', 1, '{}', true),
	('fe63f633-09c5-4187-9694-74e70e832efa', 'e34c650c-b9af-4e52-8fb0-9dae31fc5ebc', 'H23B', 'Comunico lo esencial de forma directa', 2, '{}', true),
	('7d56e7d5-a3e3-405a-80d7-5eceb12ba372', 'e34c650c-b9af-4e52-8fb0-9dae31fc5ebc', 'H23C', 'Prefiero comunicar por escrito', 3, '{}', true),
	('06e12a34-c54b-46fe-8d67-484a2a3a3ad1', 'e34c650c-b9af-4e52-8fb0-9dae31fc5ebc', 'H23D', 'Necesito apoyo para transmitir información', 4, '{}', true),
	('6734a0e3-6bf1-439f-97db-61d5047657e8', '6c873895-603c-437f-96e7-3a6f9652a7df', 'H24A', 'Utilizo varias herramientas con autonomía', 1, '{}', true),
	('b9ad61d2-e189-4aef-b0a9-ce714834a6cc', '6c873895-603c-437f-96e7-3a6f9652a7df', 'H24B', 'Manejo herramientas digitales habituales', 2, '{}', true),
	('3a951ae6-7cd4-426e-b2b6-223c185e30b0', '6c873895-603c-437f-96e7-3a6f9652a7df', 'H24C', 'Aprendo cuando recibo instrucciones', 3, '{}', true),
	('9271c39f-c9c1-46bf-972f-3f0cdba457fb', '6c873895-603c-437f-96e7-3a6f9652a7df', 'H24D', 'Tengo poca experiencia con herramientas digitales', 4, '{}', true),
	('1378715a-4d2a-4188-92bb-de9a4d84d9b9', 'e67b879b-799a-4b5e-a695-58e26c33df36', 'H25A', 'Sigo procedimientos con facilidad', 1, '{}', true),
	('2b961ae4-0f28-4a24-9760-2067676c3a0b', 'e67b879b-799a-4b5e-a695-58e26c33df36', 'H25B', 'Los sigo y propongo mejoras cuando corresponde', 2, '{}', true),
	('f173c7c6-f17e-475c-a443-337d1885e732', 'e67b879b-799a-4b5e-a695-58e26c33df36', 'H25C', 'Necesito consultar algunas instrucciones', 3, '{}', true),
	('600937d1-6d3e-4df0-9fa4-568afcae3675', 'e67b879b-799a-4b5e-a695-58e26c33df36', 'H25D', 'Prefiero trabajar con libertad de método', 4, '{}', true),
	('12fe728c-cd5c-4ebe-a8d6-348908eb3bdb', '22171c73-f9ef-49cf-9ac1-6045bdaeeb80', 'H26A', 'Identifico la causa y corrijo el error', 1, '{}', true),
	('af4ff6a7-0df9-4fb2-9ee9-644244cbf9cd', '22171c73-f9ef-49cf-9ac1-6045bdaeeb80', 'H26B', 'Informo el error y busco una solución', 2, '{}', true),
	('751dc23e-9c6d-4d46-8f9f-d72bc1625d2b', '22171c73-f9ef-49cf-9ac1-6045bdaeeb80', 'H26C', 'Pido orientación antes de corregirlo', 3, '{}', true),
	('cbcd78bb-d690-4f54-98b5-8ba58b648d4b', '22171c73-f9ef-49cf-9ac1-6045bdaeeb80', 'H26D', 'Espero indicaciones para actuar', 4, '{}', true),
	('efd476aa-c454-48b4-8a8a-c31a7235878b', 'cf03b61a-a226-4138-9127-431378c1eda7', 'H27A', 'Coordino tareas y doy seguimiento', 1, '{}', true),
	('d0c1a10a-d74b-4e19-8b58-b6bc34c094e4', 'cf03b61a-a226-4138-9127-431378c1eda7', 'H27B', 'Distribuyo información y responsabilidades', 2, '{}', true),
	('66657b3f-068c-4722-8cf5-945a534127f0', 'cf03b61a-a226-4138-9127-431378c1eda7', 'H27C', 'Colaboro cuando se me asigna una tarea', 3, '{}', true),
	('ff174b90-da0e-45c2-8396-da26db664eaf', 'cf03b61a-a226-4138-9127-431378c1eda7', 'H27D', 'Prefiero recibir instrucciones individuales', 4, '{}', true),
	('ca7e5b45-d23d-49a1-95b7-6f7fcbd96f70', 'ffc6b64f-b518-48ee-a255-65bec258c520', 'H28A', 'Planifico tiempos y establezco prioridades', 1, '{}', true),
	('bb6a4fb7-285f-47e0-9359-c5d85d846c87', 'ffc6b64f-b518-48ee-a255-65bec258c520', 'H28B', 'Organizo el día según las tareas pendientes', 2, '{}', true),
	('43b70053-32dd-4120-a951-9937b1f0911c', 'ffc6b64f-b518-48ee-a255-65bec258c520', 'H28C', 'Me concentro en cumplir cada tarea', 3, '{}', true),
	('aebd2464-cded-411f-b1b8-93b53daf92a9', 'ffc6b64f-b518-48ee-a255-65bec258c520', 'H28D', 'Suelo necesitar recordatorios o apoyo', 4, '{}', true),
	('d409248e-fa79-47bf-aaaa-cc6b2c7de10a', 'bf24e414-57c0-464c-8d85-c11cb25446dc', 'H29A', 'Trabajo autónomamente y tomo iniciativa', 1, '{}', true),
	('2d377cfd-995e-4746-aec5-2b3a6e2a3a86', 'bf24e414-57c0-464c-8d85-c11cb25446dc', 'H29B', 'Trabajo solo con objetivos claros', 2, '{}', true),
	('e2fb493a-a420-48dd-8529-a32977381074', 'bf24e414-57c0-464c-8d85-c11cb25446dc', 'H29C', 'Prefiero contar con revisiones periódicas', 3, '{}', true),
	('0af7b719-6c3e-4cdc-b1ca-340fda5cb948', 'bf24e414-57c0-464c-8d85-c11cb25446dc', 'H29D', 'Necesito acompañamiento frecuente', 4, '{}', true),
	('73dbea17-a85c-4299-9dac-9a9d9290e8d3', 'd6cb8caa-c4e7-4497-b61f-047991b132de', 'H30A', 'Reviso cuidadosamente antes de utilizarla', 1, '{}', true),
	('adfe9060-2d0c-4721-9520-f3d7c44a2b25', 'd6cb8caa-c4e7-4497-b61f-047991b132de', 'H30B', 'Organizo la información para evitar errores', 2, '{}', true),
	('37f5d67a-59fc-46e9-afe3-951456f42303', 'd6cb8caa-c4e7-4497-b61f-047991b132de', 'H30C', 'Sigo instrucciones para manejarla correctamente', 3, '{}', true),
	('2a456c59-2334-45be-bd09-ae0a598e0374', 'd6cb8caa-c4e7-4497-b61f-047991b132de', 'H30D', 'Necesito apoyo en tareas de alta precisión', 4, '{}', true),
	('ec5e069f-4634-4d01-881d-5b49c12fa71d', 'de2c9029-3402-40fd-9e3f-76f0e6f18ad8', 'H31A', 'Aprendo rápidamente practicando', 1, '{}', true),
	('e3fc5a6e-0f6e-454a-b3b8-2c6c92626194', 'de2c9029-3402-40fd-9e3f-76f0e6f18ad8', 'H31B', 'Aprendo repitiendo y siguiendo ejemplos', 2, '{}', true),
	('3bb1f6cc-016e-48ea-8c9c-ca6643d85a08', 'de2c9029-3402-40fd-9e3f-76f0e6f18ad8', 'H31C', 'Aprendo mejor con acompañamiento', 3, '{}', true),
	('834d11b7-f24a-4124-8cb2-aa82b65f3752', 'de2c9029-3402-40fd-9e3f-76f0e6f18ad8', 'H31D', 'Necesito explicaciones antes de practicar', 4, '{}', true),
	('a26ae6d1-c0bf-45bd-bc93-b4d0aa8240ff', '9785edac-ab18-4532-93b7-5e1663354390', 'H32A', 'Persevero hasta encontrar una solución', 1, '{}', true),
	('fc8d1c44-b064-4af7-b124-36d1599154b4', '9785edac-ab18-4532-93b7-5e1663354390', 'H32B', 'Divido el problema en pasos pequeños', 2, '{}', true),
	('58d5a446-cd8d-499d-bca2-c165f6584359', '9785edac-ab18-4532-93b7-5e1663354390', 'H32C', 'Busco ayuda cuando encuentro obstáculos', 3, '{}', true),
	('fdf5eb86-af74-4e29-babc-bed65da96606', '9785edac-ab18-4532-93b7-5e1663354390', 'H32D', 'Cambio de tarea si no logro avanzar', 4, '{}', true),
	('97d967fd-7466-4f15-8bba-7c4843a76442', '420e04bb-cc02-4ede-bc84-0f5724f01f10', 'H33A', 'Me siento cómodo orientando y acompañando', 1, '{}', true),
	('264c5e2b-cb0f-471e-aa85-9aeeb9213a73', '420e04bb-cc02-4ede-bc84-0f5724f01f10', 'H33B', 'Puedo explicar tareas concretas', 2, '{}', true),
	('0089d304-abb6-4996-92ac-83077227e724', '420e04bb-cc02-4ede-bc84-0f5724f01f10', 'H33C', 'Puedo apoyar cuando conozco el procedimiento', 3, '{}', true),
	('27f68c6c-724a-4cca-9616-fa3b35e40bde', '420e04bb-cc02-4ede-bc84-0f5724f01f10', 'H33D', 'Prefiero no asumir tareas de orientación', 4, '{}', true),
	('18068bda-ea87-49b0-bf80-a5318f77917c', '52eaa11d-cc46-4b2d-b284-520ad345d3d7', 'H34A', 'Comunicación y trabajo en equipo', 1, '{}', true),
	('e958cf4e-64d6-43b3-adf6-0e89117ccc70', '52eaa11d-cc46-4b2d-b284-520ad345d3d7', 'H34B', 'Organización y planificación', 2, '{}', true),
	('1f8348a9-f933-437f-971b-9df43f4c2414', '52eaa11d-cc46-4b2d-b284-520ad345d3d7', 'H34C', 'Herramientas y conocimientos técnicos', 3, '{}', true),
	('1e66b5ad-4514-4162-8d6e-7511ce7b28e5', '52eaa11d-cc46-4b2d-b284-520ad345d3d7', 'H34D', 'Liderazgo y toma de decisiones', 4, '{}', true),
	('319325b6-d6bd-4c64-bdb4-d28262732223', 'eb75a5d3-59d7-4d65-9da5-3f38f3e8d1e3', 'T35A', 'Mantengo la calma y priorizo las tareas', 1, '{}', true),
	('f0185420-01e6-4caf-b242-9177c548b322', 'eb75a5d3-59d7-4d65-9da5-3f38f3e8d1e3', 'T35B', 'Me concentro y trabajo con rapidez', 2, '{}', true),
	('12685f89-d15c-429f-a3b3-e977e01db36a', 'eb75a5d3-59d7-4d65-9da5-3f38f3e8d1e3', 'T35C', 'Busco apoyo para manejar la presión', 3, '{}', true),
	('7fb43935-f743-498b-8aab-8828a3666fdf', 'eb75a5d3-59d7-4d65-9da5-3f38f3e8d1e3', 'T35D', 'Me cuesta mantener el ritmo bajo presión', 4, '{}', true),
	('aa75ac67-7f16-41f8-879f-9191f4835b4b', 'd78f4a3a-c940-4c28-ab74-5a484902d90f', 'T36A', 'Escucho, reflexiono y evalúo lo que puedo mejorar', 1, '{}', true),
	('c027c877-2976-4800-8d2e-c8800482c284', 'd78f4a3a-c940-4c28-ab74-5a484902d90f', 'T36B', 'Agradezco la observación y hago preguntas', 2, '{}', true),
	('9809b72d-3672-46e4-8be2-0a7321609bf8', 'd78f4a3a-c940-4c28-ab74-5a484902d90f', 'T36C', 'Necesito tiempo para procesar la crítica', 3, '{}', true),
	('64f9b14f-c909-4252-95ff-9862d7457dee', 'd78f4a3a-c940-4c28-ab74-5a484902d90f', 'T36D', 'Suelo tomar la crítica de forma personal', 4, '{}', true),
	('c6203d85-f86f-463c-a99b-c6815efac39c', '66371d2a-514c-412a-a0b3-02e82feb143c', 'T37A', 'Dialogo y busco puntos en común', 1, '{}', true),
	('e699212a-c9cd-4d34-bcd3-a1c14e9b21b1', '66371d2a-514c-412a-a0b3-02e82feb143c', 'T37B', 'Expongo mi postura con respeto', 2, '{}', true),
	('7ee8ff53-7ce0-42da-b417-b266d69f7c8b', '66371d2a-514c-412a-a0b3-02e82feb143c', 'T37C', 'Prefiero esperar antes de abordar el desacuerdo', 3, '{}', true),
	('4827c888-9fe5-4225-a59d-6a44497af805', '66371d2a-514c-412a-a0b3-02e82feb143c', 'T37D', 'Evito involucrarme en discusiones', 4, '{}', true),
	('70ad8f9d-bd63-4126-a7f8-f9a015ff527b', '9218f3c9-ac7d-4ff2-b284-1ae3296faca9', 'T38A', 'Analizo qué ocurrió y busco alternativas', 1, '{}', true),
	('0c48987a-ccd4-4f6f-88cb-5698f21641aa', '9218f3c9-ac7d-4ff2-b284-1ae3296faca9', 'T38B', 'Ajusto el plan y continúo', 2, '{}', true),
	('64dd583a-30e8-4ff7-b7b0-5af4788a81dd', '9218f3c9-ac7d-4ff2-b284-1ae3296faca9', 'T38C', 'Consulto para decidir cómo proceder', 3, '{}', true),
	('5d249ac2-375d-4adb-85fc-0144058aee21', '9218f3c9-ac7d-4ff2-b284-1ae3296faca9', 'T38D', 'Me desanimo y necesito tiempo para retomarlo', 4, '{}', true),
	('a6edd0e3-68ea-4240-9f9c-214e81f1af41', '0f95a43e-c4a6-4c74-abd1-395e9b3f894d', 'T39A', 'Me integro con facilidad y tomo la iniciativa', 1, '{}', true),
	('c8209362-6e1e-484d-9919-6a60eb06aa47', '0f95a43e-c4a6-4c74-abd1-395e9b3f894d', 'T39B', 'Me presento y colaboro gradualmente', 2, '{}', true),
	('6d820896-d462-499b-b84a-75d93a72cbb1', '0f95a43e-c4a6-4c74-abd1-395e9b3f894d', 'T39C', 'Observo primero cómo trabaja el grupo', 3, '{}', true),
	('540e8ea5-8975-4dfb-b5c7-c3abfdb9b94a', '0f95a43e-c4a6-4c74-abd1-395e9b3f894d', 'T39D', 'Me cuesta iniciar interacción con personas nuevas', 4, '{}', true),
	('bd178efe-7c44-4dcc-8bce-f5aa5579062f', '7f71a02a-82ce-4b3e-9e9b-86e58077eb25', 'T40A', 'Me adapto y busco cómo continuar', 1, '{}', true),
	('81f49f10-6377-4f59-88bf-fb047c510dd5', '7f71a02a-82ce-4b3e-9e9b-86e58077eb25', 'T40B', 'Evalúo el cambio antes de actuar', 2, '{}', true),
	('d2e76091-2f36-4333-a356-7eb81e445042', '7f71a02a-82ce-4b3e-9e9b-86e58077eb25', 'T40C', 'Necesito orientación para ajustarme', 3, '{}', true),
	('c536f8a1-77f9-4869-b059-5811c31d707b', '7f71a02a-82ce-4b3e-9e9b-86e58077eb25', 'T40D', 'Prefiero mantener el plan original', 4, '{}', true),
	('d412c420-77e7-4fc1-a3f2-7dc4933fa2b5', 'e839c256-1b30-4efa-9c1d-d41c7f4b3f93', 'T41A', 'Escucho atentamente antes de responder', 1, '{}', true),
	('84101ea1-55cf-480c-93e8-7b175f0c8956', 'e839c256-1b30-4efa-9c1d-d41c7f4b3f93', 'T41B', 'Escucho y luego expongo mi punto de vista', 2, '{}', true),
	('2c345a9d-d44c-4ee5-80ff-4af826625bea', 'e839c256-1b30-4efa-9c1d-d41c7f4b3f93', 'T41C', 'A veces interrumpo cuando tengo una idea', 3, '{}', true),
	('86bc4ef6-6444-44bf-ae51-b1c146c71268', 'e839c256-1b30-4efa-9c1d-d41c7f4b3f93', 'T41D', 'Suelo preparar mi respuesta mientras escucho', 4, '{}', true),
	('1a998000-18c6-4170-a486-80c72c0e6726', '7e937aa6-748c-4e5c-a35b-2bd475dd8a25', 'T42A', 'Mantengo la concentración hasta terminar', 1, '{}', true),
	('67085219-6754-4851-b3bd-038505761054', '7e937aa6-748c-4e5c-a35b-2bd475dd8a25', 'T42B', 'Divido la tarea en etapas pequeñas', 2, '{}', true),
	('2f59ba4d-b06d-4b7e-891f-05bebaae1172', '7e937aa6-748c-4e5c-a35b-2bd475dd8a25', 'T42C', 'Hago pausas para conservar la atención', 3, '{}', true),
	('aca11ff3-6bd2-48ff-a56b-66108399ac6f', '7e937aa6-748c-4e5c-a35b-2bd475dd8a25', 'T42D', 'Me cuesta mantener el interés durante mucho tiempo', 4, '{}', true),
	('6465bc57-6f15-4857-bb90-ade8b10112e1', '6c81e18a-6b1e-4393-8eee-f809e4227d48', 'T43A', 'Ofrezco apoyo y escucho sus necesidades', 1, '{}', true),
	('dc899432-f3d0-490b-bff1-a9577669597a', '6c81e18a-6b1e-4393-8eee-f809e4227d48', 'T43B', 'Ayudo dentro de mis posibilidades', 2, '{}', true),
	('f63365f4-f419-4555-9d69-a43f8907739b', '6c81e18a-6b1e-4393-8eee-f809e4227d48', 'T43C', 'Pregunto qué tipo de ayuda necesita', 3, '{}', true),
	('cde2d3b8-e112-4984-9dfe-07deb96ef9ff', '6c81e18a-6b1e-4393-8eee-f809e4227d48', 'T43D', 'Derivo a alguien con más experiencia', 4, '{}', true),
	('98c20b52-8ddf-4368-9c37-f00a18fdcd05', '13146afd-9bfe-4b0c-a095-c01081598e4d', 'T44A', 'Expreso lo que siento con respeto y claridad', 1, '{}', true),
	('ff2b01b5-fbc0-486a-a33e-f224479cfa6d', '13146afd-9bfe-4b0c-a095-c01081598e4d', 'T44B', 'Mantengo una expresión emocional discreta', 2, '{}', true),
	('04ef6fdd-86df-4a6b-8cd7-fb80d7e9f9e6', '13146afd-9bfe-4b0c-a095-c01081598e4d', 'T44C', 'Prefiero hablar de mis emociones en privado', 3, '{}', true),
	('5ed22646-e899-4474-8f48-19709ec9cb85', '13146afd-9bfe-4b0c-a095-c01081598e4d', 'T44D', 'Me cuesta expresar lo que siento', 4, '{}', true),
	('3ba00cab-c6d4-46f6-a43c-be6136c2bc4a', 'e7d0d837-06ea-4880-9251-6e4b52612bb9', 'T45A', 'Analizo opciones y asumo la decisión', 1, '{}', true),
	('af624bc1-0028-4dee-b4d5-b3979cdc095f', 'e7d0d837-06ea-4880-9251-6e4b52612bb9', 'T45B', 'Consulto información antes de decidir', 2, '{}', true),
	('dbb8c64c-f132-4f0d-89cb-1da4790a7b1e', 'e7d0d837-06ea-4880-9251-6e4b52612bb9', 'T45C', 'Busco una segunda opinión', 3, '{}', true),
	('dfdc7927-aef8-42d0-9f73-b79acf0c2223', 'e7d0d837-06ea-4880-9251-6e4b52612bb9', 'T45D', 'Pospongo la decisión si tengo dudas', 4, '{}', true),
	('afc5d031-b79c-4e9e-8f34-bf5619323115', '79aa7288-ecf7-4ff5-8bd1-b72a6310a0d8', 'T46A', 'Identifico la causa y busco una solución', 1, '{}', true),
	('02f07be3-5bd8-4eac-8554-595b248cb6a5', '79aa7288-ecf7-4ff5-8bd1-b72a6310a0d8', 'T46B', 'Hago una pausa y retomo la tarea', 2, '{}', true),
	('82671d83-9033-40d4-bbb5-7dc6796b060f', '79aa7288-ecf7-4ff5-8bd1-b72a6310a0d8', 'T46C', 'Converso con alguien para ordenar mis ideas', 3, '{}', true),
	('c3da3cb5-ad61-44e4-a5bb-e0f347c6e87c', '79aa7288-ecf7-4ff5-8bd1-b72a6310a0d8', 'T46D', 'Necesito bastante tiempo para recuperarme', 4, '{}', true),
	('92f78684-ca2d-4dd8-8317-934cf9fce228', 'b4f221bf-e447-4db4-9075-eee3989d9114', 'T47A', 'Colaboro y busco que todos participen', 1, '{}', true),
	('9a1e0539-6f39-4edb-a347-70282eecba85', 'b4f221bf-e447-4db4-9075-eee3989d9114', 'T47B', 'Cumplo mi parte y apoyo al equipo', 2, '{}', true),
	('c53a98ad-07d1-4242-ac98-01b57ff12bd9', 'b4f221bf-e447-4db4-9075-eee3989d9114', 'T47C', 'Prefiero tener responsabilidades bien definidas', 3, '{}', true),
	('5c9c4554-a0b9-4021-82aa-8248b8afc76e', 'b4f221bf-e447-4db4-9075-eee3989d9114', 'T47D', 'Me concentro principalmente en mi tarea', 4, '{}', true),
	('ac49eff7-8025-4c25-9ebd-17aa490ea7b8', '11348790-45b2-49d7-82de-22f627424882', 'T48A', 'Acepto el reto y aprendo durante el proceso', 1, '{}', true),
	('17fd0435-2801-43ac-8eb9-bee924fafa2b', '11348790-45b2-49d7-82de-22f627424882', 'T48B', 'Me preparo antes de intentarlo', 2, '{}', true),
	('51e2888f-577c-43a2-b47a-3347956d9fa7', '11348790-45b2-49d7-82de-22f627424882', 'T48C', 'Busco acompañamiento al comenzar', 3, '{}', true),
	('51d97fe2-771e-4b88-8bfd-252be0040a69', '11348790-45b2-49d7-82de-22f627424882', 'T48D', 'Prefiero avanzar gradualmente', 4, '{}', true),
	('f543a118-26a4-498c-85c4-2c359ac1c3d8', '20b52ff2-bcb6-4267-809c-d8bba25ac14c', 'C51C', 'Solicito orientación cuando la necesito', 3, '{}', true),
	('399a63d1-cd7e-426a-b418-833f24044e26', '6bbe732d-0fd0-4040-aef3-b533f8fac864', 'C53A', 'Busco activamente aprender y mejorar', 1, '{}', true),
	('394fa471-b4b5-4c52-83a2-ecbd1614b759', 'ac8da13b-882c-4d3f-aa9b-572168266220', 'C54B', 'Cumplo mis tareas y apoyo al equipo', 2, '{}', true),
	('26c81526-cd8e-461d-bb7a-86ab3c20b4ed', '1cbba18e-533f-46c1-b92d-8641dea1634a', 'C50C', 'Depende de las circunstancias y prioridades', 3, '{}', true),
	('6283cc32-a601-4ace-b7df-6f6f973f56e6', '3109d952-a02e-4884-a98a-761bef88f038', 'C60D', 'Explorando gradualmente dónde puedo contribuir', 4, '{}', true),
	('a86429da-1fbb-4527-8173-59ba5c629904', 'c7454c2d-6ca4-4767-a860-2823650e952a', 'C58D', 'Espero que la persona responsable lo detecte', 4, '{}', true),
	('cd351b61-ca45-4b21-b9e3-f5e68ebb06b9', '20b52ff2-bcb6-4267-809c-d8bba25ac14c', 'C51B', 'Organizo los pasos necesarios para cumplirla', 2, '{}', true),
	('c8285f35-9689-4397-ac6d-f47b0a6a0841', 'd6349bc4-bc82-4d4a-ac0a-7ebc7485a4cb', 'C56D', 'Reduzco mi participación cuando surgen obstáculos', 4, '{}', true),
	('bda55176-c543-4491-9721-32029fbe98dc', '732853d6-4f89-4d3d-808d-8034414f0c0f', 'C55D', 'Me resulta difícil recibir observaciones', 4, '{}', true),
	('6142fc7a-0885-4a47-87a3-0afc256a4701', '6bbe732d-0fd0-4040-aef3-b533f8fac864', 'C53B', 'Participo en oportunidades de capacitación', 2, '{}', true),
	('87b441f7-0005-43f4-86c7-0d4f255a17df', 'c7454c2d-6ca4-4767-a860-2823650e952a', 'C58B', 'Informo oportunamente a la persona responsable', 2, '{}', true),
	('5b803399-be09-47c5-ab9a-7ccd5f2c0a99', '3109d952-a02e-4884-a98a-761bef88f038', 'C60B', 'Fortaleciendo mis habilidades y colaboración', 2, '{}', true),
	('df7ebea0-5d73-4c16-8385-73f119ab286b', 'ace9346e-9fcd-436c-88e7-a39ed6ad6876', 'C59D', 'Prefiero mantener mis responsabilidades actuales', 4, '{}', true),
	('87082c11-53d8-4698-9f5f-502454d50f29', '1cbba18e-533f-46c1-b92d-8641dea1634a', 'C50D', 'Me cuesta mantener todos los compromisos', 4, '{}', true),
	('b3f2a341-9009-44f4-b8f2-f4da95334693', '90be014a-1548-44b7-b8ec-681c260d4994', 'C57C', 'Las sigo y consulto cuando tengo dudas', 3, '{}', true),
	('7e484312-bebd-4917-9b96-c53478199077', 'd6349bc4-bc82-4d4a-ac0a-7ebc7485a4cb', 'C56C', 'Solicito apoyo para superar las dificultades', 3, '{}', true),
	('a7185fa8-7fe0-416d-8b26-e17bb6df1fcf', 'd6349bc4-bc82-4d4a-ac0a-7ebc7485a4cb', 'C56A', 'Mantengo el compromiso y busco soluciones', 1, '{}', true),
	('d3fc2bcd-f611-4d96-a7b8-d71f109fc9a9', '732853d6-4f89-4d3d-808d-8034414f0c0f', 'C55B', 'La escucho y evalúo cómo aplicarla', 2, '{}', true),
	('24580425-c677-4a3e-9ca0-036d920808bc', 'ac8da13b-882c-4d3f-aa9b-572168266220', 'C54A', 'Colaboro y doy seguimiento a los objetivos', 1, '{}', true),
	('e57630b4-f6ed-4c15-9a25-6ca233c4f731', 'c7454c2d-6ca4-4767-a860-2823650e952a', 'C58A', 'Converso con el equipo y ayudo a resolverlo', 1, '{}', true),
	('3ecbb4ec-91c8-450f-ad27-38d8cb5e348c', 'ace9346e-9fcd-436c-88e7-a39ed6ad6876', 'C59A', 'Estoy dispuesto a asumirlas y dar seguimiento', 1, '{}', true),
	('3b5afa8f-6a04-468a-86c8-d5bab9d734f1', 'ac8da13b-882c-4d3f-aa9b-572168266220', 'C54C', 'Comparto ideas cuando identifico oportunidades', 3, '{}', true),
	('3ec161c8-9d36-47a5-9a27-9cfaae2eea92', '3109d952-a02e-4884-a98a-761bef88f038', 'C60C', 'Participando de acuerdo con mi disponibilidad', 3, '{}', true),
	('2a5d7d32-6423-4183-8dca-79b3ee100b60', '19dca846-f637-4858-a99c-d2b45ffce2b9', 'C52A', 'Aviso oportunamente y propongo alternativas', 1, '{}', true),
	('14125066-8b73-45c4-98c9-2e9035d086df', '90be014a-1548-44b7-b8ec-681c260d4994', 'C57A', 'Son fundamentales para una convivencia responsable', 1, '{}', true),
	('33423cb3-c738-4797-9082-da3cbe467a02', 'b236859a-67f9-4cc1-a03c-a113307e9d16', 'C49D', 'Participar y formar parte de un equipo', 4, '{}', true),
	('3ac54bcd-5126-4778-be5a-6a8959dfca63', 'ace9346e-9fcd-436c-88e7-a39ed6ad6876', 'C59C', 'Prefiero evaluar primero mi disponibilidad', 3, '{}', true),
	('05424b44-9aaf-468a-9bcb-711f5c5c08f7', '732853d6-4f89-4d3d-808d-8034414f0c0f', 'C55A', 'La recibo con apertura y busco mejorar', 1, '{}', true),
	('cd3f2e62-fa5c-40db-9475-c9e6c7bbfa9f', '19dca846-f637-4858-a99c-d2b45ffce2b9', 'C52B', 'Informo la situación y solicito apoyo', 2, '{}', true),
	('746c43c1-4494-45cf-a977-4511a200aeeb', 'd6349bc4-bc82-4d4a-ac0a-7ebc7485a4cb', 'C56B', 'Reorganizo mis tareas para continuar', 2, '{}', true),
	('d818757b-6f33-49e9-ad16-5e8215ce0841', '20b52ff2-bcb6-4267-809c-d8bba25ac14c', 'C51A', 'Asumo la responsabilidad y doy seguimiento', 1, '{}', true),
	('5e5c4f03-00e7-4715-9cf1-5abba1399c9d', '90be014a-1548-44b7-b8ec-681c260d4994', 'C57D', 'Considero que pueden variar según la situación', 4, '{}', true),
	('4506c8f1-e3fa-43da-88c2-1d7ef83aafc2', '19dca846-f637-4858-a99c-d2b45ffce2b9', 'C52D', 'Comunico el incumplimiento cuando me lo consultan', 4, '{}', true),
	('bcf547c7-8fce-4662-a6d6-8d398927e991', 'c7454c2d-6ca4-4767-a860-2823650e952a', 'C58C', 'Consulto antes de intervenir', 3, '{}', true),
	('97931cb8-92a9-421d-acc6-62fdf923c431', 'b236859a-67f9-4cc1-a03c-a113307e9d16', 'C49B', 'Aprender y desarrollar nuevas capacidades', 2, '{}', true),
	('8667cc21-1479-4ecd-b857-b92e1fe21f85', 'b236859a-67f9-4cc1-a03c-a113307e9d16', 'C49C', 'Compartir conocimientos y experiencias', 3, '{}', true),
	('751d4c9b-676f-4c3b-beb0-7f9e4bf09a2b', 'ac8da13b-882c-4d3f-aa9b-572168266220', 'C54D', 'Me concentro en las responsabilidades asignadas', 4, '{}', true),
	('1d5df960-f621-40ab-adcd-374b5a82ba11', '732853d6-4f89-4d3d-808d-8034414f0c0f', 'C55C', 'Necesito tiempo para procesarla', 3, '{}', true),
	('e8e6731d-1f4f-4569-8169-2069f42969d5', '1cbba18e-533f-46c1-b92d-8641dea1634a', 'C50B', 'Es importante y organizo mi tiempo para cumplir', 2, '{}', true),
	('c7ea81fb-e373-4d6e-885a-ff8efd228567', '3109d952-a02e-4884-a98a-761bef88f038', 'C60A', 'Asumiendo responsabilidades y creciendo continuamente', 1, '{}', true),
	('c44f39e7-54fb-41fb-be89-69d565d0549b', 'ace9346e-9fcd-436c-88e7-a39ed6ad6876', 'C59B', 'Puedo asumirlas si conozco los objetivos', 2, '{}', true),
	('e1be7a67-3b55-4d30-a450-a8759399fb68', '19dca846-f637-4858-a99c-d2b45ffce2b9', 'C52C', 'Intento reorganizarme para cumplir después', 3, '{}', true),
	('049a09f6-e193-4522-bc6c-2a0c8f60d59a', '90be014a-1548-44b7-b8ec-681c260d4994', 'C57B', 'Las respeto y procuro que se cumplan', 2, '{}', true),
	('c23630d7-1347-437f-a402-7f3ad9b58c91', '20b52ff2-bcb6-4267-809c-d8bba25ac14c', 'C51D', 'Espero indicaciones antes de avanzar', 4, '{}', true),
	('4e414f9a-c4f4-454e-8990-4d11ecd02565', '6bbe732d-0fd0-4040-aef3-b533f8fac864', 'C53C', 'Aprendo cuando las actividades lo requieren', 3, '{}', true),
	('2211fa30-bbb9-4850-b1ff-48ddc8794876', 'b236859a-67f9-4cc1-a03c-a113307e9d16', 'C49A', 'Contribuir a una causa y propósito compartidos', 1, '{}', true),
	('1c944f01-543a-49e2-8785-a875abf3b0ba', '6bbe732d-0fd0-4040-aef3-b533f8fac864', 'C53D', 'Prefiero mantener las tareas que ya conozco', 4, '{}', true),
	('0e7cf31d-ac53-4eb4-bdeb-7f0090a38202', '1cbba18e-533f-46c1-b92d-8641dea1634a', 'C50A', 'Es una prioridad en todas mis actividades', 1, '{}', true);


--
-- Data for Name: cuestionario_respuestas; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: cuestionario_resultados; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: organizacion_roles; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."organizacion_roles" ("id", "codigo", "nombre") VALUES
	(1, 'propietario', 'Propietario'),
	(2, 'administrador', 'Administrador'),
	(3, 'lider', 'Lider'),
	(4, 'miembro', 'Miembro');


--
-- Data for Name: organizacion_invitaciones; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."organizacion_invitaciones" ("id", "organizacion_id", "email", "rol_id", "token_hash", "estado", "expira_en", "creado_por", "created_at") VALUES
	('1238059f-b1e0-4ca3-87e4-e16fb9249c75', '38869cb6-5edb-4abf-be65-b5b4de4ba0d6', 'invitado-prueba@coral.test', 4, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'revocada', '2026-11-09 15:28:42.871899+00', '664d48f5-6dd1-4df7-96b1-a8968d1f91a0', '2026-11-02 15:28:42.871899+00');


--
-- Data for Name: organizacion_miembro_roles; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."organizacion_miembro_roles" ("organizacion_miembro_id", "organizacion_id", "rol_id", "asignado_en") VALUES
	('427c5103-e60f-4f60-b4ed-72f7ee6612e4', '38869cb6-5edb-4abf-be65-b5b4de4ba0d6', 1, '2026-11-02 15:20:05.315199+00'),
	('ab49ee03-3fbe-472a-a2b4-b71da3d36948', '047cd5f9-0fe8-49c9-98b8-8af1af861174', 1, '2026-11-02 16:46:38.75476+00');


--
-- Data for Name: organizacion_solicitudes; Type: TABLE DATA; Schema: public; Owner: postgres
--



--
-- Data for Name: suscripciones; Type: TABLE DATA; Schema: public; Owner: postgres
--

INSERT INTO "public"."suscripciones" ("id", "organizacion_id", "plan", "estado", "inicia_en", "prueba_hasta", "periodo_hasta", "created_at", "updated_at") VALUES
	('1a8b59ad-79f9-4b6c-bc0c-90f7add2c405', '38869cb6-5edb-4abf-be65-b5b4de4ba0d6', 'prueba', 'prueba', '2026-11-02 15:20:05.315199+00', '2026-11-16 15:20:05.315199+00', NULL, '2026-11-02 15:20:05.315199+00', '2026-11-02 15:20:05.315199+00'),
	('09638f19-ca24-42b8-9b96-b9c42c22e0c3', '047cd5f9-0fe8-49c9-98b8-8af1af861174', 'prueba', 'prueba', '2026-11-02 16:46:38.75476+00', '2026-11-16 16:46:38.75476+00', NULL, '2026-11-02 16:46:38.75476+00', '2026-11-02 16:46:38.75476+00');


--
-- Name: organizacion_roles_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('"public"."organizacion_roles_id_seq"', 4, true);


--
-- PostgreSQL database dump complete
--

-- \unrestrict hqwd1kl4RW3QpS5dPgRUg6GzHUSaje92tqcjEd92CLa6FYC27NWscBsfVO6fhgY

RESET ALL;
