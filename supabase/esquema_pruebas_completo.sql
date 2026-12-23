


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE OR REPLACE FUNCTION "public"."coral_aceptar_invitacion"("p_token_hash" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
declare
  v_usuario uuid := auth.uid();
  v_email text;
  v_email_confirmado timestamptz;
  v_inv public.organizacion_invitaciones%rowtype;
  v_miembro uuid;
  v_org_estado text;
begin
  if v_usuario is null then
    raise exception 'Se requiere iniciar sesion' using errcode = '28000';
  end if;

  if p_token_hash is null or length(p_token_hash) <> 64 or p_token_hash !~ '^[a-fA-F0-9]+$' then
    raise exception 'Token de invitacion no valido' using errcode = '22023';
  end if;

  select lower(email), email_confirmed_at
    into v_email, v_email_confirmado
  from auth.users
  where id = v_usuario;

  if v_email is null or v_email_confirmado is null then
    raise exception 'Debes confirmar tu correo antes de aceptar una invitacion' using errcode = '28000';
  end if;

  select * into v_inv
  from public.organizacion_invitaciones
  where token_hash = lower(p_token_hash)
  for update;

  if not found then
    raise exception 'Invitacion no encontrada' using errcode = 'P0002';
  end if;
  if v_inv.estado <> 'pendiente' then
    raise exception 'La invitacion ya no esta pendiente' using errcode = '23514';
  end if;
  if v_inv.expira_en <= now() then
    update public.organizacion_invitaciones
       set estado = 'expirada'
     where id = v_inv.id;
    return null;
  end if;
  if lower(v_inv.email) <> v_email then
    raise exception 'La invitacion pertenece a otro correo' using errcode = '42501';
  end if;

  select estado into v_org_estado
  from public.organizaciones
  where id = v_inv.organizacion_id;
  if v_org_estado <> 'activa' then
    raise exception 'La organizacion no esta activa' using errcode = '23514';
  end if;

  -- Un miembro activo no puede usar una invitacion para alterar sus roles.
  if exists (
    select 1 from public.organizacion_miembros m
    where m.organizacion_id = v_inv.organizacion_id
      and m.usuario_id = v_usuario
      and m.estado = 'activo'
  ) then
    raise exception 'Ya eres miembro activo de esta organizacion' using errcode = '23505';
  end if;

  perform public.coral_verificar_cupo(v_inv.organizacion_id);

  insert into public.organizacion_miembros(organizacion_id, usuario_id, estado, incorporado_en)
  values (v_inv.organizacion_id, v_usuario, 'activo', now())
  on conflict (organizacion_id, usuario_id) do update
    set estado = 'activo', incorporado_en = now()
  returning id into v_miembro;

  -- Al reactivar una membresia suspendida/retirada, se eliminan los roles
  -- anteriores para impedir que se recuperen privilegios antiguos.
  delete from public.organizacion_miembro_roles
  where organizacion_miembro_id = v_miembro
    and organizacion_id = v_inv.organizacion_id;

  insert into public.organizacion_miembro_roles(organizacion_miembro_id, organizacion_id, rol_id)
  values (v_miembro, v_inv.organizacion_id, v_inv.rol_id);

  update public.organizacion_invitaciones set estado = 'aceptada' where id = v_inv.id;
  return v_inv.organizacion_id;
end;
$_$;


ALTER FUNCTION "public"."coral_aceptar_invitacion"("p_token_hash" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_cambiar_plan"("p_organizacion_id" "uuid", "p_plan" "text", "p_estado" "text" DEFAULT 'activa'::"text", "p_periodo_hasta" timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
begin
  if p_plan is null or p_plan not in ('esencial_100', 'comunidad_500', 'ilimitado') then
    raise exception 'Plan no valido' using errcode = '22023';
  end if;
  if p_estado is null or p_estado not in ('activa', 'suspendida', 'cancelada', 'vencida') then
    raise exception 'Estado de suscripcion no valido' using errcode = '22023';
  end if;
  if p_estado = 'activa' and (p_periodo_hasta is null or p_periodo_hasta <= now()) then
    raise exception 'Una suscripcion activa requiere una fecha de vencimiento futura' using errcode = '22023';
  end if;
  update public.suscripciones
  set plan = p_plan, estado = p_estado, periodo_hasta = p_periodo_hasta
  where organizacion_id = p_organizacion_id;
  if not found then raise exception 'Suscripcion no encontrada' using errcode = 'P0002'; end if;
end;
$$;


ALTER FUNCTION "public"."coral_cambiar_plan"("p_organizacion_id" "uuid", "p_plan" "text", "p_estado" "text", "p_periodo_hasta" timestamp with time zone) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_crear_invitacion"("p_organizacion_id" "uuid", "p_email" "text", "p_rol_codigo" "text", "p_token_hash" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
declare v_rol smallint; v_id uuid; v_usuario uuid := auth.uid();
begin
  if v_usuario is null or not public.coral_es_admin(p_organizacion_id) then
    raise exception 'No tienes permiso para invitar en esta organizacion' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.organizaciones o
    where o.id = p_organizacion_id and o.estado = 'activa'
  ) then
    raise exception 'La organizacion no esta activa' using errcode = '23514';
  end if;
  if p_email is null or position('@' in p_email) < 2 then
    raise exception 'Correo no valido' using errcode = '22023';
  end if;
  if p_token_hash is null or length(p_token_hash) <> 64 or p_token_hash !~ '^[a-fA-F0-9]+$' then
    raise exception 'El hash del token debe ser SHA-256 hexadecimal' using errcode = '22023';
  end if;
  if p_rol_codigo not in ('lider', 'miembro') then
    raise exception 'Solo se pueden invitar lideres o miembros' using errcode = '22023';
  end if;
  select id into strict v_rol from public.organizacion_roles where codigo = p_rol_codigo;
  insert into public.organizacion_invitaciones(organizacion_id, email, rol_id, token_hash, creado_por)
  values (p_organizacion_id, lower(btrim(p_email)), v_rol, lower(p_token_hash), v_usuario)
  returning id into v_id;
  return v_id;
end;
$_$;


ALTER FUNCTION "public"."coral_crear_invitacion"("p_organizacion_id" "uuid", "p_email" "text", "p_rol_codigo" "text", "p_token_hash" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_es_admin"("p_organizacion_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1
    from public.organizacion_miembros m
    join public.organizacion_miembro_roles mr
      on mr.organizacion_miembro_id = m.id and mr.organizacion_id = m.organizacion_id
    join public.organizacion_roles r on r.id = mr.rol_id
    where m.organizacion_id = p_organizacion_id
      and m.usuario_id = (select auth.uid())
      and m.estado = 'activo'
      and r.codigo in ('propietario', 'administrador')
  );
$$;


ALTER FUNCTION "public"."coral_es_admin"("p_organizacion_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_es_miembro_activo"("p_organizacion_id" "uuid") RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1 from public.organizacion_miembros m
    where m.organizacion_id = p_organizacion_id
      and m.usuario_id = (select auth.uid())
      and m.estado = 'activo'
  );
$$;


ALTER FUNCTION "public"."coral_es_miembro_activo"("p_organizacion_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_finalizar_evaluacion_cuestionario"("p_evaluacion_id" "uuid") RETURNS timestamp with time zone
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
    v_evaluacion public.cuestionario_evaluaciones%ROWTYPE;
    v_faltantes integer[];
    v_completada_en timestamptz;
BEGIN
    IF (SELECT auth.uid()) IS NULL THEN
        RAISE EXCEPTION 'Usuario no autenticado';
    END IF;

    -- Bloquear la evaluación durante la finalización.
    SELECT e.*
    INTO v_evaluacion
    FROM public.cuestionario_evaluaciones e
    WHERE e.id = p_evaluacion_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Evaluación no encontrada';
    END IF;

    -- Verificar que pertenece al usuario.
    IF NOT EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        WHERE m.id = v_evaluacion.organizacion_miembro_id
          AND m.organizacion_id = v_evaluacion.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
          AND public.coral_es_miembro_activo(m.organizacion_id)
    ) THEN
        RAISE EXCEPTION 'No tienes permiso para finalizar esta evaluación';
    END IF;

    IF v_evaluacion.estado <> 'en_progreso' THEN
        RAISE EXCEPTION 'La evaluación no está en progreso';
    END IF;

    -- Identificar preguntas obligatorias sin respuesta.
    SELECT array_agg(p.numero ORDER BY p.numero)
    INTO v_faltantes
    FROM public.cuestionario_preguntas p
    WHERE p.version_id = v_evaluacion.version_id
      AND p.obligatoria = true
      AND NOT EXISTS (
          SELECT 1
          FROM public.cuestionario_respuestas r
          WHERE r.evaluacion_id = p_evaluacion_id
            AND r.pregunta_id = p.id
      );

    IF v_faltantes IS NOT NULL THEN
        RAISE EXCEPTION
            'Faltan preguntas obligatorias: %',
            array_to_string(v_faltantes, ', ');
    END IF;

    -- Finalizar una sola vez.
    UPDATE public.cuestionario_evaluaciones
    SET
        estado = 'completada',
        completada_en = now()
    WHERE id = p_evaluacion_id
      AND estado = 'en_progreso'
    RETURNING completada_en INTO v_completada_en;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se pudo finalizar la evaluación';
    END IF;

    RETURN v_completada_en;
END;
$$;


ALTER FUNCTION "public"."coral_finalizar_evaluacion_cuestionario"("p_evaluacion_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_guardar_respuesta_cuestionario"("p_evaluacion_id" "uuid", "p_pregunta_id" "uuid", "p_opcion_ids" "uuid"[] DEFAULT NULL::"uuid"[], "p_respuesta_texto" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
    v_evaluacion public.cuestionario_evaluaciones%ROWTYPE;
    v_tipo text;
    v_opciones uuid[] := COALESCE(p_opcion_ids, ARRAY[]::uuid[]);
    v_total integer;
    v_distintas integer;
    v_validas integer;
    v_texto text;
BEGIN
    -- Usuario autenticado.
    IF (SELECT auth.uid()) IS NULL THEN
        RAISE EXCEPTION 'Usuario no autenticado';
    END IF;

    -- Bloquear la evaluación durante la operación.
    SELECT e.*
    INTO v_evaluacion
    FROM public.cuestionario_evaluaciones e
    WHERE e.id = p_evaluacion_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Evaluación no encontrada';
    END IF;

    -- Solo puede modificar su propia evaluación.
    IF NOT EXISTS (
        SELECT 1
        FROM public.organizacion_miembros m
        WHERE m.id = v_evaluacion.organizacion_miembro_id
          AND m.organizacion_id = v_evaluacion.organizacion_id
          AND m.usuario_id = (SELECT auth.uid())
          AND m.estado = 'activo'
          AND public.coral_es_miembro_activo(m.organizacion_id)
    ) THEN
        RAISE EXCEPTION 'No tienes permiso para modificar esta evaluación';
    END IF;

    -- No permitir modificaciones después de finalizar.
    IF v_evaluacion.estado <> 'en_progreso' THEN
        RAISE EXCEPTION 'La evaluación no está en progreso';
    END IF;

    -- Comprobar que la pregunta pertenece a la versión.
    SELECT p.tipo
    INTO v_tipo
    FROM public.cuestionario_preguntas p
    WHERE p.id = p_pregunta_id
      AND p.version_id = v_evaluacion.version_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La pregunta no pertenece a esta evaluación';
    END IF;

    -- Validar el tipo de respuesta.
    IF v_tipo IN ('seleccion_unica', 'seleccion_multiple') THEN

        IF p_respuesta_texto IS NOT NULL THEN
            RAISE EXCEPTION 'Esta pregunta requiere opciones, no texto';
        END IF;

        SELECT
            count(*),
            count(DISTINCT u.opcion_id)
        INTO v_total, v_distintas
        FROM unnest(v_opciones) AS u(opcion_id);

        IF v_total <> v_distintas THEN
            RAISE EXCEPTION 'Hay opciones repetidas o inválidas';
        END IF;

        IF v_tipo = 'seleccion_unica' AND v_total > 1 THEN
            RAISE EXCEPTION 'Esta pregunta permite una sola opción';
        END IF;

        SELECT count(*)
        INTO v_validas
        FROM public.cuestionario_opciones o
        WHERE o.pregunta_id = p_pregunta_id
          AND o.activa = true
          AND o.id = ANY(v_opciones);

        IF v_validas <> v_total THEN
            RAISE EXCEPTION 'Una o más opciones no son válidas para esta pregunta';
        END IF;

    ELSIF v_tipo IN ('texto', 'escala') THEN

        IF cardinality(v_opciones) > 0 THEN
            RAISE EXCEPTION 'Esta pregunta requiere una respuesta de texto';
        END IF;

        v_texto := NULLIF(btrim(p_respuesta_texto), '');

    ELSE
        RAISE EXCEPTION 'Tipo de pregunta no reconocido: %', v_tipo;
    END IF;

    -- Reemplazar las respuestas anteriores de esta pregunta.
    DELETE FROM public.cuestionario_respuestas
    WHERE evaluacion_id = p_evaluacion_id
      AND pregunta_id = p_pregunta_id;

    -- Guardar opciones seleccionadas.
    IF v_tipo IN ('seleccion_unica', 'seleccion_multiple') THEN

        INSERT INTO public.cuestionario_respuestas (
            evaluacion_id,
            version_id,
            pregunta_id,
            opcion_id
        )
        SELECT
            p_evaluacion_id,
            v_evaluacion.version_id,
            p_pregunta_id,
            u.opcion_id
        FROM unnest(v_opciones) AS u(opcion_id);

    -- Guardar texto o escala.
    ELSIF v_texto IS NOT NULL THEN

        INSERT INTO public.cuestionario_respuestas (
            evaluacion_id,
            version_id,
            pregunta_id,
            respuesta_texto
        )
        VALUES (
            p_evaluacion_id,
            v_evaluacion.version_id,
            p_pregunta_id,
            v_texto
        );

    END IF;
END;
$$;


ALTER FUNCTION "public"."coral_guardar_respuesta_cuestionario"("p_evaluacion_id" "uuid", "p_pregunta_id" "uuid", "p_opcion_ids" "uuid"[], "p_respuesta_texto" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_limite_plan"("p_plan" "text") RETURNS integer
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select case p_plan
    when 'prueba' then 100
    when 'esencial_100' then 100
    when 'comunidad_500' then 500
    when 'ilimitado' then null
    else 0
  end;
$$;


ALTER FUNCTION "public"."coral_limite_plan"("p_plan" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_revisar_solicitud"("p_solicitud_id" "uuid", "p_aprobar" boolean) RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare
  v_sol public.organizacion_solicitudes%rowtype; v_usuario uuid := auth.uid();
  v_miembro uuid; v_rol smallint;
begin
  select * into v_sol from public.organizacion_solicitudes where id = p_solicitud_id for update;
  if not found or not public.coral_es_admin(v_sol.organizacion_id) then
    raise exception 'Solicitud no encontrada o permiso insuficiente' using errcode = '42501';
  end if;
  if v_sol.estado <> 'pendiente' then raise exception 'La solicitud ya fue revisada' using errcode = '23514'; end if;

  if p_aprobar then
    if not exists (
      select 1 from public.organizaciones o
      where o.id = v_sol.organizacion_id and o.estado = 'activa'
    ) then
      raise exception 'No se puede aprobar: la organizacion no esta activa' using errcode = '23514';
    end if;

    if exists (
      select 1 from public.organizacion_miembros m
      where m.organizacion_id = v_sol.organizacion_id
        and m.usuario_id = v_sol.usuario_id
        and m.estado = 'activo'
    ) then
      raise exception 'La persona ya es miembro activo de esta organizacion' using errcode = '23505';
    end if;

    perform public.coral_verificar_cupo(v_sol.organizacion_id);
    insert into public.organizacion_miembros(organizacion_id, usuario_id, estado, incorporado_en)
    values (v_sol.organizacion_id, v_sol.usuario_id, 'activo', now())
    on conflict (organizacion_id, usuario_id) do update
      set estado = 'activo', incorporado_en = now()
    returning id into v_miembro;
    select id into strict v_rol from public.organizacion_roles where codigo = 'miembro';

    -- El reingreso comienza con el rol basico, nunca con roles historicos.
    delete from public.organizacion_miembro_roles
    where organizacion_miembro_id = v_miembro
      and organizacion_id = v_sol.organizacion_id;

    insert into public.organizacion_miembro_roles(organizacion_miembro_id, organizacion_id, rol_id)
    values (v_miembro, v_sol.organizacion_id, v_rol);
    update public.organizacion_solicitudes
      set estado = 'aprobada', revisado_por = v_usuario, revisado_en = now()
      where id = p_solicitud_id;
  else
    update public.organizacion_solicitudes
      set estado = 'rechazada', revisado_por = v_usuario, revisado_en = now()
      where id = p_solicitud_id;
  end if;
end;
$$;


ALTER FUNCTION "public"."coral_revisar_solicitud"("p_solicitud_id" "uuid", "p_aprobar" boolean) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_revocar_invitacion"("p_invitacion_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare v_org uuid;
begin
  select organizacion_id into v_org from public.organizacion_invitaciones where id = p_invitacion_id;
  if v_org is null or not public.coral_es_admin(v_org) then
    raise exception 'No tienes permiso para revocar esta invitacion' using errcode = '42501';
  end if;
  update public.organizacion_invitaciones set estado = 'revocada'
  where id = p_invitacion_id and estado = 'pendiente';
end;
$$;


ALTER FUNCTION "public"."coral_revocar_invitacion"("p_invitacion_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  new.updated_at := now();
  return new;
end;
$$;


ALTER FUNCTION "public"."coral_set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_solicitar_ingreso"("p_organizacion_id" "uuid", "p_mensaje" "text" DEFAULT NULL::"text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
declare v_usuario uuid := auth.uid(); v_id uuid;
begin
  if v_usuario is null then raise exception 'Se requiere iniciar sesion' using errcode = '28000'; end if;
  if not exists(select 1 from public.organizaciones where id = p_organizacion_id and estado = 'activa') then
    raise exception 'Organizacion no encontrada o inactiva' using errcode = 'P0002';
  end if;
  if exists(select 1 from public.organizacion_miembros where organizacion_id = p_organizacion_id and usuario_id = v_usuario and estado = 'activo') then
    raise exception 'Ya eres miembro de esta organizacion' using errcode = '23505';
  end if;
  insert into public.organizacion_solicitudes(organizacion_id, usuario_id, mensaje)
  values (p_organizacion_id, v_usuario, nullif(btrim(p_mensaje), ''))
  returning id into v_id;
  return v_id;
end;
$$;


ALTER FUNCTION "public"."coral_solicitar_ingreso"("p_organizacion_id" "uuid", "p_mensaje" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_validar_respuesta_cuestionario"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'pg_catalog', 'public'
    AS $$
DECLARE
    v_tipo text;
BEGIN
    -- Serializar las escrituras de una misma evaluación.
    PERFORM 1
    FROM public.cuestionario_evaluaciones e
    WHERE e.id = NEW.evaluacion_id
      AND e.version_id = NEW.version_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La evaluación no existe o no corresponde a la versión.';
    END IF;

    SELECT p.tipo
    INTO v_tipo
    FROM public.cuestionario_preguntas p
    WHERE p.id = NEW.pregunta_id
      AND p.version_id = NEW.version_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La pregunta no existe en la versión indicada.';
    END IF;

    -- Las preguntas de selección requieren una opción.
    IF v_tipo IN ('seleccion_unica', 'seleccion_multiple')
       AND NEW.opcion_id IS NULL THEN
        RAISE EXCEPTION 'Esta pregunta requiere seleccionar una opción.';
    END IF;

    -- Las preguntas de texto y escala requieren texto.
    IF v_tipo IN ('texto', 'escala')
       AND NEW.respuesta_texto IS NULL THEN
        RAISE EXCEPTION 'Esta pregunta requiere una respuesta de texto.';
    END IF;

    -- Una pregunta de selección única admite una sola opción.
    IF v_tipo = 'seleccion_unica'
       AND NEW.opcion_id IS NOT NULL
       AND EXISTS (
           SELECT 1
           FROM public.cuestionario_respuestas r
           WHERE r.evaluacion_id = NEW.evaluacion_id
             AND r.pregunta_id = NEW.pregunta_id
             AND r.id <> NEW.id
       ) THEN
        RAISE EXCEPTION 'Esta pregunta solo permite una opción.';
    END IF;

    RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."coral_validar_respuesta_cuestionario"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."coral_verificar_cupo"("p_organizacion_id" "uuid") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
DECLARE
    v_plan text;
    v_estado text;
    v_prueba_hasta timestamptz;
    v_periodo_hasta timestamptz;
    v_limite integer;
    v_actuales integer;
BEGIN
    SELECT
        s.plan,
        s.estado,
        s.prueba_hasta,
        s.periodo_hasta
    INTO
        v_plan,
        v_estado,
        v_prueba_hasta,
        v_periodo_hasta
    FROM public.suscripciones s
    WHERE s.organizacion_id = p_organizacion_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La organizacion no tiene suscripcion'
            USING ERRCODE = '23514';
    END IF;

    IF v_estado IN ('cancelada', 'suspendida', 'vencida') THEN
        RAISE EXCEPTION 'La suscripcion no permite nuevas incorporaciones'
            USING ERRCODE = '23514';
    END IF;

    IF v_estado = 'prueba'
       AND (v_prueba_hasta IS NULL OR v_prueba_hasta <= now()) THEN
        RAISE EXCEPTION 'La prueba gratuita ha terminado; actualiza el plan'
            USING ERRCODE = '23514';
    END IF;

    IF v_estado = 'activa' THEN
        IF v_plan NOT IN ('esencial_100', 'comunidad_500', 'ilimitado') THEN
            RAISE EXCEPTION 'El plan activo no es valido'
                USING ERRCODE = '23514';
        END IF;

        IF v_periodo_hasta IS NULL OR v_periodo_hasta <= now() THEN
            RAISE EXCEPTION 'El periodo de suscripcion no tiene una fecha futura valida; renueva el plan'
                USING ERRCODE = '23514';
        END IF;
    END IF;

    v_limite := public.coral_limite_plan(v_plan);

    IF v_limite IS NULL THEN
        RETURN;
    END IF;

    SELECT COUNT(*)::integer
    INTO v_actuales
    FROM public.organizacion_miembros m
    WHERE m.organizacion_id = p_organizacion_id
      AND m.estado = 'activo';

    IF v_actuales >= v_limite THEN
        RAISE EXCEPTION
            'Se alcanzo el limite de % miembros activos. Actualiza el plan.',
            v_limite
            USING ERRCODE = '23514';
    END IF;
END;
$$;


ALTER FUNCTION "public"."coral_verificar_cupo"("p_organizacion_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."crear_organizacion"("p_nombre" "text", "p_slug" "text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO ''
    AS $_$
declare
  v_usuario uuid := auth.uid();
  v_org uuid;
  v_miembro uuid;
  v_rol smallint;
begin
  if v_usuario is null then
    raise exception 'Se requiere iniciar sesion' using errcode = '28000';
  end if;
  if p_nombre is null or length(btrim(p_nombre)) not between 2 and 120 then
    raise exception 'Nombre de organizacion no valido' using errcode = '22023';
  end if;
  if p_slug is null or lower(p_slug) !~ '^[a-z0-9]+(-[a-z0-9]+)*$' then
    raise exception 'El identificador debe usar minusculas, numeros y guiones' using errcode = '22023';
  end if;

  insert into public.organizaciones(nombre, slug, propietario_id)
  values (btrim(p_nombre), lower(p_slug), v_usuario)
  returning id into v_org;

  insert into public.organizacion_miembros(organizacion_id, usuario_id, estado, incorporado_en)
  values (v_org, v_usuario, 'activo', now())
  returning id into v_miembro;

  select id into strict v_rol from public.organizacion_roles where codigo = 'propietario';
  insert into public.organizacion_miembro_roles(organizacion_miembro_id, organizacion_id, rol_id)
  values (v_miembro, v_org, v_rol);

  insert into public.suscripciones(organizacion_id, plan, estado)
  values (v_org, 'prueba', 'prueba');
  return v_org;
end;
$_$;


ALTER FUNCTION "public"."crear_organizacion"("p_nombre" "text", "p_slug" "text") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_evaluaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organizacion_miembro_id" "uuid" NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "version_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'en_progreso'::"text" NOT NULL,
    "iniciada_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    "completada_en" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cuestionario_evaluaciones_check" CHECK (((("estado" = 'completada'::"text") AND ("completada_en" IS NOT NULL)) OR (("estado" <> 'completada'::"text") AND ("completada_en" IS NULL)))),
    CONSTRAINT "cuestionario_evaluaciones_estado_check" CHECK (("estado" = ANY (ARRAY['en_progreso'::"text", 'completada'::"text", 'cancelada'::"text"])))
);


ALTER TABLE "public"."cuestionario_evaluaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_opciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "pregunta_id" "uuid" NOT NULL,
    "codigo" "text" NOT NULL,
    "texto" "text" NOT NULL,
    "orden" smallint NOT NULL,
    "puntuaciones" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "activa" boolean DEFAULT true NOT NULL,
    CONSTRAINT "cuestionario_opciones_orden_check" CHECK (("orden" > 0))
);


ALTER TABLE "public"."cuestionario_opciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_preguntas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "version_id" "uuid" NOT NULL,
    "numero" integer NOT NULL,
    "bloque" "text" NOT NULL,
    "texto" "text" NOT NULL,
    "tipo" "text" DEFAULT 'seleccion_multiple'::"text" NOT NULL,
    "obligatoria" boolean DEFAULT true NOT NULL,
    "configuracion" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cuestionario_preguntas_bloque_check" CHECK (("bloque" = ANY (ARRAY['disponibilidad'::"text", 'habilidades'::"text", 'temperamento'::"text", 'compromiso'::"text"]))),
    CONSTRAINT "cuestionario_preguntas_numero_check" CHECK ((("numero" >= 1) AND ("numero" <= 60))),
    CONSTRAINT "cuestionario_preguntas_tipo_check" CHECK (("tipo" = ANY (ARRAY['seleccion_unica'::"text", 'seleccion_multiple'::"text", 'escala'::"text", 'texto'::"text"])))
);


ALTER TABLE "public"."cuestionario_preguntas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_respuestas" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evaluacion_id" "uuid" NOT NULL,
    "version_id" "uuid" NOT NULL,
    "pregunta_id" "uuid" NOT NULL,
    "opcion_id" "uuid",
    "respuesta_texto" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cuestionario_respuestas_check" CHECK (((("opcion_id" IS NOT NULL) AND ("respuesta_texto" IS NULL)) OR (("opcion_id" IS NULL) AND ("respuesta_texto" IS NOT NULL))))
);


ALTER TABLE "public"."cuestionario_respuestas" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_resultados" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "evaluacion_id" "uuid" NOT NULL,
    "afinidad_codigo" "text" NOT NULL,
    "puntuacion" numeric(6,2) NOT NULL,
    "nivel_confianza" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cuestionario_resultados_afinidad_codigo_check" CHECK (("afinidad_codigo" = ANY (ARRAY['ALB'::"text", 'EVA'::"text", 'LOG'::"text", 'ENS'::"text", 'CUI'::"text", 'COM'::"text", 'ADM'::"text"]))),
    CONSTRAINT "cuestionario_resultados_nivel_confianza_check" CHECK (("nivel_confianza" = ANY (ARRAY['baja'::"text", 'media'::"text", 'alta'::"text"]))),
    CONSTRAINT "cuestionario_resultados_puntuacion_check" CHECK ((("puntuacion" >= (0)::numeric) AND ("puntuacion" <= (100)::numeric)))
);


ALTER TABLE "public"."cuestionario_resultados" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."cuestionario_versiones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "numero_version" integer NOT NULL,
    "nombre" "text" NOT NULL,
    "estado" "text" DEFAULT 'borrador'::"text" NOT NULL,
    "cantidad_preguntas" integer DEFAULT 60 NOT NULL,
    "publicada_en" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "cuestionario_versiones_cantidad_preguntas_check" CHECK (("cantidad_preguntas" = 60)),
    CONSTRAINT "cuestionario_versiones_check" CHECK (((("estado" = 'borrador'::"text") AND ("publicada_en" IS NULL)) OR (("estado" = ANY (ARRAY['publicada'::"text", 'retirada'::"text"])) AND ("publicada_en" IS NOT NULL)))),
    CONSTRAINT "cuestionario_versiones_estado_check" CHECK (("estado" = ANY (ARRAY['borrador'::"text", 'publicada'::"text", 'retirada'::"text"]))),
    CONSTRAINT "cuestionario_versiones_numero_version_check" CHECK (("numero_version" > 0))
);


ALTER TABLE "public"."cuestionario_versiones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organizacion_invitaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "email" "text" NOT NULL,
    "rol_id" smallint NOT NULL,
    "token_hash" "text" NOT NULL,
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "expira_en" timestamp with time zone DEFAULT ("now"() + '7 days'::interval) NOT NULL,
    "creado_por" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "organizacion_invitaciones_email_check" CHECK ((POSITION(('@'::"text") IN ("email")) > 1)),
    CONSTRAINT "organizacion_invitaciones_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'aceptada'::"text", 'revocada'::"text", 'expirada'::"text"])))
);


ALTER TABLE "public"."organizacion_invitaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organizacion_miembro_roles" (
    "organizacion_miembro_id" "uuid" NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "rol_id" smallint NOT NULL,
    "asignado_en" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."organizacion_miembro_roles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organizacion_miembros" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "usuario_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'activo'::"text" NOT NULL,
    "incorporado_en" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "organizacion_miembros_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'activo'::"text", 'suspendido'::"text", 'retirado'::"text"])))
);


ALTER TABLE "public"."organizacion_miembros" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organizacion_roles" (
    "id" smallint NOT NULL,
    "codigo" "text" NOT NULL,
    "nombre" "text" NOT NULL,
    CONSTRAINT "organizacion_roles_codigo_check" CHECK (("codigo" = ANY (ARRAY['propietario'::"text", 'administrador'::"text", 'lider'::"text", 'miembro'::"text"])))
);


ALTER TABLE "public"."organizacion_roles" OWNER TO "postgres";


ALTER TABLE "public"."organizacion_roles" ALTER COLUMN "id" ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME "public"."organizacion_roles_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."organizacion_solicitudes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "usuario_id" "uuid" NOT NULL,
    "mensaje" "text",
    "estado" "text" DEFAULT 'pendiente'::"text" NOT NULL,
    "revisado_por" "uuid",
    "revisado_en" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "organizacion_solicitudes_estado_check" CHECK (("estado" = ANY (ARRAY['pendiente'::"text", 'aprobada'::"text", 'rechazada'::"text", 'cancelada'::"text"]))),
    CONSTRAINT "organizacion_solicitudes_mensaje_check" CHECK ((("mensaje" IS NULL) OR ("length"("mensaje") <= 1000)))
);


