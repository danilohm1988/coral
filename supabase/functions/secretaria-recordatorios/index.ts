import { createClient } from 'npm:@supabase/supabase-js@2';
import { cert, getApps, initializeApp } from 'npm:firebase-admin/app';
import { getMessaging } from 'npm:firebase-admin/messaging';

type Cargo = {
  id: string;
  organizacion_id: string;
  nombre: string;
  asignado_miembro_id: string | null;
};
type Recordatorio = {
  acta_id: string;
  organizacion_id: string;
  cargo_id: string | null;
  tipo: 'reunion_manana' | 'informe_pendiente';
  clave: string;
  user_id: string;
  route: string;
  titulo: string;
  cuerpo: string;
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function fechaLaPaz(): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/La_Paz',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date());
}

function diasHasta(fecha: string, hoy: string): number {
  return Math.round(
    (Date.parse(`${fecha}T00:00:00Z`) - Date.parse(`${hoy}T00:00:00Z`)) /
      86_400_000,
  );
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'Método no permitido.' }, 405);
  const cronSecret = Deno.env.get('SECRETARIA_CRON_SECRET');
  if (!cronSecret || request.headers.get('x-cron-secret') !== cronSecret) {
    return json({ error: 'No autorizado.' }, 401);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const accountJson = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');
  if (!supabaseUrl || !serviceKey) {
    return json({ error: 'Faltan secretos de Supabase.' }, 500);
  }

  try {
    const supabase = createClient(supabaseUrl, serviceKey);
    const webUrl = Deno.env.get('CORAL_WEB_URL')?.replace(/\/$/, '');
    const serviceAccount = accountJson ? JSON.parse(accountJson) : null;
    const firebase = serviceAccount
      ? getApps()[0] ?? initializeApp({ credential: cert(serviceAccount) })
      : null;
    const messaging = firebase ? getMessaging(firebase) : null;

    let pushEnviados = 0;
    const puedePush = messaging != null;
    const { data: bandeja, error: bandejaError } = puedePush
      ? await supabase
      .from('coral_notificaciones')
      .select('id, usuario_id, titulo, mensaje, ruta, push_enviado_en')
      .is('push_enviado_en', null)
      .order('creada_en')
      .limit(100)
      : { data: [], error: null };
    if (bandejaError) throw bandejaError;

    for (const aviso of bandeja ?? []) {
      if (!aviso.push_enviado_en && messaging) {
        const { data: dispositivos, error: dispositivosError } = await supabase
          .from('coral_dispositivos_push')
          .select('installation_id')
          .eq('user_id', aviso.usuario_id);
        if (dispositivosError) throw dispositivosError;
        const fids = (dispositivos ?? []).map((fila) => fila.installation_id);
        let entregado = fids.length === 0;
        for (const fid of fids) {
          try {
            await messaging.send({
              fid,
              notification: { title: aviso.titulo, body: aviso.mensaje },
              data: { route: aviso.ruta, notification_id: aviso.id },
              android: { priority: 'high' },
            });
            entregado = true;
            pushEnviados++;
          } catch (error) {
            const codigo = (error as { code?: string }).code;
            if (codigo === 'messaging/registration-token-not-registered' ||
                codigo === 'messaging/invalid-registration-token') {
              await supabase.from('coral_dispositivos_push')
                .delete().eq('installation_id', fid);
            } else {
              console.error('No se pudo enviar el push de Coral:', codigo ?? error);
            }
          }
        }
        if (entregado) {
          await supabase.from('coral_notificaciones')
            .update({ push_enviado_en: new Date().toISOString() })
            .eq('id', aviso.id);
        }
      }
    }

    const hoy = fechaLaPaz();
    const fechaLimite = new Date(Date.parse(`${hoy}T00:00:00Z`) + 3 * 86_400_000)
      .toISOString().slice(0, 10);

    const { data: actas, error: actasError } = await supabase
      .from('organizacion_actas')
      .select('id, organizacion_id, titulo, fecha_reunion, hora_inicio, estado')
      .eq('estado', 'borrador')
      .gte('fecha_reunion', hoy)
      .lte('fecha_reunion', fechaLimite);
    if (actasError) throw actasError;

    const recordatorios: Recordatorio[] = [];
    for (const acta of actas ?? []) {
      const dias = diasHasta(acta.fecha_reunion, hoy);
      const { data: cargos, error: cargosError } = await supabase
        .from('organizacion_cargos_directiva')
        .select('id, organizacion_id, nombre, asignado_miembro_id')
        .eq('organizacion_id', acta.organizacion_id)
        .not('asignado_miembro_id', 'is', null);
      if (cargosError) throw cargosError;
      const directiva = (cargos ?? []) as Cargo[];
      const miembroIds = [...new Set(directiva.map((cargo) => cargo.asignado_miembro_id!))];
      if (miembroIds.length === 0) continue;
      const { data: miembros, error: miembrosError } = await supabase
        .from('organizacion_miembros')
        .select('id, usuario_id')
        .eq('organizacion_id', acta.organizacion_id)
        .eq('estado', 'activo')
        .in('id', miembroIds);
      if (miembrosError) throw miembrosError;
      const usuarioPorMiembro = new Map(
        (miembros ?? []).map((miembro) => [miembro.id, miembro.usuario_id]),
      );

      if (dias === 1) {
        for (const userId of new Set(miembros?.map((miembro) => miembro.usuario_id) ?? [])) {
          const cargoUsuario = directiva.find((cargo) =>
            cargo.asignado_miembro_id &&
            usuarioPorMiembro.get(cargo.asignado_miembro_id) === userId);
          recordatorios.push({
            acta_id: acta.id,
            organizacion_id: acta.organizacion_id,
            cargo_id: null,
            tipo: 'reunion_manana',
            clave: `${acta.id}:reunion_manana:${userId}`,
            user_id: userId,
            route: cargoUsuario
              ? `/organizacion/${acta.organizacion_id}/cartera/${cargoUsuario.id}`
              : `/organizacion/${acta.organizacion_id}`,
            titulo: 'Reunión de directiva mañana',
            cuerpo: `${acta.titulo} · ${String(acta.hora_inicio ?? '').slice(0, 5) || 'Revisa la hora en Coral'}`,
          });
        }
      }

      if (dias === 3 || dias === 0) {
        const { data: informes, error: informesError } = await supabase
          .from('organizacion_acta_informes_cargos')
          .select('cargo_id')
          .eq('acta_id', acta.id);
        if (informesError) throw informesError;
        const informados = new Set((informes ?? []).map((informe) => informe.cargo_id));
        for (const cargo of directiva) {
          if (informados.has(cargo.id) || !cargo.asignado_miembro_id) continue;
          const userId = usuarioPorMiembro.get(cargo.asignado_miembro_id);
          if (!userId) continue;
          recordatorios.push({
            acta_id: acta.id,
            organizacion_id: acta.organizacion_id,
            cargo_id: cargo.id,
            tipo: 'informe_pendiente',
            clave: `${acta.id}:informe_pendiente:${dias === 3 ? '3dias' : 'hoy'}:${cargo.id}:${userId}`,
            user_id: userId,
            route: `/organizacion/${acta.organizacion_id}/cartera/${cargo.id}`,
            titulo: 'Informe pendiente para Secretaría',
            cuerpo: `Falta enviar el informe de ${cargo.nombre} para ${acta.titulo}.`,
          });
        }
      }
    }

    if (recordatorios.length === 0) {
      return json({ enviados: 0, push: pushEnviados, fecha: hoy });
    }
    const claves = recordatorios.map((recordatorio) => recordatorio.clave);
    const { data: yaEnviados, error: enviadosError } = await supabase
      .from('secretaria_recordatorios_enviados')
      .select('clave')
      .in('clave', claves);
    if (enviadosError) throw enviadosError;
    const existentes = new Set((yaEnviados ?? []).map((fila) => fila.clave));
    const pendientes = recordatorios.filter((recordatorio) => !existentes.has(recordatorio.clave));
    const userIds = [...new Set(pendientes.map((recordatorio) => recordatorio.user_id))];
    if (userIds.length === 0) return json({ enviados: 0, push: pushEnviados, fecha: hoy });

    const { data: dispositivos, error: dispositivosError } = await supabase
      .from('coral_dispositivos_push')
      .select('installation_id, user_id')
      .in('user_id', userIds);
    if (dispositivosError) throw dispositivosError;

    let enviados = 0;
    const clavesExitosas = new Set<string>();
    for (const recordatorio of pendientes) {
      const fids = (dispositivos ?? [])
        .filter((dispositivo) => dispositivo.user_id === recordatorio.user_id)
        .map((dispositivo) => dispositivo.installation_id);
      if (fids.length === 0) continue;
      for (const fid of fids) {
        try {
          if (!messaging) continue;
          await messaging.send({
            fid,
            notification: { title: recordatorio.titulo, body: recordatorio.cuerpo },
            data: {
              route: recordatorio.route,
              acta_id: recordatorio.acta_id,
              tipo: recordatorio.tipo,
            },
            android: { priority: 'high' },
            apns: { payload: { aps: { sound: 'default' } } },
            ...(webUrl
              ? { webpush: { fcmOptions: { link: `${webUrl}${recordatorio.route}` } } }
              : {}),
          });
          clavesExitosas.add(recordatorio.clave);
          enviados++;
        } catch (error) {
          const codigo = (error as { code?: string }).code;
          if (codigo === 'messaging/registration-token-not-registered' ||
              codigo === 'messaging/invalid-registration-token') {
            await supabase.from('coral_dispositivos_push').delete().eq('installation_id', fid);
          } else {
            console.error('Error enviando notificación FCM:', codigo ?? error);
          }
        }
      }
    }

    if (clavesExitosas.size > 0) {
      const enviadosRows = pendientes
        .filter((recordatorio) => clavesExitosas.has(recordatorio.clave))
        .map((recordatorio) => ({
          organizacion_id: recordatorio.organizacion_id,
          acta_id: recordatorio.acta_id,
          cargo_id: recordatorio.cargo_id,
          tipo: recordatorio.tipo,
          clave: recordatorio.clave,
        }));
      const { error } = await supabase
        .from('secretaria_recordatorios_enviados')
        .upsert(enviadosRows, { onConflict: 'clave', ignoreDuplicates: true });
      if (error) throw error;
    }
    return json({ enviados, push: pushEnviados, fecha: hoy });
  } catch (error) {
    console.error('Falló el envío de recordatorios de Secretaría:', error);
    return json({ error: 'No se pudieron procesar los recordatorios.' }, 500);
  }
});
