-- Tokens de Firebase Cloud Messaging por usuario/dispositivo.
-- El token es dato operativo y solo el usuario dueño puede registrarlo o verlo.
CREATE TABLE IF NOT EXISTS public.coral_dispositivos_push (
  device_token text PRIMARY KEY CHECK (length(btrim(device_token)) BETWEEN 20 AND 4096),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  plataforma text NOT NULL CHECK (plataforma IN ('android','ios','web','otra')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS coral_dispositivos_push_usuario_idx
  ON public.coral_dispositivos_push(user_id);

ALTER TABLE public.coral_dispositivos_push ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.coral_dispositivos_push FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.coral_dispositivos_push TO authenticated;
GRANT SELECT, DELETE ON public.coral_dispositivos_push TO service_role;
GRANT SELECT ON public.organizacion_actas,
  public.organizacion_cargos_directiva,
  public.organizacion_miembros,
  public.organizacion_acta_informes_cargos
  TO service_role;

DROP POLICY IF EXISTS coral_dispositivos_push_propietario
  ON public.coral_dispositivos_push;
CREATE POLICY coral_dispositivos_push_propietario
ON public.coral_dispositivos_push FOR ALL TO authenticated
USING (user_id=(SELECT auth.uid()))
WITH CHECK (user_id=(SELECT auth.uid()));

CREATE TABLE IF NOT EXISTS public.secretaria_recordatorios_enviados (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organizacion_id uuid NOT NULL REFERENCES public.organizaciones(id) ON DELETE CASCADE,
  acta_id uuid NOT NULL REFERENCES public.organizacion_actas(id) ON DELETE CASCADE,
  cargo_id uuid REFERENCES public.organizacion_cargos_directiva(id) ON DELETE CASCADE,
  tipo text NOT NULL CHECK (tipo IN ('reunion_manana','informe_pendiente')),
  clave text NOT NULL UNIQUE,
  enviado_en timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS secretaria_recordatorios_acta_idx
  ON public.secretaria_recordatorios_enviados(acta_id, enviado_en);

-- La tabla de deduplicación se opera desde una función Edge con service role.
ALTER TABLE public.secretaria_recordatorios_enviados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.secretaria_recordatorios_enviados FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.secretaria_recordatorios_enviados TO service_role;

NOTIFY pgrst, 'reload schema';