ALTER TABLE "public"."organizacion_solicitudes" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."organizaciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "nombre" "text" NOT NULL,
    "slug" "text" NOT NULL,
    "propietario_id" "uuid" NOT NULL,
    "estado" "text" DEFAULT 'activa'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "organizaciones_estado_check" CHECK (("estado" = ANY (ARRAY['activa'::"text", 'suspendida'::"text", 'cerrada'::"text"]))),
    CONSTRAINT "organizaciones_nombre_check" CHECK ((("length"("btrim"("nombre")) >= 2) AND ("length"("btrim"("nombre")) <= 120))),
    CONSTRAINT "organizaciones_slug_check" CHECK ((("slug" = "lower"("slug")) AND ("slug" ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::"text")))
);


ALTER TABLE "public"."organizaciones" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."suscripciones" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "organizacion_id" "uuid" NOT NULL,
    "plan" "text" DEFAULT 'prueba'::"text" NOT NULL,
    "estado" "text" DEFAULT 'prueba'::"text" NOT NULL,
    "inicia_en" timestamp with time zone DEFAULT "now"() NOT NULL,
    "prueba_hasta" timestamp with time zone DEFAULT ("now"() + '14 days'::interval) NOT NULL,
    "periodo_hasta" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "suscripciones_estado_check" CHECK (("estado" = ANY (ARRAY['prueba'::"text", 'activa'::"text", 'vencida'::"text", 'cancelada'::"text", 'suspendida'::"text"]))),
    CONSTRAINT "suscripciones_plan_check" CHECK (("plan" = ANY (ARRAY['prueba'::"text", 'esencial_100'::"text", 'comunidad_500'::"text", 'ilimitado'::"text"])))
);


