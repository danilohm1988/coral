import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/utils/pdf_web_download_stub.dart'
    if (dart.library.js_interop) '../../../../core/utils/pdf_web_download_web.dart'
    as pdf_export;

class TesoreriaScreen extends StatefulWidget {
  final String organizacionId;
  const TesoreriaScreen({super.key, required this.organizacionId});

  @override
  State<TesoreriaScreen> createState() => _TesoreriaScreenState();
}

class _TesoreriaScreenState extends State<TesoreriaScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _puedeVerDetalle = false;
  bool _puedeEditar = false;
  bool _guardando = false;
  String? _error;
  String? _miembroId;
  String? _cargoId;
  String? _cargoNombre;
  String? _cargoTareas;
  String? _qrRecepcionPath;
  String? _qrRecepcionUrl;
  DateTime? _saldoInicialDesde;
  String _filtro = 'todos';
  String _modoEstadistica = 'mes';
  DateTime _fechaEstadistica = DateTime.now();
  String? _actividadEstadisticaId;
  double _saldoPublico = 0;
  double _saldoEfectivo = 0;
  double _saldoQr = 0;
  double _saldoInicialEfectivo = 0;
  double _saldoInicialQr = 0;
  bool _puedeAprobarGastos = false;
  List<Map<String, dynamic>> _actividades = [];
  List<Map<String, dynamic>> _movimientos = [];
  List<Map<String, dynamic>> _auditoria = [];
  List<Map<String, dynamic>> _solicitudesGasto = [];
  List<Map<String, dynamic>> _cierres = [];
  List<String> _personasOrganizacion = [];
  static const List<String> _categoriasBase = [
    'Transporte',
    'Donación',
    'Ofrenda',
  ];
  List<String>? _categoriasEconomicas = _categoriasBase;
  List<String> get _categoriasDisponibles =>
      _categoriasEconomicas ?? _categoriasBase;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final usuarioId = _db.auth.currentUser?.id;
      if (usuarioId == null) throw Exception('Inicia sesión para continuar.');
      final membresia = await _db
          .from('organizacion_miembros')
          .select('id')
          .eq('organizacion_id', widget.organizacionId)
          .eq('usuario_id', usuarioId)
          .eq('estado', 'activo')
          .maybeSingle();
      if (membresia == null) {
        throw Exception('No tienes membresía activa en Coral.');
      }
      final miembroId = membresia['id'].toString();
      final consultasIniciales = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('tesoreria_configuracion')
            .select(
              'qr_recepcion_path, saldo_inicial_efectivo, saldo_inicial_qr, saldo_inicial_desde',
            )
            .eq('organizacion_id', widget.organizacionId)
            .maybeSingle(),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, tareas')
            .eq('organizacion_id', widget.organizacionId)
            .eq('asignado_miembro_id', miembroId),
        _db.rpc(
          'coral_puede_ver_resumen_tesoreria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_puede_gestionar_tesoreria',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_resumen_actividades_economicas',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_tesoreria_saldos_actuales',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db.rpc(
          'coral_puede_aprobar_gasto',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
      ]);
      final configuracion = consultasIniciales[0] as Map<String, dynamic>?;
      final qrPath = configuracion?['qr_recepcion_path']?.toString();
      final saldoInicialEfectivo =
          (configuracion?['saldo_inicial_efectivo'] as num?)?.toDouble() ?? 0;
      final saldoInicialQr =
          (configuracion?['saldo_inicial_qr'] as num?)?.toDouble() ?? 0;
      final saldoInicialDesde = DateTime.tryParse(
        configuracion?['saldo_inicial_desde']?.toString() ?? '',
      );
      String? qrUrl;
      if (qrPath != null && qrPath.isNotEmpty) {
        try {
          qrUrl = await _db.storage
              .from('tesoreria_comprobantes')
              .createSignedUrl(qrPath, 3600);
        } catch (_) {}
      }
      final cargos = List<Map<String, dynamic>>.from(
        consultasIniciales[1] as List,
      );
      final cargo =
          cargos
              .where(
                (c) =>
                    c['nombre'].toString().toLowerCase().startsWith('tesorer'),
              )
              .isNotEmpty
          ? cargos.firstWhere(
              (c) => c['nombre'].toString().toLowerCase().startsWith('tesorer'),
            )
          : (cargos.isEmpty ? null : cargos.first);
      final puedeVerResumen = consultasIniciales[2] as bool;
      final puedeEditar = consultasIniciales[3] as bool;
      if (!puedeVerResumen) {
        throw Exception('No tienes acceso al resumen de Tesorería.');
      }
      final resumenCompleto = List<Map<String, dynamic>>.from(
        consultasIniciales[4] as List,
      );
      final saldosActuales = consultasIniciales[5] as List;
      final puedeAprobar = consultasIniciales[6] as bool;
      final saldoFila = saldosActuales.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(saldosActuales.first);
      final saldoEfectivo = (saldoFila['efectivo'] as num?)?.toDouble() ?? 0;
      final saldoQr = (saldoFila['qr'] as num?)?.toDouble() ?? 0;
      final saldo = (saldoFila['total'] as num?)?.toDouble() ?? 0;
      final publicas = resumenCompleto.where((r) => r['id'] != null).toList();
      List<Map<String, dynamic>> actividades = publicas;
      var movimientos = <Map<String, dynamic>>[];
      var categoriasEconomicas = _categoriasDisponibles;
      var personasOrganizacion = <String>[];
      var auditoria = <Map<String, dynamic>>[];
      var solicitudesGasto = <Map<String, dynamic>>[];
      var cierres = <Map<String, dynamic>>[];
      if (puedeEditar) {
        final detalles = await Future.wait<dynamic>(<Future<dynamic>>[
          _cargarPersonasOrganizacion(),
          _db
              .from('tesoreria_actividades')
              .select('id, nombre, fecha, responsable, created_at')
              .eq('organizacion_id', widget.organizacionId)
              .order('fecha', ascending: false)
              .order('created_at', ascending: false),
          _db
              .from('tesoreria_movimientos')
              .select(
                'id, actividad_id, tipo, categoria, descripcion, beneficiario, monto, fecha, referencia, forma_pago, comprobante_path, registrado_por, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('fecha', ascending: false)
              .order('created_at', ascending: false),
          _db.rpc(
            'coral_tesoreria_nombres_registradores',
            params: {'p_organizacion_id': widget.organizacionId},
          ),
          _db
              .from('tesoreria_movimientos_auditoria')
              .select(
                'id, accion, movimiento_id, antes, despues, actor_id, ocurrido_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('ocurrido_en', ascending: false)
              .limit(30),
          _db
              .from('tesoreria_solicitudes_gasto')
              .select(
                'id, actividad_id, refrigerio_solicitud_id, culto_familiar_evento_id, categoria, descripcion, beneficiario, monto, solicitado_por, estado, aprobada_por, aprobada_en, nota_aprobacion, movimiento_id, pagada_por, pagada_en, forma_pago_reportada, comprobante_pago_reportado_path, referencia_pago_reportada, pago_reportado_por, pago_reportado_en, cargo_solicitante_id, cargo_solicitante_nombre, es_anticipo, actividad_nombre, forma_entrega, comprobante_entrega_path, referencia_entrega, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('created_at', ascending: false),
          _db
              .from('tesoreria_cierres')
              .select(
                'id, periodo_tipo, fecha_inicio, fecha_fin, saldo_sistema_efectivo, saldo_sistema_qr, saldo_contado_efectivo, saldo_observado_qr, nota, cerrado_por, estado, revisado_por, nota_revision, cerrado_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .order('fecha_inicio', ascending: false),
        ]);
        personasOrganizacion = List<String>.from(detalles[0] as List);
        final rows = detalles[1] as List;
        actividades = List<Map<String, dynamic>>.from(rows).map((a) {
          final coincidencias = publicas
              .where((r) => r['id'] == a['id'])
              .toList();
          final resumenActividad = coincidencias.isEmpty
              ? null
              : coincidencias.first;
          return {
            ...a,
            'ganancia': resumenActividad?['ganancia'] ?? 0,
            'saldo_caja': saldo,
          };
        }).toList();
        final filasMovimiento = List<Map<String, dynamic>>.from(
          detalles[2] as List,
        );
        const categoriasQuitadas = {
          'comida',
          'compra para hacer el almuerzo',
          'materiales',
          'otro',
          'otros',
          'servicios',
          'venta',
        };
        final categoriasGuardadas = filasMovimiento
            .map((m) => m['categoria']?.toString().trim() ?? '')
            .where(
              (nombre) =>
                  nombre.isNotEmpty &&
                  !categoriasQuitadas.contains(nombre.toLowerCase()),
            )
            .map(
              (nombre) =>
                  nombre.toLowerCase() == 'ofrenda' ? 'Ofrenda' : nombre,
            )
            .toSet();
        categoriasEconomicas = <String>{
          ..._categoriasDisponibles,
          ...categoriasGuardadas,
        }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        final nombresRegistradores = <String, String>{};
        final registradores = detalles[3] as List;
        for (final registrador in registradores) {
          nombresRegistradores[registrador['usuario_id'].toString()] =
              registrador['nombre'].toString();
        }
        final idsRegistradoresMovimientos = filasMovimiento
            .map((movimiento) => movimiento['registrado_por']?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toSet()
            .toList();
        if (idsRegistradoresMovimientos.isNotEmpty) {
          try {
            final perfilesRegistradores = await _db
                .from('perfiles_miembros')
                .select('usuario_id, nombre_completo')
                .inFilter('usuario_id', idsRegistradoresMovimientos);
            for (final perfil in perfilesRegistradores) {
              final nombre = perfil['nombre_completo']?.toString().trim() ?? '';
              if (nombre.isNotEmpty) {
                nombresRegistradores[perfil['usuario_id'].toString()] = nombre;
              }
            }
          } catch (_) {
            // El RPC sigue dando nombres a quienes no puede leer este perfil.
          }
        }
        if (nombresRegistradores.isEmpty) {
          for (final movimiento in filasMovimiento) {
            final id = movimiento['registrado_por']?.toString() ?? '';
            final idCorto = id.length > 8 ? id.substring(0, 8) : id;
            nombresRegistradores[id] = 'Usuario $idCorto';
          }
        }
        final movimientosConNombres = filasMovimiento.map((movimiento) {
          final registrador = movimiento['registrado_por']?.toString() ?? '';
          final idCorto = registrador.length > 8
              ? registrador.substring(0, 8)
              : registrador;
          return {
            ...movimiento,
            'registrado_por_nombre':
                nombresRegistradores[registrador] ?? 'Usuario ($idCorto)',
          };
        }).toList();
        movimientos = await Future.wait<Map<String, dynamic>>(
          movimientosConNombres.map((movimiento) async {
            final path = movimiento['comprobante_path']?.toString();
            String? url;
            if (path != null && path.isNotEmpty) {
              try {
                url = await _db.storage
                    .from('tesoreria_comprobantes')
                    .createSignedUrl(path, 3600);
              } catch (_) {}
            }
            return {...movimiento, 'comprobante_url': url};
          }),
        );
        auditoria = List<Map<String, dynamic>>.from(detalles[4] as List);
        final solicitudes = detalles[5] as List;
        solicitudesGasto = List<Map<String, dynamic>>.from(solicitudes).map((
          s,
        ) {
          final id = s['solicitado_por']?.toString() ?? '';
          return {
            ...s,
            'solicitado_por_nombre': nombresRegistradores[id] ?? 'Miembro',
          };
        }).toList();
        final idsAnticipos = solicitudesGasto
            .where((s) => s['es_anticipo'] == true)
            .map((s) => s['id'].toString())
            .toList();
        if (idsAnticipos.isNotEmpty) {
          final rendiciones = await Future.wait<dynamic>(<Future<dynamic>>[
            _db
                .from('tesoreria_anticipo_gastos')
                .select('id, solicitud_gasto_id, fecha, descripcion, monto, forma_pago, comprobante_path')
                .inFilter('solicitud_gasto_id', idsAnticipos)
                .order('fecha'),
            _db
                .from('tesoreria_anticipo_devoluciones')
                .select('id, solicitud_gasto_id, monto, forma_pago, comprobante_path, estado, reportado_en, movimiento_id')
                .inFilter('solicitud_gasto_id', idsAnticipos)
                .order('reportado_en'),
          ]);
          final gastosPorSolicitud = <String, List<Map<String, dynamic>>>{};
          for (final gasto in List<Map<String, dynamic>>.from(rendiciones[0] as List)) {
            gastosPorSolicitud.putIfAbsent(gasto['solicitud_gasto_id'].toString(), () => []).add(gasto);
          }
          final devolucionesPorSolicitud = <String, List<Map<String, dynamic>>>{};
          for (final devolucion in List<Map<String, dynamic>>.from(rendiciones[1] as List)) {
            devolucionesPorSolicitud.putIfAbsent(devolucion['solicitud_gasto_id'].toString(), () => []).add(devolucion);
          }
          solicitudesGasto = solicitudesGasto.map((solicitud) {
            final id = solicitud['id'].toString();
            return {
              ...solicitud,
              'anticipo_gastos': gastosPorSolicitud[id] ?? const <Map<String, dynamic>>[],
              'anticipo_devoluciones': devolucionesPorSolicitud[id] ?? const <Map<String, dynamic>>[],
            };
          }).toList();
        }
        cierres = List<Map<String, dynamic>>.from(detalles[6] as List);
      }
      if (!puedeEditar && puedeAprobar) {
        final solicitudesAprobables = List<Map<String, dynamic>>.from(
          await _db
              .from('tesoreria_solicitudes_gasto')
              .select(
                'id, actividad_id, refrigerio_solicitud_id, culto_familiar_evento_id, categoria, descripcion, beneficiario, monto, solicitado_por, estado, aprobada_por, aprobada_en, nota_aprobacion, movimiento_id, pagada_por, pagada_en, forma_pago_reportada, comprobante_pago_reportado_path, referencia_pago_reportada, pago_reportado_por, pago_reportado_en, cargo_solicitante_id, cargo_solicitante_nombre, es_anticipo, actividad_nombre, forma_entrega, comprobante_entrega_path, referencia_entrega, created_at',
              )
              .eq('organizacion_id', widget.organizacionId)
              .eq('estado', 'pendiente')
              .order('created_at', ascending: false),
        );
        solicitudesGasto = solicitudesAprobables
            .map((solicitud) => {
                  ...solicitud,
                  'solicitado_por_nombre': 'Miembro',
                  'anticipo_gastos': const <Map<String, dynamic>>[],
                  'anticipo_devoluciones': const <Map<String, dynamic>>[],
                })
            .toList();
      }
      if (!mounted) return;
      setState(() {
        _puedeVerDetalle = puedeEditar;
        _puedeEditar = puedeEditar;
        _miembroId = miembroId;
        _cargoId = cargo?['id']?.toString();
        _cargoNombre = cargo?['nombre']?.toString();
        _cargoTareas = cargo?['tareas']?.toString();
        _qrRecepcionPath = qrPath;
        _qrRecepcionUrl = qrUrl;
        _saldoInicialDesde = saldoInicialDesde;
        _saldoInicialEfectivo = saldoInicialEfectivo;
        _saldoInicialQr = saldoInicialQr;
        _saldoPublico = saldo;
        _saldoEfectivo = saldoEfectivo;
        _saldoQr = saldoQr;
        _puedeAprobarGastos = puedeAprobar;
        _actividades = actividades;
        _movimientos = movimientos;
        _categoriasEconomicas = categoriasEconomicas;
        _personasOrganizacion = personasOrganizacion;
        _auditoria = auditoria;
        _solicitudesGasto = solicitudesGasto;
        _cierres = cierres;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  double _monto(Map<String, dynamic> item) =>
      (item['monto'] as num?)?.toDouble() ?? 0;
  double _ganancia(Map<String, dynamic> item) =>
      (item['ganancia'] as num?)?.toDouble() ?? 0;
  String _dinero(num? value) =>
      'Bs ${(value ?? 0).toDouble().toStringAsFixed(2)}';
  String _fecha(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Fecha no disponible';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Widget _datoTesoreria(String etiqueta, String valor) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('$etiqueta: $valor'),
        ),
      );

  Future<List<String>> _cargarPersonasOrganizacion() async {
    final membresias = await _db
        .from('organizacion_miembros')
        .select('usuario_id')
        .eq('organizacion_id', widget.organizacionId)
        .eq('estado', 'activo');
    final ids = membresias
        .map((m) => m['usuario_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (ids.isEmpty) return [];

    final nombres = <String, String>{};
    try {
      final perfiles = await _db
          .from('perfiles_miembros')
          .select('usuario_id, nombre_completo')
          .inFilter('usuario_id', ids);
      for (final perfil in perfiles) {
        final nombre = perfil['nombre_completo']?.toString().trim() ?? '';
        if (nombre.isNotEmpty) {
          nombres[perfil['usuario_id'].toString()] = nombre;
        }
      }
    } catch (_) {
      // Some treasury users cannot read member profiles; use public account names below.
    }
    final faltantes = ids.where((id) => !nombres.containsKey(id)).toList();
    if (faltantes.isNotEmpty) {
      try {
        final usuarios = await _db
            .from('usuarios')
            .select('id, nombre, usuario')
            .inFilter('id', faltantes);
        for (final usuario in usuarios) {
          final nombre = usuario['nombre']?.toString().trim() ?? '';
          final alias = usuario['usuario']?.toString().trim() ?? '';
          final id = usuario['id'].toString();
          if (nombre.isNotEmpty) {
            nombres[id] = nombre;
          } else if (alias.isNotEmpty) {
            nombres[id] = '@$alias';
          }
        }
      } catch (_) {}
    }
    return ids
        .map((id) {
          final shortId = id.length > 8 ? id.substring(0, 8) : id;
          return nombres[id] ?? 'Miembro ($shortId)';
        })
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<String?> _buscarMiembroBeneficiario(String inicial) async {
    final busqueda = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          final termino = busqueda.text.trim().toLowerCase();
          final visibles = _personasOrganizacion
              .where((nombre) => nombre.toLowerCase().contains(termino))
              .toList();
          return AlertDialog(
            title: const Text('Elegir miembro beneficiario'),
            content: SizedBox(
              width: 440,
              height: 420,
              child: Column(
                children: [
                  TextField(
                    controller: busqueda,
                    autofocus: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Buscar miembro',
                    ),
                    onChanged: (_) => refresh(() {}),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: visibles.isEmpty
                        ? const Center(
                            child: Text('No se encontraron miembros.'),
                          )
                        : ListView.builder(
                            itemCount: visibles.length,
                            itemBuilder: (context, index) => ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(visibles[index]),
                              selected: visibles[index] == inicial,
                              onTap: () =>
                                  Navigator.pop(dialogContext, visibles[index]),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(busqueda.dispose);
  }

  Widget _campoBeneficiario(
    TextEditingController controller,
    void Function(VoidCallback fn) refresh,
  ) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          maxLength: 160,
          decoration: const InputDecoration(
            labelText: 'Beneficiario del egreso',
            hintText: 'Miembro o nombre de persona externa',
          ),
        ),
      ),
      const SizedBox(width: 6),
      IconButton(
        tooltip: 'Buscar miembro de la organización',
        onPressed: _personasOrganizacion.isEmpty
            ? null
            : () async {
                final nombre = await _buscarMiembroBeneficiario(
                  controller.text,
                );
                if (nombre != null) refresh(() => controller.text = nombre);
              },
        icon: const Icon(Icons.person_search_outlined),
      ),
    ],
  );

  Future<void> _editarActividad([Map<String, dynamic>? actual]) async {
    final nombre = TextEditingController(
      text: actual?['nombre']?.toString() ?? '',
    );
    final responsable = TextEditingController(
      text: actual?['responsable']?.toString() ?? '',
    );
    var fecha =
        DateTime.tryParse(actual?['fecha']?.toString() ?? '') ?? DateTime.now();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(
            actual == null ? 'Nueva actividad económica' : 'Editar actividad',
          ),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombre,
                  maxLength: 160,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de la actividad',
                    hintText: 'Almuerzo para vender',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Día de la actividad'),
                  subtitle: Text(_fecha(fecha.toIso8601String())),
                  trailing: const Icon(Icons.calendar_month_outlined),
                  onTap: () async {
                    final value = await showDatePicker(
                      context: context,
                      initialDate: fecha,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now().add(const Duration(days: 730)),
                    );
                    if (value != null) refresh(() => fecha = value);
                  },
                ),
                TextField(
                  controller: responsable,
                  maxLength: 160,
                  decoration: const InputDecoration(
                    labelText: 'Responsable de la actividad',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      nombre.dispose();
      responsable.dispose();
      return;
    }
    final userId = _db.auth.currentUser?.id;
    if (nombre.text.trim().length < 2 ||
        responsable.text.trim().length < 2 ||
        userId == null) {
      _mensaje('Completa el nombre de la actividad y su responsable.');
      nombre.dispose();
      responsable.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      final data = {
        'nombre': nombre.text.trim(),
        'responsable': responsable.text.trim(),
        'fecha':
            '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
        'actualizado_por': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (actual == null) {
        await _db.from('tesoreria_actividades').insert({
          ...data,
          'organizacion_id': widget.organizacionId,
          'creado_por': userId,
        });
      } else {
        await _db
            .from('tesoreria_actividades')
            .update(data)
            .eq('id', actual['id'].toString());
      }
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo guardar la actividad: $e');
    } finally {
      nombre.dispose();
      responsable.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _configurarSaldosIniciales() async {
    final efectivo = TextEditingController(
      text: _saldoInicialEfectivo.toStringAsFixed(2),
    );
    final qr = TextEditingController(text: _saldoInicialQr.toStringAsFixed(2));
    var fecha = _saldoInicialDesde ?? DateTime.now();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Saldos iniciales'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: efectivo,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Efectivo que había en caja',
                    prefixText: 'Bs ',
                  ),
                ),
                TextField(
                  controller: qr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Saldo inicial de cuenta QR',
                    prefixText: 'Bs ',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Desde esta fecha'),
                  subtitle: Text(_fecha(fecha.toIso8601String())),
                  trailing: const Icon(Icons.calendar_month_outlined),
                  onTap: () async {
                    final elegida = await showDatePicker(
                      context: context,
                      initialDate: fecha,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (elegida != null) refresh(() => fecha = elegida);
                  },
                ),
                const Text(
                  'Coral sumará los movimientos desde esta fecha a cada saldo inicial.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      efectivo.dispose();
      qr.dispose();
      return;
    }
    final saldoEfectivo = double.tryParse(
      efectivo.text.trim().replaceAll(',', '.'),
    );
    final saldoQr = double.tryParse(qr.text.trim().replaceAll(',', '.'));
    final userId = _db.auth.currentUser?.id;
    if (saldoEfectivo == null ||
        saldoQr == null ||
        saldoEfectivo < 0 ||
        saldoQr < 0 ||
        userId == null) {
      _mensaje('Escribe saldos válidos iguales o mayores que cero.');
      efectivo.dispose();
      qr.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.from('tesoreria_configuracion').upsert({
        'organizacion_id': widget.organizacionId,
        'qr_recepcion_path': _qrRecepcionPath,
        'saldo_inicial_efectivo': saldoEfectivo.toStringAsFixed(2),
        'saldo_inicial_qr': saldoQr.toStringAsFixed(2),
        'saldo_inicial_desde':
            '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
        'actualizado_por': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'organizacion_id');
      await _cargar();
      _mensaje('Saldos iniciales guardados.');
    } catch (e) {
      _mensaje('No se pudieron guardar los saldos iniciales: $e');
    } finally {
      efectivo.dispose();
      qr.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _subirQrRecepcion() async {
    final archivo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (archivo == null) return;
    final extension = archivo.name.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    if (contentType == null) {
      _mensaje('Usa una imagen JPG, PNG o WEBP para el QR.');
      return;
    }
    final userId = _db.auth.currentUser?.id;
    if (userId == null) {
      _mensaje('Tu sesión terminó. Inicia sesión nuevamente.');
      return;
    }
    setState(() => _guardando = true);
    String? archivoSubido;
    try {
      final nombre =
          '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.$extension';
      archivoSubido = '${widget.organizacionId}/qr_recepcion/$nombre';
      await _db.storage
          .from('tesoreria_comprobantes')
          .uploadBinary(
            archivoSubido,
            await archivo.readAsBytes(),
            fileOptions: FileOptions(contentType: contentType),
          );
      await _db.from('tesoreria_configuracion').upsert({
        'organizacion_id': widget.organizacionId,
        'qr_recepcion_path': archivoSubido,
        'actualizado_por': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'organizacion_id');
      final anterior = _qrRecepcionPath;
      if (anterior != null && anterior != archivoSubido) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([anterior]);
        } catch (_) {}
      }
      await _cargar();
      _mensaje('QR de recepción actualizado.');
    } catch (e) {
      if (archivoSubido != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([
            archivoSubido,
          ]);
        } catch (_) {}
      }
      _mensaje('No se pudo guardar el QR de recepción: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _solicitarGasto() async {
    final categoria = TextEditingController();
    final descripcion = TextEditingController();
    final beneficiario = TextEditingController();
    final monto = TextEditingController();
    var actividadId = '';
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Solicitar aprobación de gasto'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: categoria,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                  ),
                  TextField(
                    controller: descripcion,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: '¿Qué se necesita pagar?',
                    ),
                  ),
                  _campoBeneficiario(beneficiario, refresh),
                  TextField(
                    controller: monto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto solicitado',
                      prefixText: 'Bs ',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: actividadId,
                    decoration: const InputDecoration(
                      labelText: 'Actividad (opcional)',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Sin actividad específica'),
                      ),
                      ..._actividades.map(
                        (actividad) => DropdownMenuItem(
                          value: actividad['id'].toString(),
                          child: Text(actividad['nombre'].toString()),
                        ),
                      ),
                    ],
                    onChanged: (value) =>
                        refresh(() => actividadId = value ?? ''),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Todos los gastos deben aprobarse antes de registrarse como pagados.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Enviar solicitud'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      categoria.dispose();
      descripcion.dispose();
      beneficiario.dispose();
      monto.dispose();
      return;
    }
    final amount = double.tryParse(monto.text.trim().replaceAll(',', '.'));
    final userId = _db.auth.currentUser?.id;
    if (categoria.text.trim().length < 2 ||
        descripcion.text.trim().length < 2 ||
        beneficiario.text.trim().length < 2 ||
        amount == null ||
        amount <= 0 ||
        userId == null) {
      _mensaje('Completa categoría, motivo, beneficiario y monto válido.');
      categoria.dispose();
      descripcion.dispose();
      beneficiario.dispose();
      monto.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.from('tesoreria_solicitudes_gasto').insert({
        'organizacion_id': widget.organizacionId,
        'actividad_id': actividadId.isEmpty ? null : actividadId,
        'categoria': categoria.text.trim(),
        'descripcion': descripcion.text.trim(),
        'beneficiario': beneficiario.text.trim(),
        'monto': amount.toStringAsFixed(2),
        'solicitado_por': userId,
      });
      await _cargar();
      _mensaje('Solicitud enviada para aprobación.');
    } catch (e) {
      _mensaje('No se pudo enviar la solicitud: $e');
    } finally {
      categoria.dispose();
      descripcion.dispose();
      beneficiario.dispose();
      monto.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _resolverSolicitudGasto(
    Map<String, dynamic> solicitud,
    bool aprobar,
  ) async {
    final nota = TextEditingController();
    final continuar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(aprobar ? 'Aprobar gasto' : 'Rechazar gasto'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${solicitud['categoria']} · ${_dinero(_monto(solicitud))}'),
            Text('Beneficiario: ${solicitud['beneficiario']}'),
            const SizedBox(height: 10),
            TextField(
              controller: nota,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(aprobar ? 'Aprobar' : 'Rechazar'),
          ),
        ],
      ),
    );
    if (continuar != true) {
      nota.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_tesoreria_resolver_solicitud_gasto',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_aprobar': aprobar,
          'p_nota': nota.text.trim().isEmpty ? null : nota.text.trim(),
        },
      );
      await _cargar();
      _mensaje(aprobar ? 'Gasto aprobado.' : 'Solicitud rechazada.');
    } catch (e) {
      _mensaje('No se pudo revisar la solicitud: $e');
    } finally {
      nota.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _registrarPagoSolicitud(Map<String, dynamic> solicitud) async {
    var formaPago = solicitud['forma_pago_reportada']?.toString() ?? 'efectivo';
    XFile? comprobante;
    final comprobanteReportado = solicitud['comprobante_pago_reportado_path']
        ?.toString();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Registrar pago aprobado'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${solicitud['categoria']} · ${_dinero(_monto(solicitud))}'),
              Text('Beneficiario: ${solicitud['beneficiario']}'),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'efectivo', label: Text('Efectivo')),
                  ButtonSegment(value: 'qr', label: Text('QR')),
                ],
                selected: {formaPago},
                onSelectionChanged: (value) =>
                    refresh(() => formaPago = value.first),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final archivo = await ImagePicker().pickImage(
                    source: ImageSource.gallery,
                    imageQuality: 85,
                  );
                  if (archivo != null) refresh(() => comprobante = archivo);
                },
                icon: const Icon(Icons.attach_file),
                label: Text(
                  comprobante?.name ??
                      (formaPago == 'qr' && comprobanteReportado != null
                          ? 'Cambiar comprobante reportado'
                          : formaPago == 'qr'
                          ? 'Adjuntar comprobante QR (obligatorio)'
                          : 'Adjuntar recibo de efectivo (opcional)'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Registrar pago'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true) return;
    if (formaPago == 'qr' &&
        comprobante == null &&
        comprobanteReportado == null) {
      _mensaje('Adjunta el comprobante QR para registrar el pago.');
      return;
    }
    setState(() => _guardando = true);
    String? path = formaPago == 'qr' && comprobante == null
        ? comprobanteReportado
        : null;
    var subioComprobanteNuevo = false;
    try {
      final archivoComprobante = comprobante;
      if (archivoComprobante != null) {
        final extension = archivoComprobante.name.split('.').last.toLowerCase();
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (contentType == null) {
          _mensaje('Usa una imagen JPG, PNG o WEBP.');
          return;
        }
        final nombreArchivo =
            '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.$extension';
        path = solicitud['es_anticipo'] == true
            ? '${widget.organizacionId}/anticipos/${solicitud['id']}/entrega/$nombreArchivo'
            : '${widget.organizacionId}/$nombreArchivo';
        await _db.storage
            .from('tesoreria_comprobantes')
            .uploadBinary(
              path,
              await archivoComprobante.readAsBytes(),
              fileOptions: FileOptions(contentType: contentType),
            );
        subioComprobanteNuevo = true;
      }
      await _db.rpc(
        'coral_tesoreria_registrar_pago_solicitud',
        params: {
          'p_solicitud_id': solicitud['id'],
          'p_forma_pago': formaPago,
          'p_comprobante_path': path,
          'p_referencia': solicitud['referencia_pago_reportada'],
        },
      );
      await _cargar();
      _mensaje('Pago registrado en el libro de caja.');
    } catch (e) {
      if (path != null && subioComprobanteNuevo) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo registrar el pago: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _confirmarDevolucionAnticipo(
    Map<String, dynamic> devolucion,
  ) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirmar devolución'),
        content: Text(
          '¿Confirmas que recibiste ${_dinero(_monto(devolucion))} de devolución por ${devolucion['forma_pago'] == 'qr' ? 'QR' : 'efectivo'}? Al confirmar, se registrará como ingreso en el libro de caja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar recepción'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_tesoreria_anticipo_confirmar_devolucion',
        params: {'p_devolucion_id': devolucion['id']},
      );
      await _cargar();
      _mensaje('Devolución confirmada y registrada en el libro de caja.');
    } catch (error) {
      _mensaje('No se pudo confirmar la devolución: $error');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _verComprobantePagoSolicitud(
    Map<String, dynamic> solicitud,
  ) async {
    final path = solicitud['comprobante_pago_reportado_path']?.toString();
    if (path == null || path.isEmpty) return;
    try {
      final url = await _db.storage
          .from('tesoreria_comprobantes')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Comprobante enviado por Refrigerio'),
          content: SizedBox(
            width: 480,
            child: Image.network(url, fit: BoxFit.contain),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (e) {
      _mensaje('No se pudo abrir el comprobante: $e');
    }
  }

  Future<void> _verComprobanteAnticipo(String? path, String titulo) async {
    if (path == null || path.isEmpty) return;
    try {
      final url = await _db.storage
          .from('tesoreria_comprobantes')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(titulo),
          content: SizedBox(width: 480, child: Image.network(url, fit: BoxFit.contain)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cerrar')),
          ],
        ),
      );
    } catch (error) {
      _mensaje('No se pudo abrir el comprobante: $error');
    }
  }

  double _saldoSistemaHasta(DateTime fecha, String formaPago) {
    final limite = DateTime(fecha.year, fecha.month, fecha.day);
    final apertura = _saldoInicialDesde == null
        ? null
        : DateTime(
            _saldoInicialDesde!.year,
            _saldoInicialDesde!.month,
            _saldoInicialDesde!.day,
          );
    var saldo = apertura == null || !limite.isBefore(apertura)
        ? (formaPago == 'qr' ? _saldoInicialQr : _saldoInicialEfectivo)
        : 0.0;
    for (final movimiento in _movimientos) {
      final fechaMovimiento = DateTime.tryParse(
        movimiento['fecha']?.toString() ?? '',
      );
      if (fechaMovimiento == null || fechaMovimiento.isAfter(limite)) continue;
      if (apertura != null && fechaMovimiento.isBefore(apertura)) continue;
      if ((movimiento['forma_pago']?.toString() ?? 'efectivo') != formaPago) {
        continue;
      }
      saldo += movimiento['tipo'] == 'ingreso'
          ? _monto(movimiento)
          : -_monto(movimiento);
    }
    return saldo;
  }

  Future<void> _crearCierre() async {
    var tipo = 'dia';
    var fecha = DateTime.now();
    final efectivo = TextEditingController();
    final qr = TextEditingController();
    final nota = TextEditingController();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Conciliar y cerrar período'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'dia', label: Text('Día')),
                      ButtonSegment(value: 'mes', label: Text('Mes')),
                    ],
                    selected: {tipo},
                    onSelectionChanged: (value) =>
                        refresh(() => tipo = value.first),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tipo == 'dia' ? 'Día' : 'Mes'),
                    subtitle: Text(
                      tipo == 'dia'
                          ? _fecha(fecha.toIso8601String())
                          : '${fecha.month.toString().padLeft(2, '0')}/${fecha.year}',
                    ),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final elegida = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (elegida != null) refresh(() => fecha = elegida);
                    },
                  ),
                  TextField(
                    controller: efectivo,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Efectivo contado',
                      prefixText: 'Bs ',
                    ),
                  ),
                  TextField(
                    controller: qr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Saldo QR observado',
                      prefixText: 'Bs ',
                    ),
                  ),
                  TextField(
                    controller: nota,
                    maxLength: 500,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones',
                    ),
                  ),
                  const Text(
                    'El cierre mensual bloquea cambios en los movimientos de ese mes.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar cierre'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      efectivo.dispose();
      qr.dispose();
      nota.dispose();
      return;
    }
    final contadoEfectivo = double.tryParse(
      efectivo.text.trim().replaceAll(',', '.'),
    );
    final observadoQr = double.tryParse(qr.text.trim().replaceAll(',', '.'));
    if (contadoEfectivo == null ||
        observadoQr == null ||
        contadoEfectivo < 0 ||
        observadoQr < 0) {
      _mensaje('Ingresa saldos contados válidos.');
      efectivo.dispose();
      qr.dispose();
      nota.dispose();
      return;
    }
    final inicio = tipo == 'dia'
        ? DateTime(fecha.year, fecha.month, fecha.day)
        : DateTime(fecha.year, fecha.month, 1);
    final fin = tipo == 'dia'
        ? inicio
        : DateTime(fecha.year, fecha.month + 1, 0);
    final hoy = DateTime.now();
    if (!fin.isBefore(DateTime(hoy.year, hoy.month, hoy.day))) {
      _mensaje('Solo se puede cerrar un día o mes que ya terminó.');
      efectivo.dispose();
      qr.dispose();
      nota.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.from('tesoreria_cierres').insert({
        'organizacion_id': widget.organizacionId,
        'periodo_tipo': tipo,
        'fecha_inicio':
            '${inicio.year.toString().padLeft(4, '0')}-${inicio.month.toString().padLeft(2, '0')}-${inicio.day.toString().padLeft(2, '0')}',
        'fecha_fin':
            '${fin.year.toString().padLeft(4, '0')}-${fin.month.toString().padLeft(2, '0')}-${fin.day.toString().padLeft(2, '0')}',
        'saldo_sistema_efectivo': _saldoSistemaHasta(
          fin,
          'efectivo',
        ).toStringAsFixed(2),
        'saldo_sistema_qr': _saldoSistemaHasta(fin, 'qr').toStringAsFixed(2),
        'saldo_contado_efectivo': contadoEfectivo.toStringAsFixed(2),
        'saldo_observado_qr': observadoQr.toStringAsFixed(2),
        'nota': nota.text.trim().isEmpty ? null : nota.text.trim(),
        'cerrado_por': _db.auth.currentUser?.id,
      });
      await _cargar();
      _mensaje('Cierre guardado para revisión.');
    } catch (e) {
      _mensaje('No se pudo guardar el cierre: $e');
    } finally {
      efectivo.dispose();
      qr.dispose();
      nota.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _revisarCierre(Map<String, dynamic> cierre, bool aprobar) async {
    final nota = TextEditingController();
    final continuar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(aprobar ? 'Aprobar cierre' : 'Observar cierre'),
        content: TextField(
          controller: nota,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Nota (opcional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(aprobar ? 'Aprobar' : 'Observar'),
          ),
        ],
      ),
    );
    if (continuar != true) {
      nota.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_tesoreria_revisar_cierre',
        params: {
          'p_cierre_id': cierre['id'],
          'p_aprobar': aprobar,
          'p_nota': nota.text.trim().isEmpty ? null : nota.text.trim(),
        },
      );
      await _cargar();
      _mensaje(aprobar ? 'Cierre aprobado.' : 'Cierre observado.');
    } catch (e) {
      _mensaje('No se pudo revisar el cierre: $e');
    } finally {
      nota.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _editarMovimiento([
    Map<String, dynamic>? actual,
    String? actividadId,
  ]) async {
    final categoria = TextEditingController(
      text: actual?['categoria']?.toString() ?? '',
    );
    final descripcion = TextEditingController(
      text: actual?['descripcion']?.toString() ?? '',
    );
    final monto = TextEditingController(
      text: actual?['monto']?.toString() ?? '',
    );
    final referencia = TextEditingController(
      text: actual?['referencia']?.toString() ?? '',
    );
    final beneficiario = TextEditingController(
      text: actual?['beneficiario']?.toString() ?? '',
    );
    var categoriaSeleccionada = categoria.text;
    if (categoriaSeleccionada.isNotEmpty &&
        !_categoriasDisponibles.contains(categoriaSeleccionada)) {
      categoriaSeleccionada = '';
    }
    var tipo = actual?['tipo']?.toString() ?? 'ingreso';
    var formaPago = actual?['forma_pago']?.toString() ?? 'efectivo';
    XFile? comprobanteSeleccionado;
    var fecha =
        DateTime.tryParse(actual?['fecha']?.toString() ?? '') ?? DateTime.now();
    final idActividad = actividadId ?? actual?['actividad_id']?.toString();
    final actividadesCoincidentes = _actividades
        .where((a) => a['id'].toString() == idActividad)
        .toList();
    final nombreActividad = actividadesCoincidentes.isEmpty
        ? null
        : actividadesCoincidentes.first['nombre'].toString();
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(
            actual == null ? 'Registrar ingreso o egreso' : 'Editar movimiento',
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (nombreActividad != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Actividad'),
                      subtitle: Text(nombreActividad),
                    ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'ingreso',
                        label: Text('Ingreso'),
                        icon: Icon(Icons.add_circle_outline),
                      ),
                      ButtonSegment(
                        value: 'gasto',
                        label: Text('Gasto'),
                        icon: Icon(Icons.remove_circle_outline),
                      ),
                    ],
                    selected: {tipo},
                    onSelectionChanged: (value) =>
                        refresh(() => tipo = value.first),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Forma de pago',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'efectivo',
                        label: Text('Efectivo'),
                        icon: Icon(Icons.payments_outlined),
                      ),
                      ButtonSegment(
                        value: 'qr',
                        label: Text('QR'),
                        icon: Icon(Icons.qr_code_2_outlined),
                      ),
                    ],
                    selected: {formaPago},
                    onSelectionChanged: (value) =>
                        refresh(() => formaPago = value.first),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final archivo = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (archivo != null) {
                          refresh(() => comprobanteSeleccionado = archivo);
                        }
                      },
                      icon: const Icon(Icons.attach_file),
                      label: Text(
                        comprobanteSeleccionado?.name ??
                            (actual?['comprobante_path'] == null
                                ? (formaPago == 'qr'
                                      ? 'Adjuntar comprobante QR (obligatorio)'
                                      : 'Adjuntar recibo de efectivo (opcional)')
                                : 'Cambiar comprobante o recibo'),
                      ),
                    ),
                  ),
                  if (tipo == 'gasto')
                    _campoBeneficiario(beneficiario, refresh),
                  DropdownButtonFormField<String>(
                    initialValue: categoriaSeleccionada,
                    decoration: const InputDecoration(
                      labelText: 'Categoría',
                      helperText:
                          'Las categorías nuevas quedarán guardadas al registrar el movimiento.',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Seleccionar categoría'),
                      ),
                      ..._categoriasDisponibles.map(
                        (nombre) => DropdownMenuItem(
                          value: nombre,
                          child: Text(nombre),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: '__crear_categoria__',
                        child: Text('＋ Crear categoría nueva'),
                      ),
                    ],
                    onChanged: (valor) async {
                      if (valor == null) return;
                      if (valor != '__crear_categoria__') {
                        categoria.text = valor;
                        refresh(() => categoriaSeleccionada = valor);
                        return;
                      }
                      final nueva = TextEditingController();
                      final nombre = await showDialog<String>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Crear categoría'),
                          content: TextField(
                            controller: nueva,
                            autofocus: true,
                            maxLength: 100,
                            decoration: const InputDecoration(
                              labelText: 'Nombre de la categoría',
                              hintText: 'Ej. Alquiler de sonido',
                            ),
                            onSubmitted: (value) =>
                                Navigator.pop(dialogContext, value.trim()),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialogContext),
                              child: const Text('Cancelar'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(
                                dialogContext,
                                nueva.text.trim(),
                              ),
                              child: const Text('Usar categoría'),
                            ),
                          ],
                        ),
                      );
                      nueva.dispose();
                      final nombreLimpio = nombre?.trim() ?? '';
                      if (nombreLimpio.isEmpty) return;
                      if (nombreLimpio.length > 100) {
                        _mensaje(
                          'La categoría no puede superar 100 caracteres.',
                        );
                        return;
                      }
                      final existente = _categoriasDisponibles.where(
                        (item) =>
                            item.toLowerCase() == nombreLimpio.toLowerCase(),
                      );
                      final elegida = existente.isEmpty
                          ? nombreLimpio
                          : existente.first;
                      if (existente.isEmpty) {
                        _categoriasEconomicas =
                            [..._categoriasDisponibles, elegida]..sort(
                              (a, b) =>
                                  a.toLowerCase().compareTo(b.toLowerCase()),
                            );
                      }
                      categoria.text = elegida;
                      refresh(() => categoriaSeleccionada = elegida);
                    },
                  ),
                  TextField(
                    controller: descripcion,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: const InputDecoration(labelText: 'Descripción'),
                  ),
                  TextField(
                    controller: monto,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto en Bs',
                      prefixText: 'Bs ',
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha'),
                    subtitle: Text(_fecha(fecha.toIso8601String())),
                    trailing: const Icon(Icons.calendar_month_outlined),
                    onTap: () async {
                      final value = await showDatePicker(
                        context: context,
                        initialDate: fecha,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (value != null) refresh(() => fecha = value);
                    },
                  ),
                  TextField(
                    controller: referencia,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Comprobante o referencia (opcional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (guardar != true) {
      categoria.dispose();
      descripcion.dispose();
      monto.dispose();
      referencia.dispose();
      beneficiario.dispose();
      return;
    }
    if (tipo == 'gasto' && actual == null) {
      final montoSolicitado = double.tryParse(
        monto.text.trim().replaceAll(',', '.'),
      );
      final usuarioId = _db.auth.currentUser?.id;
      if (categoria.text.trim().length < 2 ||
          descripcion.text.trim().length < 2 ||
          beneficiario.text.trim().length < 2 ||
          montoSolicitado == null ||
          montoSolicitado <= 0 ||
          usuarioId == null) {
        _mensaje(
          'Completa la categoría, descripción, beneficiario y un monto válido.',
        );
      } else {
        setState(() => _guardando = true);
        try {
          await _db.from('tesoreria_solicitudes_gasto').insert({
            'organizacion_id': widget.organizacionId,
            'actividad_id': idActividad,
            'categoria': categoria.text.trim(),
            'descripcion': descripcion.text.trim(),
            'beneficiario': beneficiario.text.trim(),
            'monto': montoSolicitado.toStringAsFixed(2),
            'solicitado_por': usuarioId,
          });
          await _cargar();
          _mensaje(
            'Egreso enviado para aprobación. Aún no figura como pagado.',
          );
        } catch (e) {
          _mensaje('No se pudo enviar el egreso para aprobación: $e');
        } finally {
          if (mounted) setState(() => _guardando = false);
        }
      }
      categoria.dispose();
      descripcion.dispose();
      monto.dispose();
      referencia.dispose();
      beneficiario.dispose();
      return;
    }
    final amount = double.tryParse(monto.text.trim().replaceAll(',', '.'));
    final userId = _db.auth.currentUser?.id;
    if (categoria.text.trim().length < 2 ||
        descripcion.text.trim().length < 2 ||
        amount == null ||
        amount <= 0 ||
        userId == null ||
        (tipo == 'gasto' && beneficiario.text.trim().length < 2) ||
        (formaPago == 'qr' &&
            comprobanteSeleccionado == null &&
            (actual?['comprobante_path'] == null ||
                actual?['forma_pago'] != 'qr'))) {
      _mensaje(
        formaPago == 'qr' &&
                comprobanteSeleccionado == null &&
                actual?['comprobante_path'] == null
            ? 'Adjunta la foto del comprobante QR.'
            : 'Completa categoría, descripción y un monto mayor a cero.',
      );
      categoria.dispose();
      descripcion.dispose();
      monto.dispose();
      referencia.dispose();
      beneficiario.dispose();
      return;
    }
    setState(() => _guardando = true);
    String? comprobanteSubido;
    final comprobanteAnterior = actual?['comprobante_path']?.toString();
    try {
      String? comprobantePath;
      if (comprobanteSeleccionado != null) {
        final extension = comprobanteSeleccionado!.name
            .split('.')
            .last
            .toLowerCase();
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (contentType == null) {
          _mensaje('Usa una imagen JPG, PNG o WEBP para el comprobante.');
          return;
        }
        final archivo = comprobanteSeleccionado!;
        final nombreArchivo =
            '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}.$extension';
        comprobanteSubido = '${widget.organizacionId}/$nombreArchivo';
        await _db.storage
            .from('tesoreria_comprobantes')
            .uploadBinary(
              comprobanteSubido,
              await archivo.readAsBytes(),
              fileOptions: FileOptions(contentType: contentType),
            );
        comprobantePath = comprobanteSubido;
      } else if (actual?['forma_pago'] == formaPago) {
        comprobantePath = comprobanteAnterior;
      }
      final data = {
        'tipo': tipo,
        'categoria': categoria.text.trim(),
        'descripcion': descripcion.text.trim(),
        'monto': amount.toStringAsFixed(2),
        'fecha':
            '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
        'referencia': referencia.text.trim().isEmpty
            ? null
            : referencia.text.trim(),
        'actividad_id': idActividad,
        'forma_pago': formaPago,
        'comprobante_path': comprobantePath,
        'beneficiario': tipo == 'gasto' ? beneficiario.text.trim() : null,
        'actualizado_por': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (actual == null) {
        await _db.from('tesoreria_movimientos').insert({
          ...data,
          'organizacion_id': widget.organizacionId,
          'registrado_por': userId,
        });
      } else {
        await _db
            .from('tesoreria_movimientos')
            .update(data)
            .eq('id', actual['id'].toString());
      }
      if (comprobanteAnterior != null &&
          comprobanteAnterior != comprobantePath) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([
            comprobanteAnterior,
          ]);
        } catch (_) {}
      }
      await _cargar();
      _mensaje(
        actual == null ? 'Movimiento registrado.' : 'Movimiento actualizado.',
      );
    } catch (e) {
      if (comprobanteSubido != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([
            comprobanteSubido,
          ]);
        } catch (_) {}
      }
      _mensaje('No se pudo guardar: $e');
    } finally {
      categoria.dispose();
      descripcion.dispose();
      monto.dispose();
      referencia.dispose();
      beneficiario.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _eliminarMovimiento(Map<String, dynamic> item) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar movimiento'),
        content: Text(
          '¿Eliminar ${item['tipo']} de ${_dinero(_monto(item))}? El cambio quedará en la auditoría.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      await _db
          .from('tesoreria_movimientos')
          .delete()
          .eq('id', item['id'].toString());
      final comprobante = item['comprobante_path']?.toString();
      if (comprobante != null && comprobante.isNotEmpty) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([
            comprobante,
          ]);
        } catch (_) {}
      }
      await _cargar();
    } catch (e) {
      _mensaje('No se pudo eliminar: $e');
    }
  }

  Future<void> _verComprobante(String url) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Comprobante QR'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) =>
                const Text('No se pudo cargar la imagen del comprobante.'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _enviarInformeSecretaria() async {
    final hoy = DateTime.now();
    final periodo = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: hoy,
      initialDateRange: DateTimeRange(
        start: DateTime(hoy.year, hoy.month, 1),
        end: DateTime(hoy.year, hoy.month, hoy.day),
      ),
      helpText: 'Selecciona el período del informe para el acta',
      saveText: 'Continuar',
    );
    if (periodo == null) return;
    if (!mounted) return;
    if (_cargoId == null || _miembroId == null || _cargoNombre == null) {
      _mensaje('Este usuario no tiene un cargo de la directiva asignado.');
      return;
    }
    List<Map<String, dynamic>> actas;
    try {
      actas = List<Map<String, dynamic>>.from(
        await _db
            .from('organizacion_actas')
            .select('id, titulo, fecha_reunion')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'borrador')
            .gte(
              'fecha_reunion',
              DateTime.now().toIso8601String().substring(0, 10),
            )
            .order('fecha_reunion', ascending: false),
      );
    } catch (e) {
      _mensaje('No se pudieron consultar las reuniones abiertas: $e');
      return;
    }
    if (!mounted) return;
    if (actas.isEmpty) {
      _mensaje(
        'Secretaría debe crear el acta mensual en borrador antes de recibir este informe.',
      );
      return;
    }
    String? actaId;
    if (actas.length == 1) {
      actaId = actas.single['id'].toString();
    } else {
      actaId = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          var seleccion = actas.first['id'].toString();
          return StatefulBuilder(
            builder: (context, refresh) => AlertDialog(
              title: const Text('Enviar informe a Secretaría'),
              content: DropdownButtonFormField<String>(
                initialValue: seleccion,
                decoration: const InputDecoration(labelText: 'Reunión mensual'),
                items: actas
                    .map(
                      (acta) => DropdownMenuItem<String>(
                        value: acta['id'].toString(),
                        child: Text(
                          '${acta['titulo']} · ${_fecha(acta['fecha_reunion'])}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) =>
                    refresh(() => seleccion = value ?? seleccion),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, seleccion),
                  child: const Text('Continuar'),
                ),
              ],
            ),
          );
        },
      );
    }
    if (actaId == null) return;
    Map<String, dynamic>? repetido;
    try {
      repetido = await _db
          .from('organizacion_acta_informes_cargos')
          .select('id')
          .eq('acta_id', actaId)
          .eq('cargo_id', _cargoId!)
          .maybeSingle();
    } catch (e) {
      _mensaje('No se pudo verificar si ya se envió el informe: $e');
      return;
    }
    if (repetido != null) {
      _mensaje('El informe de $_cargoNombre ya fue enviado para esta reunión.');
      return;
    }

    final inicio = DateTime(
      periodo.start.year,
      periodo.start.month,
      periodo.start.day,
    );
    final fin = DateTime(periodo.end.year, periodo.end.month, periodo.end.day);
    final movimientos = _movimientos.where((m) {
      final fecha = DateTime.tryParse(m['fecha']?.toString() ?? '');
      return fecha != null && !fecha.isBefore(inicio) && !fecha.isAfter(fin);
    }).toList();
    double sumar(String tipo, String forma) => movimientos
        .where(
          (m) =>
              m['tipo'] == tipo &&
              (m['forma_pago']?.toString() ?? 'efectivo') == forma,
        )
        .fold<double>(0, (suma, m) => suma + _monto(m));
    final anterior = inicio.subtract(const Duration(days: 1));
    final anteriorEfectivo = _saldoSistemaHasta(anterior, 'efectivo');
    final anteriorQr = _saldoSistemaHasta(anterior, 'qr');
    final ingresosEfectivo = sumar('ingreso', 'efectivo');
    final ingresosQr = sumar('ingreso', 'qr');
    final gastosEfectivo = sumar('gasto', 'efectivo');
    final gastosQr = sumar('gasto', 'qr');
    final cierreEfectivo = anteriorEfectivo + ingresosEfectivo - gastosEfectivo;
    final cierreQr = anteriorQr + ingresosQr - gastosQr;
    final fechaRango =
        '${_fecha(inicio.toIso8601String())} al ${_fecha(fin.toIso8601String())}';
    final detalle = movimientos
        .take(100)
        .map(
          (m) =>
              '- ${_fecha(m['fecha'])} · ${m['tipo'] == 'ingreso' ? 'Ingreso' : 'Egreso'} · ${m['categoria']} · ${_dinero(_monto(m))} · ${m['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'}${(m['descripcion']?.toString().trim().isNotEmpty ?? false) ? ' · ${m['descripcion']}' : ''}',
        )
        .join('\n');
    var contenido = [
      'INFORME ECONÓMICO MENSUAL — $_cargoNombre',
      'Período informado: $fechaRango',
      'Saldo anterior: ${_dinero(anteriorEfectivo + anteriorQr)} (Efectivo: ${_dinero(anteriorEfectivo)}; QR: ${_dinero(anteriorQr)})',
      'Ingresos: ${_dinero(ingresosEfectivo + ingresosQr)} (Efectivo: ${_dinero(ingresosEfectivo)}; QR: ${_dinero(ingresosQr)})',
      'Egresos: ${_dinero(gastosEfectivo + gastosQr)} (Efectivo: ${_dinero(gastosEfectivo)}; QR: ${_dinero(gastosQr)})',
      'Saldo al cierre: ${_dinero(cierreEfectivo + cierreQr)} (Efectivo: ${_dinero(cierreEfectivo)}; QR: ${_dinero(cierreQr)})',
      'Movimientos incluidos: ${movimientos.length}${movimientos.length > 100 ? ' (se muestran los primeros 100)' : ''}',
      if (detalle.isNotEmpty) 'Detalle:\n$detalle',
    ].join('\n\n');
    if (contenido.length > 11800) {
      contenido =
          '${contenido.substring(0, 11800)}\n\n[Detalle recortado por límite de tamaño]';
    }

    setState(() => _guardando = true);
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) {
        throw Exception('La sesión terminó. Inicia sesión nuevamente.');
      }
      var responsableNombre =
          _db.auth.currentUser?.userMetadata?['nombre_completo']?.toString() ??
          _db.auth.currentUser?.userMetadata?['nombre']?.toString() ??
          _db.auth.currentUser?.email ??
          'Tesorero';
      try {
        final perfil = await _db
            .from('perfiles_miembros')
            .select('nombre_completo')
            .eq('usuario_id', uid)
            .maybeSingle();
        final nombre = perfil?['nombre_completo']?.toString().trim();
        if (nombre?.isNotEmpty == true) responsableNombre = nombre!;
      } catch (_) {}
      await _db.from('organizacion_acta_informes_cargos').insert({
        'organizacion_id': widget.organizacionId,
        'acta_id': actaId,
        'cargo_id': _cargoId,
        'miembro_id': _miembroId,
        'cargo_nombre': _cargoNombre,
        'responsable_nombre': responsableNombre,
        'contenido': contenido,
        'enviado_por': uid,
      });
      _mensaje('Informe enviado a Secretaría. No se descargó ningún archivo.');
    } catch (e) {
      _mensaje('No se pudo enviar el informe a Secretaría: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _exportarPdf({
    Map<String, dynamic>? actividad,
    bool detallado = false,
    DateTimeRange? periodo,
  }) async {
    try {
      final periodoInforme =
          periodo ??
          DateTimeRange(
            start: DateTime(_fechaEstadistica.year, _fechaEstadistica.month, 1),
            end: DateTime(
              _fechaEstadistica.year,
              _fechaEstadistica.month + 1,
              0,
            ),
          );
      final seleccionados = _movimientos.where((m) {
        final fecha = DateTime.tryParse(m['fecha']?.toString() ?? '');
        final dentroPeriodo =
            fecha != null &&
            !fecha.isBefore(
              DateTime(
                periodoInforme.start.year,
                periodoInforme.start.month,
                periodoInforme.start.day,
              ),
            ) &&
            !fecha.isAfter(
              DateTime(
                periodoInforme.end.year,
                periodoInforme.end.month,
                periodoInforme.end.day,
              ),
            );
        final mismaActividad =
            actividad == null ||
            m['actividad_id']?.toString() == actividad['id'].toString();
        return dentroPeriodo && mismaActividad;
      }).toList();
      final movimientosPeriodo = _movimientos.where((m) {
        final fecha = DateTime.tryParse(m['fecha']?.toString() ?? '');
        return fecha != null &&
            !fecha.isBefore(
              DateTime(
                periodoInforme.start.year,
                periodoInforme.start.month,
                periodoInforme.start.day,
              ),
            ) &&
            !fecha.isAfter(
              DateTime(
                periodoInforme.end.year,
                periodoInforme.end.month,
                periodoInforme.end.day,
              ),
            );
      }).toList();
      final ingresos = movimientosPeriodo
          .where((m) => m['tipo'] == 'ingreso')
          .fold<double>(0, (s, m) => s + _monto(m));
      final gastos = movimientosPeriodo
          .where((m) => m['tipo'] == 'gasto')
          .fold<double>(0, (s, m) => s + _monto(m));
      final diaAnterior = periodoInforme.start.subtract(
        const Duration(days: 1),
      );
      final saldoAnteriorEfectivo = _saldoSistemaHasta(diaAnterior, 'efectivo');
      final saldoAnteriorQr = _saldoSistemaHasta(diaAnterior, 'qr');
      final ingresosEfectivo = movimientosPeriodo
          .where((m) => m['tipo'] == 'ingreso' && m['forma_pago'] != 'qr')
          .fold<double>(0, (s, m) => s + _monto(m));
      final gastosEfectivo = movimientosPeriodo
          .where((m) => m['tipo'] == 'gasto' && m['forma_pago'] != 'qr')
          .fold<double>(0, (s, m) => s + _monto(m));
      final ingresosQr = movimientosPeriodo
          .where((m) => m['tipo'] == 'ingreso' && m['forma_pago'] == 'qr')
          .fold<double>(0, (s, m) => s + _monto(m));
      final gastosQr = movimientosPeriodo
          .where((m) => m['tipo'] == 'gasto' && m['forma_pago'] == 'qr')
          .fold<double>(0, (s, m) => s + _monto(m));
      final saldoCierreEfectivo =
          saldoAnteriorEfectivo + ingresosEfectivo - gastosEfectivo;
      final saldoCierreQr = saldoAnteriorQr + ingresosQr - gastosQr;
      final saldoAnteriorTotal = saldoAnteriorEfectivo + saldoAnteriorQr;
      final saldoCierreTotal = saldoCierreEfectivo + saldoCierreQr;
      final gananciaPublica = actividad == null ? null : _ganancia(actividad);
      final filasResumen = <List<String>>[];
      final actividadesInforme = actividad == null ? _actividades : [actividad];
      for (final item in actividadesInforme) {
        final relacionados = seleccionados
            .where(
              (m) => m['actividad_id']?.toString() == item['id'].toString(),
            )
            .toList();
        if (relacionados.isEmpty) continue;
        final ingresoActividad = relacionados
            .where((m) => m['tipo'] == 'ingreso')
            .fold<double>(0, (s, m) => s + _monto(m));
        final gastoActividad = relacionados
            .where((m) => m['tipo'] == 'gasto')
            .fold<double>(0, (s, m) => s + _monto(m));
        filasResumen.add([
          item['nombre']?.toString() ?? 'Actividad',
          _fecha(item['fecha']),
          item['responsable']?.toString() ?? 'No definido',
          _dinero(ingresoActividad),
          _dinero(gastoActividad),
          _dinero(ingresoActividad - gastoActividad),
        ]);
      }
      final generales = seleccionados
          .where((m) => m['actividad_id'] == null)
          .toList();
      if (generales.isNotEmpty && actividad == null) {
        final ingresoGeneral = generales
            .where((m) => m['tipo'] == 'ingreso')
            .fold<double>(0, (s, m) => s + _monto(m));
        final gastoGeneral = generales
            .where((m) => m['tipo'] == 'gasto')
            .fold<double>(0, (s, m) => s + _monto(m));
        filasResumen.add([
          'Sin actividad específica',
          '—',
          '—',
          _dinero(ingresoGeneral),
          _dinero(gastoGeneral),
          _dinero(ingresoGeneral - gastoGeneral),
        ]);
      }
      final fontRegular = await PdfGoogleFonts.notoSansRegular();
      final fontBold = await PdfGoogleFonts.notoSansBold();
      final doc = pw.Document(
        theme: pw.ThemeData.withFont(base: fontRegular, bold: fontBold),
      );
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          build: (context) => [
            pw.Text(
              detallado
                  ? (actividad == null
                        ? 'Informe detallado de Tesorería'
                        : 'Informe detallado: ${actividad['nombre']}')
                  : 'Informe general de Tesorería',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Text('Generado: ${_fecha(DateTime.now().toIso8601String())}'),
            pw.Text(
              'Período informado: ${_fecha(periodoInforme.start.toIso8601String())} al ${_fecha(periodoInforme.end.toIso8601String())}',
            ),
            if (actividad != null) ...[
              pw.Text('Fecha: ${_fecha(actividad['fecha'])}'),
              pw.Text(
                'Responsable: ${actividad['responsable'] ?? 'No definido'}',
              ),
              pw.SizedBox(height: 12),
            ],
            if (_puedeVerDetalle) ...[
              pw.Text(
                'Saldo anterior: ${_dinero(saldoAnteriorTotal)} (Efectivo ${_dinero(saldoAnteriorEfectivo)} · QR ${_dinero(saldoAnteriorQr)})',
              ),
              pw.Text('Ingresos del período: ${_dinero(ingresos)}'),
              pw.Text('Egresos del período: ${_dinero(gastos)}'),
              pw.Text(
                'Neto ganado en el período: ${_dinero(ingresos - gastos)}',
              ),
              pw.Text(
                'Saldo al cierre / pasa al siguiente período: ${_dinero(saldoCierreTotal)} (Efectivo ${_dinero(saldoCierreEfectivo)} · QR ${_dinero(saldoCierreQr)})',
              ),
              pw.Text(
                'Saldo actual al generar el informe: ${_dinero(_saldoPublico)}',
              ),
            ] else if (gananciaPublica != null)
              pw.Text('Ganancia neta: ${_dinero(gananciaPublica)}'),
            if (!_puedeVerDetalle)
              pw.Text('Saldo actual en caja: ${_dinero(_saldoPublico)}'),
            pw.SizedBox(height: 14),
            if (!detallado && filasResumen.isNotEmpty) ...[
              pw.Text(
                'Resumen por actividad',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: const [
                  'Actividad',
                  'Fecha',
                  'Responsable',
                  'Ingresos',
                  'Gastos',
                  'Neto',
                ],
                data: filasResumen,
              ),
            ],
            if (detallado && seleccionados.isNotEmpty) ...[
              pw.Text(
                'Libro de movimientos',
                style: pw.TextStyle(
                  fontSize: 14,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                headers: const [
                  'Fecha',
                  'Tipo',
                  'Pago',
                  'Categoría',
                  'Beneficiario',
                  'Descripción',
                  'Monto',
                  'Registró',
                  'Referencia',
                  'Comprobante',
                ],
                data: seleccionados
                    .map(
                      (m) => [
                        _fecha(m['fecha']),
                        m['tipo'].toString(),
                        m['forma_pago'] == 'qr' ? 'QR' : 'Efectivo',
                        m['categoria'].toString(),
                        m['beneficiario']?.toString() ?? '',
                        m['descripcion'].toString(),
                        _dinero(_monto(m)),
                        m['registrado_por_nombre']?.toString() ?? 'Usuario',
                        m['referencia']?.toString() ?? '',
                        (m['comprobante_path']?.toString().isNotEmpty ?? false)
                            ? 'Adjunto en Coral'
                            : '—',
                      ],
                    )
                    .toList(),
              ),
            ],
            if (detallado && seleccionados.isEmpty)
              pw.Text('No hay movimientos registrados para este informe.'),
          ],
        ),
      );
      final nombre = (actividad?['nombre']?.toString() ?? 'tesoreria')
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_');
      final bytes = await doc.save();
      final inicioInforme =
          '${periodoInforme.start.year}${periodoInforme.start.month.toString().padLeft(2, '0')}${periodoInforme.start.day.toString().padLeft(2, '0')}';
      final archivo = detallado
          ? 'informe_detallado_${nombre}_$inicioInforme.pdf'
          : 'informe_general_${nombre}_$inicioInforme.pdf';
      if (kIsWeb) {
        pdf_export.downloadPdf(bytes, archivo);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: archivo);
      }
    } catch (e) {
      _mensaje('No se pudo exportar el PDF: $e');
    }
  }

  void _mensaje(String texto) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(texto)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ingresos = _movimientos
        .where((m) => m['tipo'] == 'ingreso')
        .fold<double>(0, (s, m) => s + _monto(m));
    final gastos = _movimientos
        .where((m) => m['tipo'] == 'gasto')
        .fold<double>(0, (s, m) => s + _monto(m));
    final visibles = _movimientos
        .where((m) => _filtro == 'todos' || m['tipo'] == _filtro)
        .toList();
    final movimientosEstadistica = _movimientos.where((movimiento) {
      final fecha = DateTime.tryParse(movimiento['fecha']?.toString() ?? '');
      if (fecha == null) return false;
      final coincidePeriodo = _modoEstadistica == 'mes'
          ? fecha.year == _fechaEstadistica.year &&
                fecha.month == _fechaEstadistica.month
          : fecha.year == _fechaEstadistica.year &&
                fecha.month == _fechaEstadistica.month &&
                fecha.day == _fechaEstadistica.day;
      if (!coincidePeriodo) return false;
      if (_actividadEstadisticaId == '__general__') {
        return movimiento['actividad_id'] == null;
      }
      if (_actividadEstadisticaId != null &&
          _actividadEstadisticaId!.isNotEmpty) {
        return movimiento['actividad_id']?.toString() ==
            _actividadEstadisticaId;
      }
      return true;
    }).toList();
    final ingresosEstadistica = movimientosEstadistica
        .where((m) => m['tipo'] == 'ingreso')
        .fold<double>(0, (s, m) => s + _monto(m));
    final gastosEstadistica = movimientosEstadistica
        .where((m) => m['tipo'] == 'gasto')
        .fold<double>(0, (s, m) => s + _monto(m));
    final gruposLibro = <Widget>[];
    final movimientosGenerales = visibles
        .where((m) => m['actividad_id'] == null)
        .toList();
    if (movimientosGenerales.isNotEmpty) {
      gruposLibro.add(
        _grupoLibro('Movimientos generales', movimientosGenerales),
      );
    }
    for (final actividad in _actividades) {
      final relacionados = visibles
          .where(
            (m) => m['actividad_id']?.toString() == actividad['id'].toString(),
          )
          .toList();
      if (relacionados.isNotEmpty) {
        gruposLibro.add(
          _grupoLibro(actividad['nombre'].toString(), relacionados),
        );
      }
    }
    if (!_cargando && _error == null && !_puedeVerDetalle) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Tesorería'),
          actions: [
            IconButton(
              tooltip: 'Actualizar saldo',
              onPressed: _cargar,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Saldo en caja',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _dinero(_saldoPublico),
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tesorería'),
        actions: [
          if (_puedeVerDetalle)
            IconButton(
              tooltip: 'Exportar informe detallado',
              onPressed: _guardando
                  ? null
                  : () => _exportarPdf(detallado: true),
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: null,
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              children: [
                if (_cargoNombre != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(_cargoNombre!),
                      subtitle: Text(
                        (_cargoTareas ?? '').isEmpty
                            ? 'Responsable de las actividades económicas y del control de caja.'
                            : _cargoTareas!,
                      ),
                    ),
                  ),
                if (!_puedeVerDetalle)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.visibility_outlined),
                      title: Text('Resumen de actividades'),
                      subtitle: Text(
                        'Aquí puedes consultar el nombre, la fecha, la ganancia neta y el saldo de caja.',
                      ),
                    ),
                  ),
                if (_puedeVerDetalle)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.task_alt_outlined),
                      title: const Text('Tareas pendientes'),
                      subtitle: const Text(
                        'Consulta las tareas compartidas para Tesorería y la directiva.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push(
                        '/organizacion/${widget.organizacionId}/secretaria/tareas',
                      ),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saldo en caja',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _dinero(_saldoPublico),
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (_puedeVerDetalle) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _resumen(
                                  'Efectivo',
                                  _saldoEfectivo,
                                  Colors.green,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _resumen(
                                  'Cuenta QR',
                                  _saldoQr,
                                  Colors.blue,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _resumen(
                                  'Ingresos',
                                  ingresos,
                                  Colors.green,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _resumen('Gastos', gastos, Colors.red),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'QR para recibir pagos',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        if (_qrRecepcionUrl == null)
                          const Text(
                            'Tesorería aún no ha subido un QR de recepción.',
                          )
                        else
                          Center(
                            child: InkWell(
                              onTap: () => _verComprobante(_qrRecepcionUrl!),
                              child: Image.network(
                                _qrRecepcionUrl!,
                                width: 190,
                                height: 190,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Text(
                                      'No se pudo mostrar el QR de recepción.',
                                    ),
                              ),
                            ),
                          ),
                        if (_puedeEditar) ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _guardando ? null : _subirQrRecepcion,
                            icon: const Icon(Icons.qr_code_2_outlined),
                            label: Text(
                              _qrRecepcionPath == null
                                  ? 'Subir QR de recepción'
                                  : 'Cambiar QR de recepción',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_puedeEditar &&
                    _cargoNombre?.toLowerCase().startsWith('tesorer') == true)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _guardando
                              ? null
                              : () => _editarActividad(),
                          icon: const Icon(Icons.event_available_outlined),
                          label: const Text('Nueva actividad'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando
                              ? null
                              : () => _editarMovimiento(),
                          icon: const Icon(Icons.add_card_outlined),
                          label: const Text('Registrar ingreso o egreso'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando ? null : _solicitarGasto,
                          icon: const Icon(Icons.request_quote_outlined),
                          label: const Text('Solicitar gasto'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando
                              ? null
                              : _enviarInformeSecretaria,
                          icon: const Icon(Icons.send_outlined),
                          label: const Text('Enviar informe a Secretaría'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando
                              ? null
                              : _configurarSaldosIniciales,
                          icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                          ),
                          label: const Text('Saldos iniciales'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _guardando ? null : _crearCierre,
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Conciliar / cerrar período'),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Actividades económicas',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (_puedeVerDetalle)
                      IconButton(
                        tooltip: 'Exportar informe general',
                        onPressed: _guardando ? null : () => _exportarPdf(),
                        icon: const Icon(Icons.summarize_outlined),
                      ),
                  ],
                ),
                if (_puedeVerDetalle || _puedeAprobarGastos) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Solicitudes de gasto',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (_solicitudesGasto.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('No hay solicitudes de gasto.'),
                      ),
                    ),
                  ..._solicitudesGasto.map((solicitud) {
                    final pendiente = solicitud['estado'] == 'pendiente';
                    final aprobado = solicitud['estado'] == 'aprobado';
                    final solicitado =
                        solicitud['solicitado_por']?.toString() ?? '';
                    final yoSolicite = solicitado == _db.auth.currentUser?.id;
                    final formaReportada = solicitud['forma_pago_reportada']
                        ?.toString();
                    final pagoReportado =
                        solicitud['pago_reportado_en'] != null;
                    final detallePago = pagoReportado
                        ? '\nRefrigerio reportó pago por ${formaReportada ?? '—'}${solicitud['referencia_pago_reportada'] == null ? '' : ' · Ref. ${solicitud['referencia_pago_reportada']}'}${aprobado ? ' · Verifica comprobante y registra en caja' : ''}'
                        : '';
                    if (solicitud['es_anticipo'] == true) {
                      final gastos = List<Map<String, dynamic>>.from(
                        solicitud['anticipo_gastos'] as List? ?? const [],
                      );
                      final devoluciones = List<Map<String, dynamic>>.from(
                        solicitud['anticipo_devoluciones'] as List? ?? const [],
                      );
                      final gastado = gastos.fold<double>(
                        0,
                        (total, gasto) => total + _monto(gasto),
                      );
                      final devuelto = devoluciones
                          .where((fila) => fila['estado'] == 'confirmada')
                          .fold<double>(0, (total, fila) => total + _monto(fila));
                      return Card(
                        child: ExpansionTile(
                          leading: Icon(
                            pendiente
                                ? Icons.hourglass_top
                                : aprobado
                                    ? Icons.account_balance_wallet_outlined
                                    : solicitud['estado'] == 'pagado'
                                        ? Icons.payments_outlined
                                        : Icons.receipt_long_outlined,
                          ),
                          title: Text(
                            'Anticipo · ${_dinero(_monto(solicitud))}',
                          ),
                          subtitle: Text(
                            '${solicitud['actividad_nombre']} · ${solicitud['solicitado_por_nombre']} · Estado: ${solicitud['estado']}',
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [
                            _datoTesoreria('Cartera solicitante', solicitud['cargo_solicitante_nombre']?.toString() ?? 'Cartera'),
                            _datoTesoreria('Responsable', solicitud['beneficiario']?.toString() ?? '—'),
                            _datoTesoreria('Motivo', solicitud['descripcion']?.toString() ?? ''),
                            if (solicitud['estado'] == 'pagado') ...[
                              _datoTesoreria(
                                'Entrega registrada',
                                'Por Tesorería',
                              ),
                              _datoTesoreria(
                                'Fecha de entrega',
                                _fecha(solicitud['pagada_en']),
                              ),
                              _datoTesoreria(
                                'Monto entregado',
                                _dinero(_monto(solicitud)),
                              ),
                              _datoTesoreria(
                                'Forma de entrega',
                                solicitud['forma_entrega'] == 'qr'
                                    ? 'QR'
                                    : 'Efectivo',
                              ),
                              if (solicitud['referencia_entrega']
                                      ?.toString()
                                      .trim()
                                      .isNotEmpty ==
                                  true)
                                _datoTesoreria(
                                  'Referencia de entrega',
                                  solicitud['referencia_entrega'].toString(),
                                ),
                              if (solicitud['comprobante_entrega_path']
                                      ?.toString()
                                      .isNotEmpty ==
                                  true)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () => _verComprobanteAnticipo(
                                      solicitud['comprobante_entrega_path']
                                          ?.toString(),
                                      'Comprobante de entrega del anticipo',
                                    ),
                                    icon: const Icon(Icons.image_outlined),
                                    label: const Text(
                                      'Ver comprobante de entrega',
                                    ),
                                  ),
                                ),
                            ] else
                              _datoTesoreria(
                                'Monto solicitado',
                                _dinero(_monto(solicitud)),
                              ),
                            if (solicitud['estado'] == 'pagado') ...[
                              _datoTesoreria('Gastos rendidos', _dinero(gastado)),
                              _datoTesoreria('Devoluciones confirmadas', _dinero(devuelto)),
                              ...gastos.map((gasto) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.receipt_long_outlined),
                                    title: Text('${gasto['descripcion']} · ${_dinero(_monto(gasto))}'),
                                    subtitle: Text('${_fecha(gasto['fecha'])} · ${gasto['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'}'),
                                    trailing: gasto['comprobante_path']?.toString().isNotEmpty == true
                                        ? IconButton(
                                            tooltip: 'Ver comprobante del gasto',
                                            onPressed: () => _verComprobanteAnticipo(gasto['comprobante_path']?.toString(), 'Comprobante del gasto'),
                                            icon: const Icon(Icons.image_outlined),
                                          )
                                        : null,
                                  )),
                              ...devoluciones.map((devolucion) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(devolucion['estado'] == 'confirmada' ? Icons.check_circle_outline : Icons.pending_outlined),
                                    title: Text('Devolución · ${_dinero(_monto(devolucion))} · ${devolucion['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'}'),
                                    subtitle: Text(devolucion['estado'] == 'confirmada' ? 'Confirmada y registrada en caja' : 'Reportada; falta confirmar recepción'),
                                    trailing: Wrap(
                                      spacing: 0,
                                      children: [
                                        if (devolucion['comprobante_path']?.toString().isNotEmpty == true)
                                          IconButton(
                                            tooltip: 'Ver comprobante de devolución',
                                            onPressed: () => _verComprobanteAnticipo(devolucion['comprobante_path']?.toString(), 'Comprobante de devolución'),
                                            icon: const Icon(Icons.image_outlined),
                                          ),
                                        if (devolucion['estado'] == 'pendiente' && _puedeEditar)
                                          IconButton(
                                            tooltip: 'Confirmar recepción y registrar ingreso',
                                            onPressed: _guardando ? null : () => _confirmarDevolucionAnticipo(devolucion),
                                            icon: const Icon(Icons.move_to_inbox_outlined),
                                          ),
                                      ],
                                    ),
                                  )),
                            ],
                            if (pendiente && _puedeAprobarGastos && !yoSolicite)
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _guardando ? null : () => _resolverSolicitudGasto(solicitud, true),
                                    icon: const Icon(Icons.check),
                                    label: const Text('Aprobar'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _guardando ? null : () => _resolverSolicitudGasto(solicitud, false),
                                    icon: const Icon(Icons.close),
                                    label: const Text('Rechazar'),
                                  ),
                                ],
                              ),
                            if (aprobado && _puedeEditar)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FilledButton.icon(
                                  onPressed: _guardando ? null : () => _registrarPagoSolicitud(solicitud),
                                  icon: const Icon(Icons.payments_outlined),
                                  label: const Text('Entregar anticipo'),
                                ),
                              ),
                          ],
                        ),
                      );
                    }
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          pendiente
                              ? Icons.hourglass_top
                              : aprobado
                              ? Icons.check_circle_outline
                              : Icons.receipt_long_outlined,
                        ),
                        title: Text(
                          '${solicitud['categoria']} · ${_dinero(_monto(solicitud))}',
                        ),
                        subtitle: Text(
                          '${solicitud['descripcion']}\nBeneficiario: ${solicitud['beneficiario']} · Solicitado por: ${solicitud['solicitado_por_nombre']} · Estado: ${solicitud['estado']}${solicitud['nota_aprobacion'] == null ? '' : '\nNota: ${solicitud['nota_aprobacion']}'}$detallePago',
                        ),
                        isThreeLine: true,
                        trailing: Wrap(
                          spacing: 2,
                          children: [
                            if (solicitud['comprobante_pago_reportado_path'] !=
                                null)
                              IconButton(
                                tooltip: 'Ver comprobante de Refrigerio',
                                onPressed: () =>
                                    _verComprobantePagoSolicitud(solicitud),
                                icon: const Icon(Icons.image_outlined),
                              ),
                            if (pendiente && _puedeAprobarGastos && !yoSolicite)
                              IconButton(
                                tooltip: 'Aprobar',
                                onPressed: _guardando
                                    ? null
                                    : () => _resolverSolicitudGasto(
                                        solicitud,
                                        true,
                                      ),
                                icon: const Icon(Icons.check),
                              ),
                            if (pendiente && _puedeAprobarGastos && !yoSolicite)
                              IconButton(
                                tooltip: 'Rechazar',
                                onPressed: _guardando
                                    ? null
                                    : () => _resolverSolicitudGasto(
                                        solicitud,
                                        false,
                                      ),
                                icon: const Icon(Icons.close),
                              ),
                            if (aprobado && _puedeEditar)
                              IconButton(
                                tooltip: 'Registrar pago',
                                onPressed: _guardando
                                    ? null
                                    : () => _registrarPagoSolicitud(solicitud),
                                icon: const Icon(Icons.payments_outlined),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  Text(
                    'Conciliaciones y cierres',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (_cierres.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: Text('Todavía no hay cierres guardados.'),
                      ),
                    ),
                  ..._cierres.map((cierre) {
                    final efectivoSistema =
                        (cierre['saldo_sistema_efectivo'] as num?)
                            ?.toDouble() ??
                        0;
                    final qrSistema =
                        (cierre['saldo_sistema_qr'] as num?)?.toDouble() ?? 0;
                    final efectivoContado =
                        (cierre['saldo_contado_efectivo'] as num?)
                            ?.toDouble() ??
                        0;
                    final qrObservado =
                        (cierre['saldo_observado_qr'] as num?)?.toDouble() ?? 0;
                    final pendiente = cierre['estado'] == 'pendiente_revision';
                    final yoCierre =
                        cierre['cerrado_por'] == _db.auth.currentUser?.id;
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.fact_check_outlined),
                        title: Text(
                          '${cierre['periodo_tipo'] == 'mes' ? 'Cierre mensual' : 'Cierre diario'} · ${_fecha(cierre['fecha_inicio'])}',
                        ),
                        subtitle: Text(
                          'Efectivo: sistema ${_dinero(efectivoSistema)} / contado ${_dinero(efectivoContado)} · QR: sistema ${_dinero(qrSistema)} / observado ${_dinero(qrObservado)}\nEstado: ${cierre['estado']}${cierre['nota'] == null ? '' : '\n${cierre['nota']}'}',
                        ),
                        isThreeLine: true,
                        trailing: pendiente && _puedeAprobarGastos && !yoCierre
                            ? Wrap(
                                children: [
                                  IconButton(
                                    tooltip: 'Aprobar cierre',
                                    onPressed: _guardando
                                        ? null
                                        : () => _revisarCierre(cierre, true),
                                    icon: const Icon(Icons.check),
                                  ),
                                  IconButton(
                                    tooltip: 'Observar cierre',
                                    onPressed: _guardando
                                        ? null
                                        : () => _revisarCierre(cierre, false),
                                    icon: const Icon(
                                      Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  }),
                ],
                if (_actividades.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'Todavía no hay actividades económicas registradas.',
                      ),
                    ),
                  ),
                ..._actividades.map((actividad) {
                  final relacionados = _movimientos
                      .where(
                        (m) =>
                            m['actividad_id']?.toString() ==
                            actividad['id'].toString(),
                      )
                      .toList();
                  final actIngresos = relacionados
                      .where((m) => m['tipo'] == 'ingreso')
                      .fold<double>(0, (s, m) => s + _monto(m));
                  final actGastos = relacionados
                      .where((m) => m['tipo'] == 'gasto')
                      .fold<double>(0, (s, m) => s + _monto(m));
                  final detalle = _puedeVerDetalle
                      ? '${_fecha(actividad['fecha'])} · Responsable: ${actividad['responsable']}\nIngresos ${_dinero(actIngresos)} · Gastos ${_dinero(actGastos)} · Ganancia ${_dinero(actIngresos - actGastos)}'
                      : '${_fecha(actividad['fecha'])} · Ganancia ${_dinero(_ganancia(actividad))}';
                  return Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.event_note_outlined),
                      title: Text(actividad['nombre'].toString()),
                      subtitle: Text(detalle),
                      children: [
                        if (_puedeEditar)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: _guardando
                                      ? null
                                      : () => _editarMovimiento(
                                          null,
                                          actividad['id'].toString(),
                                        ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Ingreso o gasto'),
                                ),
                                TextButton.icon(
                                  onPressed: _guardando
                                      ? null
                                      : () => _editarActividad(actividad),
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Editar actividad'),
                                ),
                              ],
                            ),
                          ),
                        if (_puedeVerDetalle && relacionados.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('Sin ingresos ni gastos registrados.'),
                          ),
                        if (_puedeVerDetalle)
                          ...relacionados.map(
                            (m) => ListTile(
                              dense: true,
                              leading: Icon(
                                m['tipo'] == 'ingreso'
                                    ? Icons.south_west
                                    : Icons.north_east,
                              ),
                              title: Text(
                                '${m['categoria']} · ${_dinero(_monto(m))}',
                              ),
                              subtitle: Text(
                                '${_fecha(m['fecha'])} · ${m['descripcion']}\nPago: ${m['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'} · Registrado por: ${m['registrado_por_nombre'] ?? 'Usuario'}',
                              ),
                              isThreeLine: true,
                              trailing: _accionesMovimiento(m),
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _guardando
                                ? null
                                : () => _exportarPdf(
                                    actividad: actividad,
                                    detallado: true,
                                  ),
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                            label: const Text('Informe detallado'),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (_puedeVerDetalle) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Estadísticas económicas',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'mes',
                                label: Text('Por mes'),
                              ),
                              ButtonSegment(
                                value: 'dia',
                                label: Text('Por día'),
                              ),
                            ],
                            selected: {_modoEstadistica},
                            onSelectionChanged: (value) => setState(() {
                              _modoEstadistica = value.first;
                            }),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                tooltip: 'Periodo anterior',
                                onPressed: () => setState(() {
                                  _fechaEstadistica = _modoEstadistica == 'mes'
                                      ? DateTime(
                                          _fechaEstadistica.year,
                                          _fechaEstadistica.month - 1,
                                          1,
                                        )
                                      : _fechaEstadistica.subtract(
                                          const Duration(days: 1),
                                        );
                                }),
                                icon: const Icon(Icons.chevron_left),
                              ),
                              TextButton.icon(
                                onPressed: () async {
                                  final fecha = await showDatePicker(
                                    context: context,
                                    initialDate: _fechaEstadistica,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime.now().add(
                                      const Duration(days: 365),
                                    ),
                                  );
                                  if (fecha != null) {
                                    setState(() => _fechaEstadistica = fecha);
                                  }
                                },
                                icon: const Icon(Icons.calendar_month_outlined),
                                label: Text(
                                  _modoEstadistica == 'mes'
                                      ? '${_fechaEstadistica.month.toString().padLeft(2, '0')}/${_fechaEstadistica.year}'
                                      : _fecha(
                                          _fechaEstadistica.toIso8601String(),
                                        ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Periodo siguiente',
                                onPressed: () => setState(() {
                                  _fechaEstadistica = _modoEstadistica == 'mes'
                                      ? DateTime(
                                          _fechaEstadistica.year,
                                          _fechaEstadistica.month + 1,
                                          1,
                                        )
                                      : _fechaEstadistica.add(
                                          const Duration(days: 1),
                                        );
                                }),
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: _actividadEstadisticaId ?? '',
                            decoration: const InputDecoration(
                              labelText: 'Filtrar por actividad',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Todas las actividades'),
                              ),
                              const DropdownMenuItem(
                                value: '__general__',
                                child: Text('Movimientos generales'),
                              ),
                              ..._actividades.map(
                                (actividad) => DropdownMenuItem(
                                  value: actividad['id'].toString(),
                                  child: Text(actividad['nombre'].toString()),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(() {
                              _actividadEstadisticaId = value;
                            }),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: _resumen(
                                  'Ingresos',
                                  ingresosEstadistica,
                                  Colors.green,
                                ),
                              ),
                              Expanded(
                                child: _resumen(
                                  'Gastos',
                                  gastosEstadistica,
                                  Colors.red,
                                ),
                              ),
                              Expanded(
                                child: _resumen(
                                  'Neto',
                                  ingresosEstadistica - gastosEstadistica,
                                  Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_auditoria.isNotEmpty)
                    Card(
                      child: ExpansionTile(
                        leading: const Icon(Icons.history),
                        title: const Text('Historial de cambios'),
                        subtitle: Text(
                          '${_auditoria.length} cambios recientes',
                        ),
                        children: _auditoria.map((c) {
                          final registro =
                              (c['despues'] ?? c['antes'])
                                  as Map<String, dynamic>?;
                          return ListTile(
                            dense: true,
                            title: Text(
                              '${c['accion']} · ${registro?['categoria'] ?? 'movimiento'}',
                            ),
                            subtitle: Text(_fecha(c['ocurrido_en'])),
                          );
                        }).toList(),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Libro de caja',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'todos', label: Text('Todos')),
                      ButtonSegment(value: 'ingreso', label: Text('Ingresos')),
                      ButtonSegment(value: 'gasto', label: Text('Gastos')),
                    ],
                    selected: {_filtro},
                    onSelectionChanged: (value) =>
                        setState(() => _filtro = value.first),
                  ),
                  if (visibles.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(18),
                        child: Text('Todavía no hay movimientos registrados.'),
                      ),
                    ),
                  ...gruposLibro,
                ],
              ],
            ),
    );
  }

  Widget _resumen(String label, num? amount, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label),
      const SizedBox(height: 4),
      Text(
        _dinero(amount),
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    ],
  );

  Widget _grupoLibro(String titulo, List<Map<String, dynamic>> movimientos) {
    final ingresos = movimientos
        .where((m) => m['tipo'] == 'ingreso')
        .fold<double>(0, (s, m) => s + _monto(m));
    final gastos = movimientos
        .where((m) => m['tipo'] == 'gasto')
        .fold<double>(0, (s, m) => s + _monto(m));
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.folder_outlined),
        title: Text(titulo),
        subtitle: Text(
          '${movimientos.length} movimientos · Ingresos ${_dinero(ingresos)} · Gastos ${_dinero(gastos)}',
        ),
        children: movimientos
            .map(
              (m) => ListTile(
                leading: Icon(
                  m['tipo'] == 'ingreso' ? Icons.south_west : Icons.north_east,
                ),
                title: Text('${m['categoria']} · ${_dinero(_monto(m))}'),
                subtitle: Text(
                  '${_fecha(m['fecha'])} · ${m['descripcion']}${m['beneficiario'] == null ? '' : '\nBeneficiario: ${m['beneficiario']}'}\nPago: ${m['forma_pago'] == 'qr' ? 'QR' : 'Efectivo'} · Registrado por: ${m['registrado_por_nombre'] ?? 'Usuario'}',
                ),
                isThreeLine: true,
                trailing: _accionesMovimiento(m),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget? _accionesMovimiento(Map<String, dynamic> movimiento) {
    final url = movimiento['comprobante_url']?.toString();
    if (!_puedeEditar && (url == null || url.isEmpty)) return null;
    return Wrap(
      spacing: 0,
      children: [
        if (url != null && url.isNotEmpty)
          IconButton(
            tooltip: 'Ver comprobante QR',
            onPressed: () => _verComprobante(url),
            icon: const Icon(Icons.receipt_long_outlined),
          ),
        if (_puedeEditar)
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'editar') _editarMovimiento(movimiento);
              if (value == 'borrar') _eliminarMovimiento(movimiento);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'editar', child: Text('Editar')),
              PopupMenuItem(value: 'borrar', child: Text('Eliminar')),
            ],
          ),
      ],
    );
  }
}
