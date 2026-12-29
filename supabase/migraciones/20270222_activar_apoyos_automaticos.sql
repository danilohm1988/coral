-- Activa el mantenimiento del equipo de cargos basado en afinidad.
-- Se separa de la migración 20270220 para no modificar una migración ya aplicada.
BEGIN;

CREATE OR REPLACE FUNCTION public.coral_refrescar_apoyos_por_cuestionario()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF OLD.estado IS DISTINCT FROM NEW.estado AND NEW.estado='completada' THEN
    PERFORM public.coral_actualizar_apoyos_automaticos(NEW.organizacion_id);
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrescar_apoyos_por_cuestionario() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_evaluacion_zz_refrescar_apoyos
  ON public.cuestionario_evaluaciones;
CREATE TRIGGER coral_evaluacion_zz_refrescar_apoyos
AFTER UPDATE OF estado ON public.cuestionario_evaluaciones
FOR EACH ROW EXECUTE FUNCTION public.coral_refrescar_apoyos_por_cuestionario();

CREATE OR REPLACE FUNCTION public.coral_refrescar_apoyos_por_cargo()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM public.coral_actualizar_apoyos_automaticos(NEW.organizacion_id);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.coral_refrescar_apoyos_por_cargo() FROM PUBLIC;
DROP TRIGGER IF EXISTS coral_cargo_refrescar_apoyos_automaticos
  ON public.organizacion_cargos_directiva;
CREATE TRIGGER coral_cargo_refrescar_apoyos_automaticos
AFTER INSERT OR UPDATE OF equipo_apoyo_automatico, afinidad_codigo, asignado_miembro_id
ON public.organizacion_cargos_directiva FOR EACH ROW
EXECUTE FUNCTION public.coral_refrescar_apoyos_por_cargo();

-- Incorpora personas que ya tenían evaluación completada y resultado de afinidad.
DO $$
DECLARE v_organizacion_id uuid;
BEGIN
  FOR v_organizacion_id IN SELECT id FROM public.organizaciones LOOP
    PERFORM public.coral_actualizar_apoyos_automaticos(v_organizacion_id);
  END LOOP;
END;
$$;

NOTIFY pgrst, 'reload schema';
COMMIT;