ALTER TABLE "public"."suscripciones" OWNER TO "postgres";


ALTER TABLE ONLY "public"."cuestionario_evaluaciones"
    ADD CONSTRAINT "cuestionario_evaluaciones_id_version_id_key" UNIQUE ("id", "version_id");



ALTER TABLE ONLY "public"."cuestionario_evaluaciones"
    ADD CONSTRAINT "cuestionario_evaluaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuestionario_opciones"
    ADD CONSTRAINT "cuestionario_opciones_id_pregunta_id_key" UNIQUE ("id", "pregunta_id");



ALTER TABLE ONLY "public"."cuestionario_opciones"
    ADD CONSTRAINT "cuestionario_opciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuestionario_opciones"
    ADD CONSTRAINT "cuestionario_opciones_pregunta_id_codigo_key" UNIQUE ("pregunta_id", "codigo");



ALTER TABLE ONLY "public"."cuestionario_opciones"
    ADD CONSTRAINT "cuestionario_opciones_pregunta_id_orden_key" UNIQUE ("pregunta_id", "orden");



ALTER TABLE ONLY "public"."cuestionario_preguntas"
    ADD CONSTRAINT "cuestionario_preguntas_id_version_id_key" UNIQUE ("id", "version_id");



ALTER TABLE ONLY "public"."cuestionario_preguntas"
    ADD CONSTRAINT "cuestionario_preguntas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuestionario_preguntas"
    ADD CONSTRAINT "cuestionario_preguntas_version_id_numero_key" UNIQUE ("version_id", "numero");



