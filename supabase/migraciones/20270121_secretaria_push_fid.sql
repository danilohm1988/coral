-- firebase_messaging 17 registra FIDs (Firebase Installation IDs), no tokens FCM.
-- Los identificadores guardados por la API anterior no sirven como FIDs.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='coral_dispositivos_push'
      AND column_name='device_token'
  ) AND NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public'
      AND table_name='coral_dispositivos_push'
      AND column_name='installation_id'
  ) THEN
    DELETE FROM public.coral_dispositivos_push;
    ALTER TABLE public.coral_dispositivos_push
      RENAME COLUMN device_token TO installation_id;
  END IF;
END $$;

DO $$
BEGIN
  ALTER TABLE public.coral_dispositivos_push
    DROP CONSTRAINT IF EXISTS coral_dispositivos_push_device_token_check;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.coral_dispositivos_push'::regclass
      AND conname='coral_dispositivos_push_installation_id_check'
  ) THEN
    ALTER TABLE public.coral_dispositivos_push
      ADD CONSTRAINT coral_dispositivos_push_installation_id_check
      CHECK (length(btrim(installation_id)) BETWEEN 20 AND 4096);
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
