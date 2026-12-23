-- Permite guardar el nombre y cargo de varias personas responsables por tarea.
ALTER TABLE public.organizacion_acta_acuerdos
  DROP CONSTRAINT IF EXISTS organizacion_acta_acuerdos_responsable_check;

ALTER TABLE public.organizacion_acta_acuerdos
  ADD CONSTRAINT organizacion_acta_acuerdos_responsable_check
  CHECK (length(btrim(responsable)) BETWEEN 2 AND 4000);

NOTIFY pgrst, 'reload schema';