ALTER TABLE ONLY "public"."cuestionario_respuestas"
    ADD CONSTRAINT "cuestionario_respuestas_evaluacion_id_pregunta_id_opcion_id_key" UNIQUE ("evaluacion_id", "pregunta_id", "opcion_id");



ALTER TABLE ONLY "public"."cuestionario_respuestas"
    ADD CONSTRAINT "cuestionario_respuestas_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuestionario_resultados"
    ADD CONSTRAINT "cuestionario_resultados_evaluacion_id_afinidad_codigo_key" UNIQUE ("evaluacion_id", "afinidad_codigo");



ALTER TABLE ONLY "public"."cuestionario_resultados"
    ADD CONSTRAINT "cuestionario_resultados_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."cuestionario_versiones"
    ADD CONSTRAINT "cuestionario_versiones_numero_version_key" UNIQUE ("numero_version");



ALTER TABLE ONLY "public"."cuestionario_versiones"
    ADD CONSTRAINT "cuestionario_versiones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizacion_invitaciones"
    ADD CONSTRAINT "organizacion_invitaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizacion_invitaciones"
    ADD CONSTRAINT "organizacion_invitaciones_token_hash_key" UNIQUE ("token_hash");



ALTER TABLE ONLY "public"."organizacion_miembro_roles"
    ADD CONSTRAINT "organizacion_miembro_roles_pkey" PRIMARY KEY ("organizacion_miembro_id", "rol_id");



