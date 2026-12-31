-- Limpieza única de datos de prueba del módulo Tesorería.
-- Alcance: coral jesus es mi luz (a1534844-2a4d-478e-a182-ccb7b0cae659).
-- Quita la referencia al QR de recepción de prueba. Reinicia los saldos iniciales
-- para que Tesorería registre el corte real antes de comenzar el libro de caja.

BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.organizaciones
    WHERE id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
      AND lower(btrim(nombre)) = 'coral jesus es mi luz'
  ) THEN
    RAISE EXCEPTION 'Se canceló la limpieza: no coincide el ID y nombre de la organización.';
  END IF;
END;
$$;

-- Quitar primero cierres de prueba; así los movimientos de esos períodos
-- quedan habilitados para borrarse por las reglas de período cerrado.
DELETE FROM public.tesoreria_cierres
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

-- Primero se eliminan movimientos. Borrar antes las solicitudes intentaría
-- desvincular gastos y activaría la regla que exige aprobación.
DELETE FROM public.tesoreria_movimientos
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

DELETE FROM public.tesoreria_solicitudes_gasto
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

DELETE FROM public.tesoreria_actividades
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

-- Los triggers registran las eliminaciones anteriores; también se quita ese
-- historial de prueba para que Tesorería comience con el registro limpio.
DELETE FROM public.tesoreria_movimientos_auditoria
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

DELETE FROM public.tesoreria_actividades_auditoria
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

-- Reinicia el corte inicial y deja Tesorería sin un QR de prueba configurado.
UPDATE public.tesoreria_configuracion
SET qr_recepcion_path = NULL,
    saldo_inicial_efectivo = 0,
    saldo_inicial_qr = 0,
    saldo_inicial_desde = NULL,
    updated_at = now()
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

COMMIT;

-- Comprobación: las cinco tablas operativas y sus auditorías deben quedar en 0.
SELECT 'movimientos' AS tabla, count(*) AS registros
FROM public.tesoreria_movimientos
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
UNION ALL
SELECT 'actividades', count(*)
FROM public.tesoreria_actividades
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
UNION ALL
SELECT 'solicitudes_gasto', count(*)
FROM public.tesoreria_solicitudes_gasto
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
UNION ALL
SELECT 'cierres', count(*)
FROM public.tesoreria_cierres
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
UNION ALL
SELECT 'auditoria_movimientos', count(*)
FROM public.tesoreria_movimientos_auditoria
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid
UNION ALL
SELECT 'auditoria_actividades', count(*)
FROM public.tesoreria_actividades_auditoria
WHERE organizacion_id = 'a1534844-2a4d-478e-a182-ccb7b0cae659'::uuid;

-- Los archivos de Storage no se borran desde SQL. Esta consulta lista los
-- comprobantes y QR de prueba que puedes borrar en Storage > tesoreria_comprobantes.
SELECT name AS archivo_de_prueba
FROM storage.objects
WHERE bucket_id = 'tesoreria_comprobantes'
  AND name LIKE 'a1534844-2a4d-478e-a182-ccb7b0cae659/%'
ORDER BY name;
