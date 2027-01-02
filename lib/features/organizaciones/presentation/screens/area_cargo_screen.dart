import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AreaCargoScreen extends StatefulWidget {
  const AreaCargoScreen({
    super.key,
    required this.organizacionId,
    required this.cargoId,
  });

  final String organizacionId;
  final String cargoId;

  @override
  State<AreaCargoScreen> createState() => _AreaCargoScreenState();
}

class _AreaCargoScreenState extends State<AreaCargoScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardandoInforme = false;
  bool _guardandoEquipoRefrigerio = false;
  bool _esTitular = false;
  bool _esEncargadaRefrigerio = false;
  bool _esDecoracionAmbientacion = false;
  bool _esEncargadoCultosFamiliares = false;
  bool _esEncargadoEvangelismo = false;
  bool _esEncargadoDiscipulado = false;
  bool _esApoyoDiscipulado = false;
  bool _esRedesSociales = false;
  bool _esApoyoRedesSociales = false;
  bool _esEquipoDecoracion = false;
  bool _puedeAdministrarEquipoRefrigerio = false;
  String? _error;
  Map<String, dynamic>? _cargo;
  List<Map<String, dynamic>> _equipoRefrigerio = [];
  List<Map<String, dynamic>> _cumpleanosDelMes = [];
  List<Map<String, dynamic>> _informesEnviados = [];
  List<Map<String, dynamic>> _solicitudesLogistica = [];
  List<Map<String, dynamic>> _solicitudesFondos = [];
  List<Map<String, dynamic>> _solicitudesDecoracion = [];
  List<Map<String, dynamic>> _solicitudesRefrigerio = [];
  List<Map<String, dynamic>> _solicitudesRedesSociales = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) throw Exception('Inicia sesión para continuar.');
      final resultadosIniciales = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', uid)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, tareas, asignado_miembro_id')
            .eq('id', widget.cargoId)
            .eq('organizacion_id', widget.organizacionId)
            .maybeSingle(),
      ]);
      final membresia = resultadosIniciales[0];
      if (membresia == null) {
        throw Exception('No tienes membresía activa en esta organización.');
      }
      final cargo = resultadosIniciales[1];
      if (cargo == null) throw Exception('No se encontró esta cartera.');
      final miembroId = membresia['id'].toString();
      final esTitular = cargo['asignado_miembro_id']?.toString() == miembroId;
      final esEncargadaRefrigerio =
          _normalizar(cargo['nombre']?.toString()) == 'encargado de refrigerio';
      final esDecoracionAmbientacion =
          _normalizar(cargo['nombre']?.toString()) ==
          'encargado de decoracion y ambientacion';
      final esEncargadoCultosFamiliares =
          _normalizar(cargo['nombre']?.toString()) ==
          'encargado de cultos familiares';
      final esEncargadoEvangelismo =
          _normalizar(cargo['nombre']?.toString()) ==
          'encargado de evangelismo';
      final esEncargadoDiscipulado =
          _normalizar(cargo['nombre']?.toString()) ==
          'encargado de discipulado';
      final esRedesSociales =
          _normalizar(cargo['nombre']?.toString()) ==
          'encargado de redes sociales';
      var esApoyoRefrigerio = false;
      if (!esTitular && esEncargadaRefrigerio) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        esApoyoRefrigerio = apoyo != null;
      }
      var esApoyoDecoracion = false;
      if (!esTitular && esDecoracionAmbientacion) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        esApoyoDecoracion = apoyo != null;
      }
      var esApoyoRedesSociales = false;
      if (!esTitular && esRedesSociales) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        esApoyoRedesSociales = apoyo != null;
      }
      var esApoyoDiscipulado = false;
      if (!esTitular && esEncargadoDiscipulado) {
        final apoyo = await _db
            .from('organizacion_cargo_apoyos')
            .select('id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('cargo_id', widget.cargoId)
            .eq('organizacion_miembro_id', miembroId)
            .maybeSingle();
        esApoyoDiscipulado = apoyo != null;
      }
      if (!esTitular &&
          !esApoyoRefrigerio &&
          !esApoyoDecoracion &&
          !esApoyoRedesSociales &&
          !esApoyoDiscipulado) {
        throw Exception(
          'Esta área solo está disponible para la persona titular asignada.',
        );
      }
      var informesEnviados = <Map<String, dynamic>>[];
      var equipoRefrigerio = <Map<String, dynamic>>[];
      var cumpleanosDelMes = <Map<String, dynamic>>[];
      var solicitudesLogistica = <Map<String, dynamic>>[];
      var solicitudesFondos = <Map<String, dynamic>>[];
      var solicitudesDecoracion = <Map<String, dynamic>>[];
      var solicitudesRefrigerio = <Map<String, dynamic>>[];
      var solicitudesRedesSociales = <Map<String, dynamic>>[];
      if (esTitular || esApoyoRefrigerio || esApoyoDecoracion) {
        final solicitudes = await Future.wait<List<Map<String, dynamic>>>([
          _cargarSolicitudesOpcionales(
            () => _db
                .from('organizacion_logistica_solicitudes')
                .select(
                  'id, actividad_nombre, servicios, articulo_traslado, lugar_origen, lugar_destino, fecha_servicio, entregar_a, detalle, estado, respuesta_logistica, creada_en',
                )
                .eq('organizacion_id', widget.organizacionId)
                .eq('cargo_solicitante_id', widget.cargoId)
                .order('creada_en', ascending: false),
          ),
          _cargarSolicitudesOpcionales(
            () => _db
                .from('tesoreria_solicitudes_gasto')
                .select(
                  'id, actividad_nombre, descripcion, beneficiario, monto, estado, forma_entrega, referencia_entrega, pagada_en, created_at',
                )
                .eq('organizacion_id', widget.organizacionId)
                .eq('cargo_solicitante_id', widget.cargoId)
                .eq('es_anticipo', true)
                .order('created_at', ascending: false),
          ),
          _cargarSolicitudesOpcionales(
            () => _db
                .from('organizacion_decoracion_solicitudes')
                .select(
                  'id, actividad_nombre, empieza_en, lugar, apoyo_solicitado, detalle, estado, respuesta, creada_en',
                )
                .eq('organizacion_id', widget.organizacionId)
                .eq('solicitante_cargo_id', widget.cargoId)
                .order('creada_en', ascending: false),
          ),
          _cargarSolicitudesOpcionales(
            () => _db
                .from('organizacion_refrigerio_solicitudes')
                .select(
                  'id, actividad, empieza_en, lugar, porciones, detalle, estado, respuesta, creada_en',
                )
                .eq('organizacion_id', widget.organizacionId)
                .eq('solicitante_cargo_id', widget.cargoId)
                .order('creada_en', ascending: false),
          ),
        ]);
        solicitudesLogistica = solicitudes[0];
        solicitudesFondos = solicitudes[1];
        solicitudesDecoracion = solicitudes[2];
        solicitudesRefrigerio = solicitudes[3];
        if (esTitular) {
          final informes = await _db
              .from('organizacion_informes_mensuales_cargos')
              .select(
                'id, periodo_mes, cargo_id, cargo_nombre, responsable_nombre, contenido, enviado_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .eq('cargo_id', widget.cargoId)
              .order('periodo_mes', ascending: false);
          informesEnviados = List<Map<String, dynamic>>.from(informes);
        }
        if (esEncargadaRefrigerio) {
          final equipo = await _db.rpc(
            'coral_refrigerio_lista_equipo',
            params: {'p_organizacion_id': widget.organizacionId},
          );
          equipoRefrigerio = List<Map<String, dynamic>>.from(equipo as List);
        }
        if (esTitular && esDecoracionAmbientacion) {
          final cumpleanos = await _db.rpc(
            'coral_decoracion_cumpleanos_mes',
            params: {
              'p_organizacion_id': widget.organizacionId,
              'p_mes': DateTime.now().month,
            },
          );
          cumpleanosDelMes = List<Map<String, dynamic>>.from(
            cumpleanos as List,
          );
        }
      }
      if (esTitular && !esRedesSociales) {
        solicitudesRedesSociales = await _cargarSolicitudesOpcionales(
          () => _db
              .from('organizacion_redes_sociales_solicitudes')
              .select(
                'id, actividad_nombre, tipo_trabajo, detalle, estado, respuesta, creada_en',
              )
              .eq('organizacion_id', widget.organizacionId)
              .eq('solicitante_cargo_id', widget.cargoId)
              .order('creada_en', ascending: false),
        );
      }
      if (!mounted) return;
      setState(() {
        _cargo = Map<String, dynamic>.from(cargo);
        _esTitular = esTitular;
        _esEncargadaRefrigerio = esEncargadaRefrigerio;
        _esDecoracionAmbientacion = esDecoracionAmbientacion;
        _esEncargadoCultosFamiliares = esEncargadoCultosFamiliares;
        _esEncargadoEvangelismo = esEncargadoEvangelismo;
        _esEncargadoDiscipulado = esEncargadoDiscipulado;
        _esApoyoDiscipulado = esApoyoDiscipulado;
        _esRedesSociales = esRedesSociales;
        _esApoyoRedesSociales = esApoyoRedesSociales;
        _esEquipoDecoracion = esTitular || esApoyoDecoracion;
        _puedeAdministrarEquipoRefrigerio = esTitular && esEncargadaRefrigerio;
        _equipoRefrigerio = equipoRefrigerio;
        _cumpleanosDelMes = cumpleanosDelMes;
        _informesEnviados = informesEnviados;
        _solicitudesLogistica = solicitudesLogistica;
        _solicitudesFondos = solicitudesFondos;
        _solicitudesDecoracion = solicitudesDecoracion;
        _solicitudesRefrigerio = solicitudesRefrigerio;
        _solicitudesRedesSociales = solicitudesRedesSociales;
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

  Future<List<Map<String, dynamic>>> _cargarSolicitudesOpcionales(
    dynamic Function() consulta,
  ) async {
    try {
      final filas = await consulta();
      return List<Map<String, dynamic>>.from(filas as List);
    } catch (_) {
      return [];
    }
  }

  String _fecha(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '');
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
  }

  String _fechaHora(Object? value) {
    final fecha = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Sin fecha';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _estadoSolicitudLogistica(Object? value) =>
      switch (value?.toString()) {
        'aceptada' => 'Aceptada',
        'no_disponible' => 'No disponible',
        'completada' => 'Completada',
        'cancelada' => 'Cancelada',
        _ => 'Pendiente',
      };

  String _estadoSolicitudFondos(Object? value) => switch (value?.toString()) {
    'aprobado' => 'Aprobada · esperando entrega',
    'pagado' => 'Fondos entregados',
    'rechazado' => 'Rechazada',
    _ => 'Pendiente de Tesorería',
  };

  String _estadoSolicitudRefrigerio(Object? value) =>
      switch (value?.toString()) {
        'aceptada' => 'Aceptada por Refrigerio',
        'rechazada' => 'No se pudo atender',
        'completada' => 'Servicio completado',
        'cancelada' => 'Cancelada',
        _ => 'Pendiente de respuesta',
      };

  String _estadoSolicitudDecoracion(Object? value) =>
      switch (value?.toString()) {
        'aceptada' => 'Aceptada por Decoración',
        'rechazada' => 'No se pudo atender',
        'completada' => 'Apoyo completado',
        _ => 'Pendiente de respuesta',
      };

  Widget _tarjetaSolicitudEnviada({
    required String destinatario,
    required String actividad,
    required String estado,
    required String fecha,
    required List<String> detalles,
  }) => Card(
    child: ExpansionTile(
      leading: const Icon(Icons.outbox_outlined),
      title: Text(actividad),
      subtitle: Text('$destinatario · $estado · $fecha'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: detalles
          .map(
            (detalle) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(detalle),
              ),
            ),
          )
          .toList(),
    ),
  );

  String _serviciosSolicitudLogistica(Object? value) =>
      (value as List? ?? const [])
          .map(
            (servicio) => switch (servicio.toString()) {
              'transporte' => 'Traslado',
              'materiales' => 'Materiales',
              'iluminacion' => 'Iluminación',
              _ => servicio.toString(),
            },
          )
          .join(', ');

  Future<void> _abrirSolicitudLogistica() async {
    final enviada = await context.push<bool>(
      '/organizacion/${widget.organizacionId}/logistica-solicitud/${widget.cargoId}',
    );
    if (enviada == true && mounted) await _cargar();
  }

  Future<void> _solicitarApoyoRedesSociales() async {
    if (!_esTitular || _esRedesSociales) return;
    final eventos = await _cargarSolicitudesOpcionales(
      () => _db
          .from('organizacion_calendario_actividades')
          .select('id, titulo, empieza_en')
          .eq('organizacion_id', widget.organizacionId)
          .neq('estado', 'cancelada')
          .order('empieza_en', ascending: false)
          .limit(80),
    );
    if (!mounted) return;
    final actividadManual = TextEditingController();
    final detalle = TextEditingController();
    String? actividadId;
    var tipo = 'anuncio';
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Solicitar apoyo de Redes Sociales'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String?>(
                    initialValue: actividadId,
                    decoration: const InputDecoration(
                      labelText: 'Actividad del calendario',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Otra actividad'),
                      ),
                      ...eventos.map(
                        (e) => DropdownMenuItem<String?>(
                          value: e['id'].toString(),
                          child: Text(
                            e['titulo']?.toString() ?? 'Actividad',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) => refrescar(() => actividadId = value),
                  ),
                  if (actividadId == null) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: actividadManual,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la actividad',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: tipo,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de apoyo',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'anuncio',
                        child: Text('Anuncio'),
                      ),
                      DropdownMenuItem(
                        value: 'diseno',
                        child: Text('Diseño o afiche'),
                      ),
                      DropdownMenuItem(
                        value: 'fotografia',
                        child: Text('Fotografía'),
                      ),
                      DropdownMenuItem(value: 'video', child: Text('Video')),
                      DropdownMenuItem(
                        value: 'transmision',
                        child: Text('Transmisión'),
                      ),
                      DropdownMenuItem(
                        value: 'podcast',
                        child: Text('Podcast'),
                      ),
                      DropdownMenuItem(value: 'otro', child: Text('Otro')),
                    ],
                    onChanged: (value) => refrescar(() => tipo = value ?? tipo),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detalle,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 3000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Qué necesitas que prepare el equipo',
                      hintText:
                          'Incluye el mensaje o los detalles necesarios para coordinarlo.',
                      alignLabelWithHint: true,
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
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.send_outlined),
              label: const Text('Enviar solicitud'),
            ),
          ],
        ),
      ),
    );
    if (enviar != true) {
      actividadManual.dispose();
      detalle.dispose();
      return;
    }
    try {
      await _db.rpc(
        'coral_redes_sociales_solicitar_apoyo',
        params: {
          'p_cargo_id': widget.cargoId,
          'p_actividad_id': actividadId,
          'p_actividad_nombre': actividadManual.text.trim(),
          'p_tipo_trabajo': tipo,
          'p_detalle': detalle.text.trim(),
        },
      );
      await _cargar();
      _mensaje('Solicitud enviada a Redes Sociales.');
    } catch (e) {
      _mensaje('No se pudo enviar la solicitud: $e');
    } finally {
      actividadManual.dispose();
      detalle.dispose();
    }
  }

  String _tipoSolicitudRedes(Object? value) => switch (value?.toString()) {
    'anuncio' => 'Anuncio',
    'diseno' => 'Diseño o afiche',
    'fotografia' => 'Fotografía',
    'video' => 'Video',
    'transmision' => 'Transmisión',
    'podcast' => 'Podcast',
    _ => 'Otro',
  };

  String _estadoSolicitudRedes(Object? value) => switch (value?.toString()) {
    'aceptada' => 'Aceptada',
    'rechazada' => 'No aceptada',
    'completada' => 'Atendida',
    _ => 'Pendiente de respuesta',
  };

  String _normalizar(String? texto) => (texto ?? '')
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

  String _mesActualTexto() {
    const meses = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    return meses[DateTime.now().month - 1];
  }

  Future<void> _agregarColaboradorRefrigerio() async {
    if (!_esEncargadaRefrigerio || _guardandoEquipoRefrigerio) return;
    try {
      final resultado = await _db.rpc(
        'coral_refrigerio_lista_candidatos',
        params: {'p_organizacion_id': widget.organizacionId},
      );
      final candidatos = List<Map<String, dynamic>>.from(resultado as List);
      final yaEnEquipo = _equipoRefrigerio
          .map((fila) => fila['miembro_id'].toString())
          .toSet();
      final busqueda = TextEditingController();
      if (!mounted) {
        busqueda.dispose();
        return;
      }
      final elegido = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, refrescar) {
            final texto = busqueda.text.trim().toLowerCase();
            final filtrados = candidatos.where((fila) {
              final nombre =
                  fila['persona_nombre']?.toString().toLowerCase() ?? '';
              return !yaEnEquipo.contains(fila['miembro_id'].toString()) &&
                  (texto.isEmpty || nombre.contains(texto));
            }).toList();
            return AlertDialog(
              title: const Text('Añadir colaborador manual'),
              content: SizedBox(
                width: 420,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      controller: busqueda,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Buscar miembro activo',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (_) => refrescar(() {}),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtrados.isEmpty
                          ? const Center(
                              child: Text('No hay miembros disponibles.'),
                            )
                          : ListView.builder(
                              itemCount: filtrados.length,
                              itemBuilder: (context, index) {
                                final fila = filtrados[index];
                                return ListTile(
                                  title: Text(
                                    fila['persona_nombre']?.toString() ??
                                        'Miembro',
                                  ),
                                  onTap: () =>
                                      Navigator.pop(dialogContext, fila),
                                );
                              },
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
      );
      busqueda.dispose();
      if (elegido == null || !mounted) return;
      setState(() => _guardandoEquipoRefrigerio = true);
      await _db.rpc(
        'coral_refrigerio_agregar_colaborador',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_miembro_id': elegido['miembro_id'],
        },
      );
      await _cargar();
      _mensaje('Colaborador añadido al equipo de Refrigerio.');
    } catch (e) {
      _mensaje('No se pudo añadir al colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardandoEquipoRefrigerio = false);
    }
  }

  Future<void> _quitarColaboradorRefrigerio(
    Map<String, dynamic> colaborador,
  ) async {
    if (!_esEncargadaRefrigerio ||
        colaborador['asignacion_origen']?.toString() != 'manual' ||
        _guardandoEquipoRefrigerio) {
      return;
    }
    setState(() => _guardandoEquipoRefrigerio = true);
    try {
      await _db.rpc(
        'coral_refrigerio_quitar_colaborador',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_miembro_id': colaborador['miembro_id'],
        },
      );
      await _cargar();
      _mensaje('Colaborador manual retirado del equipo.');
    } catch (e) {
      _mensaje('No se pudo retirar al colaborador: $e');
    } finally {
      if (mounted) setState(() => _guardandoEquipoRefrigerio = false);
    }
  }

  Future<void> _enviarInforme({Map<String, dynamic>? informe}) async {
    if (!_esTitular || _guardandoInforme) return;
    final hoy = DateTime.now();
    final fechaElegida = informe == null
        ? await showDatePicker(
            context: context,
            initialDate: hoy,
            firstDate: DateTime(2000),
            lastDate: hoy,
            helpText: 'Selecciona el mes del informe',
            fieldLabelText: 'Mes del informe',
          )
        : DateTime.tryParse(informe['periodo_mes']?.toString() ?? '');
    if (fechaElegida == null || !mounted) return;
    final periodoMes = DateTime(fechaElegida.year, fechaElegida.month, 1);
    final existente =
        informe ??
        _informesEnviados.cast<Map<String, dynamic>?>().firstWhere(
          (fila) =>
              DateTime.tryParse(fila?['periodo_mes']?.toString() ?? '')?.year ==
                  periodoMes.year &&
              DateTime.tryParse(
                    fila?['periodo_mes']?.toString() ?? '',
                  )?.month ==
                  periodoMes.month,
          orElse: () => null,
        );
    final contenido = TextEditingController(
      text: existente?['contenido']?.toString() ?? '',
    );
    final enviar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560),
        title: Text(
          existente == null
              ? 'Enviar informe a Secretaría'
              : 'Corregir informe mensual',
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_nombreMes(periodoMes.month)} ${periodoMes.year}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const Text(
                  'El informe se envía directamente a Secretaría. No necesita un acta programada.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contenido,
                  autofocus: true,
                  minLines: 5,
                  maxLines: 12,
                  maxLength: 12000,
                  decoration: const InputDecoration(
                    labelText: 'Informe mensual de esta cartera',
                    hintText:
                        'Resume el trabajo realizado, resultados y asuntos que la directiva debe conocer.',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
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
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.send_outlined),
            label: Text(
              existente == null ? 'Enviar informe' : 'Guardar corrección',
            ),
          ),
        ],
      ),
    );
    if (enviar != true) {
      contenido.dispose();
      return;
    }
    final texto = contenido.text.trim();
    contenido.dispose();
    if (texto.length < 10) {
      _mensaje('El informe debe tener al menos 10 caracteres.');
      return;
    }
    final usuario = _db.auth.currentUser;
    if (usuario == null) {
      _mensaje('La sesión terminó. Inicia sesión nuevamente.');
      return;
    }
    setState(() => _guardandoInforme = true);
    try {
      Map<String, dynamic>? perfil;
      try {
        perfil = await _db
            .from('perfiles_miembros')
            .select('nombre_completo')
            .eq('usuario_id', usuario.id)
            .maybeSingle();
      } catch (_) {
        perfil = null;
      }
      final nombre = perfil?['nombre_completo']?.toString().trim();
      final candidato = nombre?.isNotEmpty == true
          ? nombre!
          : usuario.email?.split('@').first ?? '';
      final responsable = candidato.length >= 2
          ? candidato
          : 'Responsable de ${_cargo?['nombre'] ?? 'la cartera'}';
      if (existente == null) {
        await _db.from('organizacion_informes_mensuales_cargos').insert({
          'organizacion_id': widget.organizacionId,
          'periodo_mes': periodoMes.toIso8601String().substring(0, 10),
          'cargo_id': widget.cargoId,
          'miembro_id': _cargo?['asignado_miembro_id'],
          'cargo_nombre': _cargo?['nombre'],
          'responsable_nombre': responsable,
          'contenido': texto,
          'enviado_por': usuario.id,
        });
      } else {
        await _db
            .from('organizacion_informes_mensuales_cargos')
            .update({
              'contenido': texto,
              'enviado_en': DateTime.now().toIso8601String(),
            })
            .eq('id', existente['id'].toString());
      }
      await _cargar();
      _mensaje(
        existente == null
            ? 'Informe enviado a Secretaría.'
            : 'Informe mensual corregido. Secretaría verá la versión actualizada.',
      );
    } catch (e) {
      _mensaje('No se pudo enviar el informe: $e');
    } finally {
      if (mounted) setState(() => _guardandoInforme = false);
    }
  }

  String _nombreMes(int mes) => const [
    '',
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ][mes];

  void _mensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Área de trabajo')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final cargo = _cargo!;
    final nombre = cargo['nombre']?.toString() ?? 'Cartera';
    final tareas = cargo['tareas']?.toString().trim() ?? '';
    final esPrimeraDirectoraCoral = _esPrimeraDirectoraCoral(nombre);
    final esSegundaDirectoraCoral = _esSegundaDirectoraCoral(nombre);
    final esTerceraDirectoraCoral = _esTerceraDirectoraCoral(nombre);
    final esCuartaDirectoraCoral = _esCuartaDirectoraCoral(nombre);
    final esLiderMusicos = _esLiderMusicos(nombre);
    return Scaffold(
      appBar: AppBar(title: Text(nombre)),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(nombre),
                subtitle: Text(
                  tareas.isEmpty ? 'Área de trabajo de la directiva.' : tareas,
                ),
              ),
            ),
            if (_esEncargadaRefrigerio) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Equipo de Refrigerio',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Las personas sugeridas por afinidad se agregan automáticamente y permanecen en el equipo. Puedes sumar colaboradores manualmente.',
                      ),
                      const SizedBox(height: 8),
                      if (_equipoRefrigerio.isEmpty)
                        const Text('Aún no hay colaboradores asignados.'),
                      ..._equipoRefrigerio.map((colaborador) {
                        final esAfinidad =
                            colaborador['asignacion_origen']?.toString() ==
                            'afinidad';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            esAfinidad
                                ? Icons.auto_awesome_outlined
                                : Icons.person_outline,
                          ),
                          title: Text(
                            colaborador['persona_nombre']?.toString() ??
                                'Miembro activo',
                          ),
                          subtitle: Text(
                            esAfinidad
                                ? 'Asignado por afinidad'
                                : 'Añadido manualmente',
                          ),
                          trailing:
                              esAfinidad || !_puedeAdministrarEquipoRefrigerio
                              ? null
                              : IconButton(
                                  tooltip: 'Quitar colaborador manual',
                                  onPressed: _guardandoEquipoRefrigerio
                                      ? null
                                      : () => _quitarColaboradorRefrigerio(
                                          colaborador,
                                        ),
                                  icon: const Icon(
                                    Icons.person_remove_outlined,
                                  ),
                                ),
                        );
                      }),
                      const SizedBox(height: 8),
                      if (_puedeAdministrarEquipoRefrigerio)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _guardandoEquipoRefrigerio
                                ? null
                                : _agregarColaboradorRefrigerio,
                            icon: _guardandoEquipoRefrigerio
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.person_add_alt_1_outlined),
                            label: const Text('Añadir colaborador manual'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.inbox_outlined),
                  title: const Text('Solicitudes de Refrigerio'),
                  subtitle: const Text(
                    'Revisar actividades que piden servicio de refrigerio.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/refrigerio-solicitudes',
                  ),
                ),
              ),
            ],
            if (_esTitular && _esDecoracionAmbientacion)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.cake_outlined),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Cumpleañeros de ${_mesActualTexto()}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_cumpleanosDelMes.isEmpty)
                        const Text(
                          'No hay cumpleaños registrados para este mes.',
                        )
                      else
                        ..._cumpleanosDelMes.map((cumpleanero) {
                          final dia = (cumpleanero['dia'] as num?)?.toInt();
                          final nombre =
                              cumpleanero['nombre']?.toString().trim() ?? '';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: const Icon(Icons.person_outline),
                            title: Text(
                              nombre.isEmpty
                                  ? 'Miembro de la organización'
                                  : nombre,
                            ),
                            subtitle: Text(
                              dia == null
                                  ? 'Fecha no disponible'
                                  : 'Día ${dia.toString().padLeft(2, '0')} de ${_mesActualTexto()}',
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            if (_esEquipoDecoracion && _esDecoracionAmbientacion)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.inbox_outlined),
                  title: const Text('Solicitudes de otras áreas'),
                  subtitle: const Text(
                    'Revisar y responder pedidos de apoyo para actividades.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/decoracion-solicitudes?cargo=${widget.cargoId}',
                  ),
                ),
              ),
            if (_esTitular &&
                !_esEncargadaRefrigerio &&
                !_esDecoracionAmbientacion)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.restaurant_outlined),
                  title: const Text('Solicitudes de Refrigerio'),
                  subtitle: const Text(
                    'Pedir apoyo y consultar las solicitudes de esta área.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/refrigerio-solicitudes?cargo=${widget.cargoId}',
                  ),
                ),
              ),
            if (_esTitular && !_esDecoracionAmbientacion)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.design_services_outlined),
                  title: const Text('Solicitar apoyo de Decoración'),
                  subtitle: const Text(
                    'Pedir ambientación para una actividad de esta cartera.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/decoracion-solicitudes?cargo=${widget.cargoId}',
                  ),
                ),
              ),
            if (_esTitular)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: const Text('Solicitar fondos a Tesorería'),
                  subtitle: const Text(
                    'Solicitar fondos a Tesorería, registrar gastos y devolver el sobrante.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/cartera/${widget.cargoId}/anticipos',
                  ),
                ),
              ),
            if (_esTitular)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.local_shipping_outlined),
                  title: const Text('Solicitar apoyo de Logística'),
                  subtitle: const Text(
                    'Pedir transporte, materiales o iluminación para una actividad de esta cartera.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _abrirSolicitudLogistica,
                ),
              ),
            if (_esTitular && _esEncargadoCultosFamiliares)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.home_work_outlined),
                  title: const Text('Cultos familiares'),
                  subtitle: const Text(
                    'Ver cultos programados, solicitudes y cronogramas.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/cultos-familiares?modo=encargado',
                  ),
                ),
              ),
            if (_esTitular && _esEncargadoEvangelismo)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.campaign_outlined),
                  title: const Text('Culto al aire libre'),
                  subtitle: const Text(
                    'Programar la actividad y coordinar sus comisiones y cronograma.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/cultos-familiares?modo=aire-libre',
                  ),
                ),
              ),
            if ((_esTitular || _esApoyoDiscipulado) && _esEncargadoDiscipulado)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Abrir Discipulado'),
                  subtitle: const Text(
                    'Administrar materiales, grupos, sesiones y seguimiento.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/discipulado?modo=encargado',
                  ),
                ),
              ),
            if ((_esTitular || _esApoyoRedesSociales) && _esRedesSociales)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.campaign_outlined),
                  title: const Text('Coordinación de Redes Sociales'),
                  subtitle: Text(
                    _esTitular
                        ? 'Revisar solicitudes, crear tareas y dar seguimiento al equipo.'
                        : 'Ver las tareas que te asignaron y actualizar su avance.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/redes-sociales?cargo=${widget.cargoId}',
                  ),
                ),
              ),
            if (_esTitular && !_esRedesSociales)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.campaign_outlined),
                  title: const Text('Solicitar apoyo de Redes Sociales'),
                  subtitle: const Text(
                    'Enviar al equipo una necesidad de anuncio, diseño, foto, video o transmisión.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _solicitarApoyoRedesSociales,
                ),
              ),
            if (_esTitular) ...[
              const SizedBox(height: 8),
              Text(
                'Solicitudes enviadas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (_solicitudesLogistica.isEmpty &&
                  _solicitudesFondos.isEmpty &&
                  _solicitudesDecoracion.isEmpty &&
                  _solicitudesRefrigerio.isEmpty &&
                  _solicitudesRedesSociales.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Todavía no has enviado solicitudes desde esta cartera.',
                    ),
                  ),
                ),
              ..._solicitudesLogistica.map((solicitud) {
                final servicios = _serviciosSolicitudLogistica(
                  solicitud['servicios'],
                );
                return _tarjetaSolicitudEnviada(
                  destinatario: 'Logística',
                  actividad:
                      solicitud['actividad_nombre']?.toString() ??
                      'Solicitud logística',
                  estado:
                      '${_estadoSolicitudLogistica(solicitud['estado'])} · $servicios',
                  fecha: _fechaHora(
                    solicitud['fecha_servicio'] ?? solicitud['creada_en'],
                  ),
                  detalles: [
                    if (solicitud['articulo_traslado']
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                      'Qué se traslada: ${solicitud['articulo_traslado']}',
                    if (solicitud['lugar_origen']
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                      'Lugar de inicio: ${solicitud['lugar_origen']}',
                    if (solicitud['lugar_destino']
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                      'Lugar de destino: ${solicitud['lugar_destino']}',
                    if (solicitud['entregar_a']?.toString().trim().isNotEmpty ==
                        true)
                      'Entregar a: ${solicitud['entregar_a']}',
                    if (solicitud['detalle']?.toString().trim().isNotEmpty ==
                        true)
                      'Nota enviada: ${solicitud['detalle']}',
                    'Respuesta de Logística: ${solicitud['respuesta_logistica']?.toString().trim().isNotEmpty == true ? solicitud['respuesta_logistica'] : 'Aún no respondieron.'}',
                  ],
                );
              }),
              ..._solicitudesFondos.map(
                (solicitud) => _tarjetaSolicitudEnviada(
                  destinatario: 'Tesorería',
                  actividad:
                      solicitud['actividad_nombre']?.toString() ??
                      'Solicitud de fondos',
                  estado: _estadoSolicitudFondos(solicitud['estado']),
                  fecha: _fechaHora(solicitud['created_at']),
                  detalles: [
                    'Monto solicitado: Bs ${(solicitud['monto'] as num?)?.toStringAsFixed(2) ?? '0.00'}',
                    'Responsable: ${solicitud['beneficiario']?.toString() ?? '—'}',
                    if (solicitud['estado'] == 'pagado')
                      'Entregado por ${solicitud['forma_entrega'] == 'qr' ? 'QR' : 'efectivo'} · ${_fechaHora(solicitud['pagada_en'])}',
                    if (solicitud['referencia_entrega']
                            ?.toString()
                            .trim()
                            .isNotEmpty ==
                        true)
                      'Referencia de entrega: ${solicitud['referencia_entrega']}',
                    'Motivo: ${solicitud['descripcion']?.toString() ?? ''}',
                  ],
                ),
              ),
              ..._solicitudesDecoracion.map(
                (solicitud) => _tarjetaSolicitudEnviada(
                  destinatario: 'Decoración y ambientación',
                  actividad:
                      solicitud['actividad_nombre']?.toString() ??
                      'Solicitud de Decoración',
                  estado: _estadoSolicitudDecoracion(solicitud['estado']),
                  fecha: _fechaHora(solicitud['empieza_en']),
                  detalles: [
                    'Lugar: ${solicitud['lugar']?.toString() ?? ''}',
                    'Apoyo solicitado: ${solicitud['apoyo_solicitado']?.toString() ?? ''}',
                    if (solicitud['detalle']?.toString().trim().isNotEmpty ==
                        true)
                      'Detalles: ${solicitud['detalle']}',
                    'Respuesta: ${solicitud['respuesta']?.toString().trim().isNotEmpty == true ? solicitud['respuesta'] : 'Aún no respondieron.'}',
                  ],
                ),
              ),
              ..._solicitudesRefrigerio.map(
                (solicitud) => _tarjetaSolicitudEnviada(
                  destinatario: 'Refrigerio',
                  actividad:
                      solicitud['actividad']?.toString() ??
                      'Solicitud de Refrigerio',
                  estado: _estadoSolicitudRefrigerio(solicitud['estado']),
                  fecha: _fechaHora(solicitud['empieza_en']),
                  detalles: [
                    'Porciones aproximadas: ${solicitud['porciones']}',
                    if (solicitud['lugar']?.toString().trim().isNotEmpty ==
                        true)
                      'Lugar: ${solicitud['lugar']}',
                    if (solicitud['detalle']?.toString().trim().isNotEmpty ==
                        true)
                      'Necesidades: ${solicitud['detalle']}',
                    'Respuesta: ${solicitud['respuesta']?.toString().trim().isNotEmpty == true ? solicitud['respuesta'] : 'Aún no respondieron.'}',
                  ],
                ),
              ),
              ..._solicitudesRedesSociales.map(
                (solicitud) => _tarjetaSolicitudEnviada(
                  destinatario:
                      'Redes Sociales · ${_tipoSolicitudRedes(solicitud['tipo_trabajo'])}',
                  actividad:
                      solicitud['actividad_nombre']?.toString() ??
                      'Solicitud de Redes Sociales',
                  estado: _estadoSolicitudRedes(solicitud['estado']),
                  fecha: _fechaHora(solicitud['creada_en']),
                  detalles: [
                    solicitud['detalle']?.toString() ?? '',
                    if (solicitud['respuesta']?.toString().trim().isNotEmpty ==
                        true)
                      'Respuesta: ${solicitud['respuesta']}',
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (esLiderMusicos)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.library_music_outlined),
                  title: const Text('Repertorio y preparación musical'),
                  subtitle: const Text(
                    'Revisar canciones, materiales, solistas e instrumentos asignados.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro/repertorio',
                  ),
                ),
              ),
            if (esPrimeraDirectoraCoral || esSegundaDirectoraCoral) ...[
              Text(
                'Gestión del coral',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.groups_2_outlined),
                  title: const Text('Integrantes, voces y músicos'),
                  subtitle: const Text(
                    'Clasificar las voces por rango y registrar a los músicos sin rango vocal.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.event_note_outlined),
                  title: const Text('Ensayos y asistencia'),
                  subtitle: const Text(
                    'Programar ensayos, pasar asistencia y revisar el resumen de cada fecha.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro/ensayos',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.library_music_outlined),
                  title: const Text('Repertorio de canciones'),
                  subtitle: const Text(
                    'Registrar canciones, tono original, letras, acordes, pistas y solistas.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro/repertorio',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (esTerceraDirectoraCoral) ...[
              Text(
                'Integrantes y voces',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.groups_2_outlined),
                  title: const Text('Integrantes, voces y músicos'),
                  subtitle: const Text(
                    'Actualizar los rangos de voz y la participación de los músicos.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.library_music_outlined),
                  title: const Text('Asignar solistas'),
                  subtitle: const Text(
                    'Elegir quiénes cantarán como solistas en las canciones del repertorio.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/coro/repertorio',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (esCuartaDirectoraCoral) ...[
              Text(
                'Actividades e invitaciones',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: const Text('Calendario general'),
                  subtitle: const Text(
                    'Agendar invitaciones, presentaciones y el aniversario del coral.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/organizacion/${widget.organizacionId}/calendario',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informes para Secretaría',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _esTitular
                          ? 'Cada mes puedes enviar el resumen de tu cartera directamente a Secretaría. No depende de una reunión programada.'
                          : 'La persona titular de este cargo envía el informe mensual.',
                    ),
                    if (_esTitular)
                      Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _guardandoInforme
                                  ? null
                                  : () => _enviarInforme(),
                              icon: const Icon(Icons.send_outlined),
                              label: const Text(
                                'Enviar informe mensual a Secretaría',
                              ),
                            ),
                          ),
                          ..._informesEnviados.map((informe) {
                            final periodo = DateTime.tryParse(
                              informe['periodo_mes']?.toString() ?? '',
                            );
                            final periodoTexto = periodo == null
                                ? 'Mes sin especificar'
                                : '${_nombreMes(periodo.month)} ${periodo.year}';
                            return Card(
                              margin: const EdgeInsets.only(top: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      periodoTexto,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline,
                                          size: 18,
                                        ),
                                        SizedBox(width: 6),
                                        Text('Informe recibido por Secretaría'),
                                      ],
                                    ),
                                    Text(
                                      'Enviado: ${_fecha(informe['enviado_en'])}',
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton.icon(
                                        onPressed: _guardandoInforme
                                            ? null
                                            : () => _enviarInforme(
                                                informe: informe,
                                              ),
                                        icon: const Icon(Icons.edit_outlined),
                                        label: const Text('Corregir informe'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _esPrimeraDirectoraCoral(String nombre) {
    final normalizado = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalizado.contains('1ra directora del coral') ||
        normalizado.contains('1er directora del coral') ||
        normalizado.contains('primera directora del coral') ||
        normalizado.contains('primer directora del coral');
  }

  bool _esSegundaDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('2da directora del coral') ||
        normalizado.contains('2do directora del coral') ||
        normalizado.contains('segunda directora del coral') ||
        normalizado.contains('segundo directora del coral');
  }

  bool _esTerceraDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('3era directora del coral') ||
        normalizado.contains('3ra directora del coral') ||
        normalizado.contains('3er directora del coral') ||
        normalizado.contains('tercera directora del coral') ||
        normalizado.contains('tercer directora del coral');
  }

  bool _esCuartaDirectoraCoral(String nombre) {
    final normalizado = _normalizarCargo(nombre);
    return normalizado.contains('4ta directora del coral') ||
        normalizado.contains('4to directora del coral') ||
        normalizado.contains('cuarta directora del coral') ||
        normalizado.contains('cuarto directora del coral');
  }

  String _normalizarCargo(String nombre) => nombre
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  bool _esLiderMusicos(String nombre) {
    final normalizado = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    return normalizado.contains('1er lider de musicos') ||
        normalizado.contains('primer lider de musicos') ||
        normalizado.contains('2do lider de musicos') ||
        normalizado.contains('segundo lider de musicos');
  }
}