ALTER TABLE ONLY "public"."organizacion_miembros"
    ADD CONSTRAINT "organizacion_miembros_id_organizacion_id_key" UNIQUE ("id", "organizacion_id");



ALTER TABLE ONLY "public"."organizacion_miembros"
    ADD CONSTRAINT "organizacion_miembros_organizacion_id_usuario_id_key" UNIQUE ("organizacion_id", "usuario_id");



ALTER TABLE ONLY "public"."organizacion_miembros"
    ADD CONSTRAINT "organizacion_miembros_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizacion_roles"
    ADD CONSTRAINT "organizacion_roles_codigo_key" UNIQUE ("codigo");



ALTER TABLE ONLY "public"."organizacion_roles"
    ADD CONSTRAINT "organizacion_roles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizacion_solicitudes"
    ADD CONSTRAINT "organizacion_solicitudes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizaciones"
    ADD CONSTRAINT "organizaciones_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."organizaciones"
    ADD CONSTRAINT "organizaciones_slug_key" UNIQUE ("slug");



ALTER TABLE ONLY "public"."suscripciones"
    ADD CONSTRAINT "suscripciones_organizacion_id_key" UNIQUE ("organizacion_id");



ALTER TABLE ONLY "public"."suscripciones"
    ADD CONSTRAINT "suscripciones_pkey" PRIMARY KEY ("id");



