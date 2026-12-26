# Configurar notificaciones push de Coral

Coral ya tiene el cliente Flutter, el registro privado de dispositivos y la función Edge que envía recordatorios de Secretaría. Para que Firebase los entregue con la aplicación cerrada hay que enlazar un proyecto real y configurar sus credenciales fuera del repositorio.

## 1. Crear las aplicaciones en Firebase

En el proyecto Firebase existente `coral-c570f` registra estas aplicaciones:

- Android: `com.example.coral` (es el `applicationId` actual de `android/app/build.gradle.kts`).
- iOS: `com.example.coral` (es el `PRODUCT_BUNDLE_IDENTIFIER` actual de Runner).
- Web: el dominio donde se publica Coral.

En la configuración del proyecto copia el API key, Project ID, Sender ID y los App IDs de las aplicaciones. Son datos de configuración del cliente. En Cloud Messaging genera la clave VAPID para Web y configura una clave de autenticación APNs para iOS. APNs requiere una cuenta Apple Developer y que su clave esté cargada en Firebase.

En el proyecto iOS también se debe activar la capacidad **Push Notifications** para Runner en Xcode y usar el perfil de firma que incluya el entitlement APNs.

La dependencia actual de Firebase Messaging requiere iOS 15 o posterior. Por eso el mínimo de iOS del proyecto se actualizó de 13 a 15; Android y Web no tienen ese cambio.

## 2. Ejecutar Coral con la configuración pública del cliente

Los archivos `google-services.json` de Android y `GoogleService-Info.plist` de iOS ya están instalados y vinculados al proyecto. Las opciones públicas de ambas apps están configuradas como valores predeterminados en Flutter; para Android/iOS no hace falta pasar `--dart-define` de Firebase. Web todavía necesita registrar su app, configurar sus valores y generar una clave VAPID.

Después de ejecutar las migraciones 19 y 20, ejecutar `20270121_secretaria_push_fid.sql` y `20270122_notificaciones_app_correo.sql`. Firebase Messaging actual usa Firebase Installation IDs (FID) para dirigirse a cada instalación de Coral. La migración 20270122 crea una bandeja personal y registra avisos cuando asignan tareas o publican avisos para la organización. Ejecuta también `20270123_quitar_correo_notificaciones.sql` si se aplicó una versión anterior de la migración 20270122, `20270124_secretaria_editar_informes_notificar.sql` para habilitar correcciones y avisar a Secretaría cuando llega un informe, `20270125_calendario_actividades_organizacion.sql` para el calendario compartido y `20270126_calendario_notificaciones.sql` para avisar cuando se agenda, reprograma o cancela una actividad.

Pasa los valores como `--dart-define`; no los escribas dentro del código fuente:

```powershell
flutter run -d R5CT90FPX0F `
  --dart-define=FIREBASE_API_KEY=API_KEY `
  --dart-define=FIREBASE_PROJECT_ID=coral-c570f `
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=SENDER_ID `
  --dart-define=FIREBASE_ANDROID_APP_ID=ANDROID_APP_ID `
  --dart-define=FIREBASE_IOS_APP_ID=IOS_APP_ID `
  --dart-define=FIREBASE_IOS_BUNDLE_ID=com.example.coral `
  --dart-define=FIREBASE_WEB_APP_ID=WEB_APP_ID `
  --dart-define=FIREBASE_AUTH_DOMAIN=coral-c570f.firebaseapp.com `
  --dart-define=FIREBASE_STORAGE_BUCKET=STORAGE_BUCKET_DE_FIREBASE `
  --dart-define=FIREBASE_WEB_VAPID_KEY=WEB_PUSH_CERTIFICATE_KEY
```

Para publicar Web, incluye los mismos `--dart-define` en `flutter build web` y reemplaza los valores `REPLACE_WITH_...` de `web/firebase-messaging-sw.js` con la configuración de la aplicación web.

Al iniciar sesión, Coral solicita permiso de notificaciones y registra el token del dispositivo en Supabase. El usuario debe aceptar el permiso en cada plataforma.

## 3. Activar el emisor programado en Supabase

En Firebase crea una clave privada de cuenta de servicio para enviar push. Guarda el JSON únicamente como secreto de la función Edge; nunca lo agregues a GitHub ni al cliente Flutter.

```powershell
supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON='JSON_COMPLETO_DE_LA_CUENTA_DE_SERVICIO' SECRETARIA_CRON_SECRET='UN_SECRETO_LARGO_ALEATORIO' CORAL_WEB_URL='https://DOMINIO_DE_CORAL'
supabase functions deploy secretaria-recordatorios
```

En Supabase configura un Scheduled Trigger cada cinco minutos que haga `POST` a:

```text
https://PROJECT_REF.supabase.co/functions/v1/secretaria-recordatorios
```

Incluye el encabezado `x-cron-secret` con el mismo valor de `SECRETARIA_CRON_SECRET`. La función envía push pendientes, avisa un día antes de la reunión a los cargos ocupados y recuerda los informes faltantes tres días antes y el mismo día de la reunión.

## 4. Comportamiento y prueba

- Android muestra los avisos del sistema aunque Coral esté en segundo plano o cerrada, sujeto a permisos del dispositivo y Firebase.
- iOS nativo necesita APNs. Una alternativa sin membresía Apple es la versión web instalada en la pantalla de inicio en iOS 16.4 o posterior; debe publicarse por HTTPS y el usuario debe permitir las notificaciones.
- En Web el navegador debe conceder permiso y el sitio debe estar publicado por HTTPS; el service worker mantiene la recepción cuando la pestaña está cerrada.
- La bandeja de Coral muestra avisos de tareas y mensajes de la organización con su estado de lectura. Al publicar un aviso o asignar una tarea, Supabase crea la notificación para los miembros correspondientes.
- La bandeja sigue disponible aunque no se configure ningún servicio de correo.
- Al tocar un aviso, Coral abre la pantalla de Secretaría del acta correspondiente.

Sin estos valores, Firebase Messaging permanece desactivado y Coral sigue abriendo normalmente; no se enviarán avisos push.
