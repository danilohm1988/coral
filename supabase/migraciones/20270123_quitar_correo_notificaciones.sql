-- Si se ejecutó la versión anterior de la migración 20270122, elimina
-- los campos de Resend y conserva la bandeja y el envío push de Firebase.
DO $$
BEGIN
  IF to_regclass('public.coral_notificaciones') IS NOT NULL THEN
    DROP INDEX IF EXISTS public.coral_notificaciones_pendientes_envio_idx;
    ALTER TABLE public.coral_notificaciones
      DROP COLUMN IF EXISTS correo_enviado_en,
      DROP COLUMN IF EXISTS correo_error;
    CREATE INDEX IF NOT EXISTS coral_notificaciones_pendientes_envio_idx
      ON public.coral_notificaciones(creada_en)
      WHERE push_enviado_en IS NULL;
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