CREATE INDEX "cuestionario_evaluaciones_miembro_idx" ON "public"."cuestionario_evaluaciones" USING "btree" ("organizacion_miembro_id", "organizacion_id", "iniciada_en" DESC);



CREATE INDEX "cuestionario_opciones_pregunta_idx" ON "public"."cuestionario_opciones" USING "btree" ("pregunta_id");



CREATE INDEX "cuestionario_preguntas_version_idx" ON "public"."cuestionario_preguntas" USING "btree" ("version_id");



CREATE INDEX "cuestionario_respuestas_evaluacion_idx" ON "public"."cuestionario_respuestas" USING "btree" ("evaluacion_id");



CREATE UNIQUE INDEX "cuestionario_respuestas_texto_unico" ON "public"."cuestionario_respuestas" USING "btree" ("evaluacion_id", "pregunta_id") WHERE ("opcion_id" IS NULL);



CREATE INDEX "cuestionario_resultados_evaluacion_idx" ON "public"."cuestionario_resultados" USING "btree" ("evaluacion_id");



CREATE INDEX "idx_coral_invitaciones_org_estado" ON "public"."organizacion_invitaciones" USING "btree" ("organizacion_id", "estado");



CREATE INDEX "idx_coral_miembros_org_estado" ON "public"."organizacion_miembros" USING "btree" ("organizacion_id", "estado");



CREATE INDEX "idx_coral_miembros_usuario_estado" ON "public"."organizacion_miembros" USING "btree" ("usuario_id", "estado");



CREATE INDEX "idx_coral_solicitudes_org_estado" ON "public"."organizacion_solicitudes" USING "btree" ("organizacion_id", "estado");



CREATE UNIQUE INDEX "uq_coral_solicitud_pendiente" ON "public"."organizacion_solicitudes" USING "btree" ("organizacion_id", "usuario_id") WHERE ("estado" = 'pendiente'::"text");



CREATE OR REPLACE TRIGGER "coral_organizaciones_updated_at" BEFORE UPDATE ON "public"."organizaciones" FOR EACH ROW EXECUTE FUNCTION "public"."coral_set_updated_at"();



CREATE OR REPLACE TRIGGER "coral_suscripciones_updated_at" BEFORE UPDATE ON "public"."suscripciones" FOR EACH ROW EXECUTE FUNCTION "public"."coral_set_updated_at"();



CREATE OR REPLACE TRIGGER "cuestionario_respuestas_validar" BEFORE INSERT OR UPDATE ON "public"."cuestionario_respuestas" FOR EACH ROW EXECUTE FUNCTION "public"."coral_validar_respuesta_cuestionario"();



