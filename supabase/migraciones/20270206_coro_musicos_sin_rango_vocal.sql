BEGIN;

ALTER TABLE public.coro_integrantes
  DROP CONSTRAINT IF EXISTS coro_integrantes_voz_check;

ALTER TABLE public.coro_integrantes
  ADD CONSTRAINT coro_integrantes_voz_check
  CHECK (voz IN ('soprano', 'contralto', 'tenor', 'bajo', 'pendiente', 'musico'));

NOTIFY pgrst, 'reload schema';
COMMIT;