ALTER TABLE ONLY "public"."cuestionario_evaluaciones"
    ADD CONSTRAINT "cuestionario_evaluaciones_membresia_fk" FOREIGN KEY ("organizacion_miembro_id", "organizacion_id") REFERENCES "public"."organizacion_miembros"("id", "organizacion_id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_evaluaciones"
    ADD CONSTRAINT "cuestionario_evaluaciones_version_id_fkey" FOREIGN KEY ("version_id") REFERENCES "public"."cuestionario_versiones"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_opciones"
    ADD CONSTRAINT "cuestionario_opciones_pregunta_id_fkey" FOREIGN KEY ("pregunta_id") REFERENCES "public"."cuestionario_preguntas"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_preguntas"
    ADD CONSTRAINT "cuestionario_preguntas_version_id_fkey" FOREIGN KEY ("version_id") REFERENCES "public"."cuestionario_versiones"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_respuestas"
    ADD CONSTRAINT "cuestionario_respuestas_evaluacion_fk" FOREIGN KEY ("evaluacion_id", "version_id") REFERENCES "public"."cuestionario_evaluaciones"("id", "version_id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_respuestas"
    ADD CONSTRAINT "cuestionario_respuestas_opcion_fk" FOREIGN KEY ("opcion_id", "pregunta_id") REFERENCES "public"."cuestionario_opciones"("id", "pregunta_id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_respuestas"
    ADD CONSTRAINT "cuestionario_respuestas_pregunta_fk" FOREIGN KEY ("pregunta_id", "version_id") REFERENCES "public"."cuestionario_preguntas"("id", "version_id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."cuestionario_resultados"
    ADD CONSTRAINT "cuestionario_resultados_evaluacion_id_fkey" FOREIGN KEY ("evaluacion_id") REFERENCES "public"."cuestionario_evaluaciones"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."organizacion_invitaciones"
    ADD CONSTRAINT "organizacion_invitaciones_creado_por_fkey" FOREIGN KEY ("creado_por") REFERENCES "auth"."users"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."organizacion_invitaciones"
    ADD CONSTRAINT "organizacion_invitaciones_organizacion_id_fkey" FOREIGN KEY ("organizacion_id") REFERENCES "public"."organizaciones"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizacion_invitaciones"
    ADD CONSTRAINT "organizacion_invitaciones_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "public"."organizacion_roles"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."organizacion_miembro_roles"
    ADD CONSTRAINT "organizacion_miembro_roles_organizacion_miembro_id_organiz_fkey" FOREIGN KEY ("organizacion_miembro_id", "organizacion_id") REFERENCES "public"."organizacion_miembros"("id", "organizacion_id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizacion_miembro_roles"
    ADD CONSTRAINT "organizacion_miembro_roles_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "public"."organizacion_roles"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."organizacion_miembros"
    ADD CONSTRAINT "organizacion_miembros_organizacion_id_fkey" FOREIGN KEY ("organizacion_id") REFERENCES "public"."organizaciones"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizacion_miembros"
    ADD CONSTRAINT "organizacion_miembros_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizacion_solicitudes"
    ADD CONSTRAINT "organizacion_solicitudes_organizacion_id_fkey" FOREIGN KEY ("organizacion_id") REFERENCES "public"."organizaciones"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizacion_solicitudes"
    ADD CONSTRAINT "organizacion_solicitudes_revisado_por_fkey" FOREIGN KEY ("revisado_por") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."organizacion_solicitudes"
    ADD CONSTRAINT "organizacion_solicitudes_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."organizaciones"
    ADD CONSTRAINT "organizaciones_propietario_id_fkey" FOREIGN KEY ("propietario_id") REFERENCES "auth"."users"("id") ON DELETE RESTRICT;



ALTER TABLE ONLY "public"."suscripciones"
    ADD CONSTRAINT "suscripciones_organizacion_id_fkey" FOREIGN KEY ("organizacion_id") REFERENCES "public"."organizaciones"("id") ON DELETE CASCADE;



CREATE POLICY "coral_invites_admin_read" ON "public"."organizacion_invitaciones" FOR SELECT TO "authenticated" USING ("public"."coral_es_admin"("organizacion_id"));



CREATE POLICY "coral_member_roles_read" ON "public"."organizacion_miembro_roles" FOR SELECT TO "authenticated" USING ("public"."coral_es_miembro_activo"("organizacion_id"));



CREATE POLICY "coral_members_read" ON "public"."organizacion_miembros" FOR SELECT TO "authenticated" USING ("public"."coral_es_miembro_activo"("organizacion_id"));



CREATE POLICY "coral_org_read" ON "public"."organizaciones" FOR SELECT TO "authenticated" USING ("public"."coral_es_miembro_activo"("id"));



CREATE POLICY "coral_org_update" ON "public"."organizaciones" FOR UPDATE TO "authenticated" USING ("public"."coral_es_admin"("id")) WITH CHECK ("public"."coral_es_admin"("id"));



CREATE POLICY "coral_requests_read" ON "public"."organizacion_solicitudes" FOR SELECT TO "authenticated" USING ((("usuario_id" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."coral_es_admin"("organizacion_id")));



CREATE POLICY "coral_roles_read" ON "public"."organizacion_roles" FOR SELECT TO "authenticated" USING (true);



CREATE POLICY "coral_subscriptions_admin_read" ON "public"."suscripciones" FOR SELECT TO "authenticated" USING ("public"."coral_es_admin"("organizacion_id"));



ALTER TABLE "public"."cuestionario_evaluaciones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_evaluaciones_insertar" ON "public"."cuestionario_evaluaciones" FOR INSERT TO "authenticated" WITH CHECK ((("estado" = 'en_progreso'::"text") AND (EXISTS ( SELECT 1
   FROM "public"."organizacion_miembros" "m"
  WHERE (("m"."id" = "cuestionario_evaluaciones"."organizacion_miembro_id") AND ("m"."organizacion_id" = "cuestionario_evaluaciones"."organizacion_id") AND ("m"."usuario_id" = ( SELECT "auth"."uid"() AS "uid")) AND ("m"."estado" = 'activo'::"text") AND "public"."coral_es_miembro_activo"("m"."organizacion_id")))) AND (EXISTS ( SELECT 1
   FROM "public"."cuestionario_versiones" "v"
  WHERE (("v"."id" = "cuestionario_evaluaciones"."version_id") AND ("v"."estado" = 'publicada'::"text"))))));



CREATE POLICY "cuestionario_evaluaciones_lectura" ON "public"."cuestionario_evaluaciones" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."organizacion_miembros" "m"
  WHERE (("m"."id" = "cuestionario_evaluaciones"."organizacion_miembro_id") AND ("m"."organizacion_id" = "cuestionario_evaluaciones"."organizacion_id") AND (("m"."usuario_id" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."coral_es_admin"("m"."organizacion_id"))))));



ALTER TABLE "public"."cuestionario_opciones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_opciones_lectura" ON "public"."cuestionario_opciones" FOR SELECT TO "authenticated" USING ((("activa" = true) AND (EXISTS ( SELECT 1
   FROM ("public"."cuestionario_preguntas" "p"
     JOIN "public"."cuestionario_versiones" "v" ON (("v"."id" = "p"."version_id")))
  WHERE (("p"."id" = "cuestionario_opciones"."pregunta_id") AND ("v"."estado" = 'publicada'::"text"))))));



ALTER TABLE "public"."cuestionario_preguntas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_preguntas_lectura" ON "public"."cuestionario_preguntas" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM "public"."cuestionario_versiones" "v"
  WHERE (("v"."id" = "cuestionario_preguntas"."version_id") AND ("v"."estado" = 'publicada'::"text")))));



ALTER TABLE "public"."cuestionario_respuestas" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_respuestas_insertar" ON "public"."cuestionario_respuestas" FOR INSERT TO "authenticated" WITH CHECK (((EXISTS ( SELECT 1
   FROM ("public"."cuestionario_evaluaciones" "e"
     JOIN "public"."organizacion_miembros" "m" ON ((("m"."id" = "e"."organizacion_miembro_id") AND ("m"."organizacion_id" = "e"."organizacion_id"))))
  WHERE (("e"."id" = "cuestionario_respuestas"."evaluacion_id") AND ("e"."version_id" = "cuestionario_respuestas"."version_id") AND ("e"."estado" = 'en_progreso'::"text") AND ("m"."usuario_id" = "auth"."uid"()) AND ("m"."estado" = 'activo'::"text") AND "public"."coral_es_miembro_activo"("e"."organizacion_id")))) AND (EXISTS ( SELECT 1
   FROM ("public"."cuestionario_preguntas" "p"
     JOIN "public"."cuestionario_versiones" "v" ON (("v"."id" = "p"."version_id")))
  WHERE (("p"."id" = "cuestionario_respuestas"."pregunta_id") AND ("p"."version_id" = "cuestionario_respuestas"."version_id") AND ("v"."estado" = 'publicada'::"text"))))));



CREATE POLICY "cuestionario_respuestas_lectura" ON "public"."cuestionario_respuestas" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM ("public"."cuestionario_evaluaciones" "e"
     JOIN "public"."organizacion_miembros" "m" ON ((("m"."id" = "e"."organizacion_miembro_id") AND ("m"."organizacion_id" = "e"."organizacion_id"))))
  WHERE (("e"."id" = "cuestionario_respuestas"."evaluacion_id") AND (("m"."usuario_id" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."coral_es_admin"("e"."organizacion_id"))))));



ALTER TABLE "public"."cuestionario_resultados" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_resultados_lectura" ON "public"."cuestionario_resultados" FOR SELECT TO "authenticated" USING ((EXISTS ( SELECT 1
   FROM ("public"."cuestionario_evaluaciones" "e"
     JOIN "public"."organizacion_miembros" "m" ON ((("m"."id" = "e"."organizacion_miembro_id") AND ("m"."organizacion_id" = "e"."organizacion_id"))))
  WHERE (("e"."id" = "cuestionario_resultados"."evaluacion_id") AND (("m"."usuario_id" = ( SELECT "auth"."uid"() AS "uid")) OR "public"."coral_es_admin"("e"."organizacion_id"))))));



ALTER TABLE "public"."cuestionario_versiones" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "cuestionario_versiones_lectura" ON "public"."cuestionario_versiones" FOR SELECT TO "authenticated" USING (("estado" = 'publicada'::"text"));



ALTER TABLE "public"."organizacion_invitaciones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."organizacion_miembro_roles" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."organizacion_miembros" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."organizacion_roles" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."organizacion_solicitudes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."organizaciones" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."suscripciones" ENABLE ROW LEVEL SECURITY;


GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_aceptar_invitacion"("p_token_hash" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_aceptar_invitacion"("p_token_hash" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_aceptar_invitacion"("p_token_hash" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_cambiar_plan"("p_organizacion_id" "uuid", "p_plan" "text", "p_estado" "text", "p_periodo_hasta" timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_cambiar_plan"("p_organizacion_id" "uuid", "p_plan" "text", "p_estado" "text", "p_periodo_hasta" timestamp with time zone) TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_crear_invitacion"("p_organizacion_id" "uuid", "p_email" "text", "p_rol_codigo" "text", "p_token_hash" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_crear_invitacion"("p_organizacion_id" "uuid", "p_email" "text", "p_rol_codigo" "text", "p_token_hash" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_crear_invitacion"("p_organizacion_id" "uuid", "p_email" "text", "p_rol_codigo" "text", "p_token_hash" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_es_admin"("p_organizacion_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_es_admin"("p_organizacion_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_es_admin"("p_organizacion_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_es_miembro_activo"("p_organizacion_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_es_miembro_activo"("p_organizacion_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_es_miembro_activo"("p_organizacion_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_finalizar_evaluacion_cuestionario"("p_evaluacion_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_finalizar_evaluacion_cuestionario"("p_evaluacion_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_finalizar_evaluacion_cuestionario"("p_evaluacion_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_guardar_respuesta_cuestionario"("p_evaluacion_id" "uuid", "p_pregunta_id" "uuid", "p_opcion_ids" "uuid"[], "p_respuesta_texto" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_guardar_respuesta_cuestionario"("p_evaluacion_id" "uuid", "p_pregunta_id" "uuid", "p_opcion_ids" "uuid"[], "p_respuesta_texto" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_guardar_respuesta_cuestionario"("p_evaluacion_id" "uuid", "p_pregunta_id" "uuid", "p_opcion_ids" "uuid"[], "p_respuesta_texto" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_limite_plan"("p_plan" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_limite_plan"("p_plan" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_revisar_solicitud"("p_solicitud_id" "uuid", "p_aprobar" boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_revisar_solicitud"("p_solicitud_id" "uuid", "p_aprobar" boolean) TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_revisar_solicitud"("p_solicitud_id" "uuid", "p_aprobar" boolean) TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_revocar_invitacion"("p_invitacion_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_revocar_invitacion"("p_invitacion_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_revocar_invitacion"("p_invitacion_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_set_updated_at"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_set_updated_at"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_solicitar_ingreso"("p_organizacion_id" "uuid", "p_mensaje" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_solicitar_ingreso"("p_organizacion_id" "uuid", "p_mensaje" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_solicitar_ingreso"("p_organizacion_id" "uuid", "p_mensaje" "text") TO "service_role";



GRANT ALL ON FUNCTION "public"."coral_validar_respuesta_cuestionario"() TO "anon";
GRANT ALL ON FUNCTION "public"."coral_validar_respuesta_cuestionario"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."coral_validar_respuesta_cuestionario"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."coral_verificar_cupo"("p_organizacion_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."coral_verificar_cupo"("p_organizacion_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."crear_organizacion"("p_nombre" "text", "p_slug" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."crear_organizacion"("p_nombre" "text", "p_slug" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."crear_organizacion"("p_nombre" "text", "p_slug" "text") TO "service_role";



GRANT ALL ON TABLE "public"."cuestionario_evaluaciones" TO "service_role";
GRANT SELECT,INSERT ON TABLE "public"."cuestionario_evaluaciones" TO "authenticated";



GRANT ALL ON TABLE "public"."cuestionario_opciones" TO "service_role";
GRANT SELECT ON TABLE "public"."cuestionario_opciones" TO "authenticated";



GRANT ALL ON TABLE "public"."cuestionario_preguntas" TO "service_role";
GRANT SELECT ON TABLE "public"."cuestionario_preguntas" TO "authenticated";



GRANT ALL ON TABLE "public"."cuestionario_respuestas" TO "service_role";
GRANT SELECT,INSERT ON TABLE "public"."cuestionario_respuestas" TO "authenticated";



GRANT ALL ON TABLE "public"."cuestionario_resultados" TO "service_role";
GRANT SELECT ON TABLE "public"."cuestionario_resultados" TO "authenticated";



GRANT ALL ON TABLE "public"."cuestionario_versiones" TO "service_role";
GRANT SELECT ON TABLE "public"."cuestionario_versiones" TO "authenticated";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizacion_invitaciones" TO "authenticated";
GRANT ALL ON TABLE "public"."organizacion_invitaciones" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizacion_miembro_roles" TO "authenticated";
GRANT ALL ON TABLE "public"."organizacion_miembro_roles" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizacion_miembros" TO "authenticated";
GRANT ALL ON TABLE "public"."organizacion_miembros" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizacion_roles" TO "authenticated";
GRANT ALL ON TABLE "public"."organizacion_roles" TO "service_role";



GRANT ALL ON SEQUENCE "public"."organizacion_roles_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."organizacion_roles_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."organizacion_roles_id_seq" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizacion_solicitudes" TO "authenticated";
GRANT ALL ON TABLE "public"."organizacion_solicitudes" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."organizaciones" TO "authenticated";
GRANT ALL ON TABLE "public"."organizaciones" TO "service_role";



GRANT SELECT,MAINTAIN ON TABLE "public"."suscripciones" TO "authenticated";
GRANT ALL ON TABLE "public"."suscripciones" TO "service_role";



ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";







