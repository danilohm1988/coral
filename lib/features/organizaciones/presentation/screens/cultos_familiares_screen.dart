import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class CultosFamiliaresScreen extends StatefulWidget {
  const CultosFamiliaresScreen({
    super.key,
    required this.organizacionId,
    this.modoEncargado = false,
    this.modoAireLibre = false,
    this.eventoIdInicial,
  });

  final String organizacionId;
  final bool modoEncargado;
  final bool modoAireLibre;
  final String? eventoIdInicial;

  @override
  State<CultosFamiliaresScreen> createState() => _CultosFamiliaresScreenState();
}

class _CultosFamiliaresScreenState extends State<CultosFamiliaresScreen> {
  final _db = Supabase.instance.client;
  bool _cargando = true;
  bool _guardando = false;
  bool _esTitular = false;
  String? _miembroId;
  String? _error;
  List<Map<String, dynamic>> _miembros = [];
  List<Map<String, dynamic>> _encargadosCulto = [];
  List<Map<String, dynamic>> _solicitudes = [];
  List<Map<String, dynamic>> _eventos = [];
  List<Map<String, dynamic>> _comisiones = [];
  List<Map<String, dynamic>> _programa = [];
  List<Map<String, dynamic>> _equiposAireLibre = [];
  Set<String> _misCargoIds = {};
  Map<String, Map<String, dynamic>> _menuPorEvento = {};
  Map<String, Map<String, dynamic>> _gastoPorEvento = {};
  String? _qrRecepcionUrl;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final usuario = _db.auth.currentUser;
      if (usuario == null) throw Exception('Inicia sesión para continuar.');
      final resultados = await Future.wait<dynamic>(<Future<dynamic>>[
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('usuario_id', usuario.id)
            .eq('estado', 'activo')
            .maybeSingle(),
        _db.rpc(
          widget.modoAireLibre
              ? 'coral_es_titular_evangelismo'
              : 'coral_es_titular_cultos_familiares',
          params: {'p_organizacion_id': widget.organizacionId},
        ),
        _db
            .from('organizacion_miembros')
            .select('id, usuario_id')
            .eq('organizacion_id', widget.organizacionId)
            .eq('estado', 'activo'),
        _db
            .from('cultos_familiares_solicitudes')
            .select(
              'id, solicitante_miembro_id, mensaje, fecha_solicitada, lugar, maps_url, lineas_micro, estado, creada_en, evento_id',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('creada_en', ascending: false),
        _db
            .from('cultos_familiares_eventos')
            .select(
              'id, titulo, tipo_evento, empieza_en, reprogramaciones, anfitrion_miembro_id, predicador_miembro_id, predicador_externo, lugar, maps_url, lineas_micro, encargado_miembro_id, estado, calendario_id',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('empieza_en'),
        _db
            .from('cultos_familiares_comisiones')
            .select(
              'id, evento_id, codigo, cargo_id, asignados_miembro_ids, detalle, estado, logistica_transporte, logistica_materiales, logistica_iluminacion, logistica_observaciones',
            )
            .eq('organizacion_id', widget.organizacionId),
        _db
            .from('cultos_familiares_programa')
            .select(
              'evento_id, seccion, orden, asignados_miembro_ids, texto_externo',
            )
            .eq('organizacion_id', widget.organizacionId)
            .order('orden'),
        _db
            .from('organizacion_cargos_directiva')
            .select('id, nombre, asignado_miembro_id')
            .eq('organizacion_id', widget.organizacionId),
        _db
            .from('cultos_familiares_refrigerio_menus')
            .select('id, evento_id, nombre, porciones, notas')
            .eq('organizacion_id', widget.organizacionId),
      ]);
      final membresia = resultados[0];
      if (membresia == null) {
        throw Exception('No tienes una membresía activa en esta organización.');
      }
      final miembros = List<Map<String, dynamic>>.from(resultados[2] as List);
      final equiposAireLibre = widget.modoAireLibre
          ? List<Map<String, dynamic>>.from(
              await _db
                  .from('cultos_aire_libre_equipos')
                  .select('evento_id, grupo, sector, miembro_id, es_lider')
                  .eq('organizacion_id', widget.organizacionId),
            )
          : <Map<String, dynamic>>[];
      final usuarios = miembros
          .map((m) => m['usuario_id'].toString())
          .toSet()
          .toList();
      var perfiles = <Map<String, dynamic>>[];
      if (usuarios.isNotEmpty) {
        try {
          perfiles = List<Map<String, dynamic>>.from(
            await _db
                .from('perfiles_miembros')
                .select('usuario_id, nombre_completo')
                .inFilter('usuario_id', usuarios),
          );
        } catch (_) {
          // A member may not be allowed to read profiles outside their own;
          // use the public account name fallback below.
        }
      }
      final perfilPorUsuario = {
        for (final p in perfiles) p['usuario_id'].toString(): p,
      };
      final idsSinPerfil = usuarios
          .where((id) => !perfilPorUsuario.containsKey(id))
          .toList();
      final usuarioPorId = <String, Map<String, dynamic>>{};
      if (idsSinPerfil.isNotEmpty) {
        try {
          final cuentas = await _db
              .from('usuarios')
              .select('id, nombre, usuario')
              .inFilter('id', idsSinPerfil);
          for (final cuenta in cuentas) {
            usuarioPorId[cuenta['id'].toString()] = Map<String, dynamic>.from(
              cuenta,
            );
          }
        } catch (_) {
          // Keep the member visible with a short, stable identifier.
        }
      }
      final nombres = <String, String>{};
      for (final miembro in miembros) {
        final id = miembro['usuario_id'].toString();
        final perfil = perfilPorUsuario[id];
        final nombre = perfil?['nombre_completo']?.toString().trim();
        final cuenta = usuarioPorId[id];
        final nombreCuenta = cuenta?['nombre']?.toString().trim();
        final usuario = cuenta?['usuario']?.toString().trim();
        nombres[miembro['id'].toString()] = nombre?.isNotEmpty == true
            ? nombre!
            : nombreCuenta?.isNotEmpty == true
            ? nombreCuenta!
            : usuario?.isNotEmpty == true
            ? '@$usuario'
            : 'Miembro ${id.substring(0, id.length > 8 ? 8 : id.length)}';
      }
      var encargadosCulto = <Map<String, dynamic>>[];
      if (resultados[1] == true) {
        if (widget.modoAireLibre) {
          encargadosCulto = [
            {
              'id': membresia['id'].toString(),
              'nombre':
                  nombres[membresia['id'].toString()] ??
                  'Encargado de Evangelismo',
            },
          ];
        } else {
          final cargo = await _db
              .from('organizacion_cargos_directiva')
              .select('id, asignado_miembro_id')
              .eq('organizacion_id', widget.organizacionId)
              .ilike('nombre', 'encargado de cultos familiares')
              .maybeSingle();
          final apoyoRows = cargo == null
              ? <Map<String, dynamic>>[]
              : List<Map<String, dynamic>>.from(
                  await _db
                      .from('organizacion_cargo_apoyos')
                      .select('organizacion_miembro_id, asignacion_origen')
                      .eq('organizacion_id', widget.organizacionId)
                      .eq('cargo_id', cargo['id'])
                      .eq('asignacion_origen', 'manual'),
                );
          final ids = <String>{
            if (cargo?['asignado_miembro_id'] != null)
              cargo!['asignado_miembro_id'].toString(),
            ...apoyoRows.map(
              (row) => row['organizacion_miembro_id'].toString(),
            ),
          };
          encargadosCulto = miembros
              .where((m) => ids.contains(m['id'].toString()))
              .map(
                (m) => {
                  'id': m['id'].toString(),
                  'nombre': nombres[m['id'].toString()] ?? 'Miembro',
                },
              )
              .toList();
        }
      }
      final cargosPropios =
          List<Map<String, dynamic>>.from(resultados[7] as List)
              .where(
                (cargo) =>
                    cargo['asignado_miembro_id']?.toString() ==
                    membresia['id'].toString(),
              )
              .map((cargo) => cargo['id'].toString())
              .toSet();
      final menuRows = List<Map<String, dynamic>>.from(resultados[8] as List);
      final eventoIds = List<Map<String, dynamic>>.from(
        resultados[4] as List,
      ).map((evento) => evento['id'].toString()).toList();
      final gastosRows = eventoIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('tesoreria_solicitudes_gasto')
                  .select(
                    'id, culto_familiar_evento_id, solicitado_por, monto, estado, forma_pago_reportada, comprobante_pago_reportado_path, referencia_pago_reportada, pago_reportado_en',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('culto_familiar_evento_id', eventoIds)
                  .order('created_at', ascending: false),
            );
      final gastoPorEvento = <String, Map<String, dynamic>>{};
      for (final gasto in gastosRows) {
        gastoPorEvento.putIfAbsent(
          gasto['culto_familiar_evento_id'].toString(),
          () => gasto,
        );
      }
      String? qrRecepcionUrl;
      if (gastoPorEvento.values.any((gasto) => gasto['estado'] == 'aprobado')) {
        try {
          final qrPath = await _db.rpc(
            'coral_refrigerio_qr_recepcion',
            params: {'p_organizacion_id': widget.organizacionId},
          );
          if (qrPath is String && qrPath.isNotEmpty) {
            qrRecepcionUrl = await _db.storage
                .from('tesoreria_comprobantes')
                .createSignedUrl(qrPath, 3600);
          }
        } catch (_) {}
      }
      final menuIds = menuRows.map((menu) => menu['id'].toString()).toList();
      final ingredientes = menuIds.isEmpty
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(
              await _db
                  .from('cultos_familiares_refrigerio_ingredientes')
                  .select(
                    'id, menu_id, nombre, cantidad, unidad, costo_unitario_estimado, orden',
                  )
                  .eq('organizacion_id', widget.organizacionId)
                  .inFilter('menu_id', menuIds)
                  .order('orden'),
            );
      final menuPorEvento = <String, Map<String, dynamic>>{};
      for (final menu in menuRows) {
        final menuId = menu['id'].toString();
        menuPorEvento[menu['evento_id'].toString()] = {
          ...menu,
          'ingredientes': ingredientes
              .where((item) => item['menu_id'].toString() == menuId)
              .toList(),
        };
      }
      if (!mounted) return;
      setState(() {
        _miembroId = membresia['id'].toString();
        _esTitular = resultados[1] == true;
        _miembros =
            miembros
                .map(
                  (m) => {
                    'id': m['id'].toString(),
                    'nombre': nombres[m['id'].toString()] ?? 'Miembro',
                  },
                )
                .toList()
              ..sort(
                (a, b) =>
                    a['nombre'].toString().compareTo(b['nombre'].toString()),
              );
        _encargadosCulto = encargadosCulto;
        _solicitudes = List<Map<String, dynamic>>.from(resultados[3] as List);
        _eventos = List<Map<String, dynamic>>.from(resultados[4] as List);
        _comisiones = List<Map<String, dynamic>>.from(resultados[5] as List);
        _programa = List<Map<String, dynamic>>.from(resultados[6] as List);
        _equiposAireLibre = equiposAireLibre;
        _misCargoIds = cargosPropios;
        _menuPorEvento = menuPorEvento;
        _gastoPorEvento = gastoPorEvento;
        _qrRecepcionUrl = qrRecepcionUrl;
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

  String _nombreMiembro(Object? id) {
    for (final miembro in _miembros) {
      if (miembro['id'].toString() == id?.toString()) {
        return miembro['nombre'].toString();
      }
    }
    return 'Miembro de la organización';
  }

  String _fechaHora(Object? valor) {
    final fecha = DateTime.tryParse(valor?.toString() ?? '')?.toLocal();
    if (fecha == null) return 'Fecha pendiente';
    return '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${fecha.hour.toString().padLeft(2, '0')}:${fecha.minute.toString().padLeft(2, '0')}';
  }

  String _fechaSolicitud(Object? valor) {
    final texto = valor?.toString() ?? '';
    final partes = texto.split('-');
    if (partes.length == 3 && partes[0].length == 4) {
      return '${partes[2]}/${partes[1]}/${partes[0]}';
    }
    return texto.isEmpty ? 'pendiente' : texto;
  }

  void _mensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _abrirGoogleMaps(String ubicacion, [String? enlace]) async {
    final link = enlace?.trim() ?? '';
    final uri = link.isNotEmpty
        ? Uri.tryParse(link)
        : Uri.https('www.google.com', '/maps/search/', {
            'api': '1',
            'query': ubicacion,
          });
    final host = uri?.host.toLowerCase() ?? '';
    final esMaps =
        host == 'maps.app.goo.gl' ||
        host == 'google.com' ||
        host.endsWith('.google.com');
    if (uri == null ||
        uri.scheme != 'https' ||
        !esMaps ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _mensaje(
        'No se pudo abrir Google Maps. Revisa la dirección o el enlace.',
      );
    }
  }

  String _resumenSolicitud(Map<String, dynamic> solicitud) {
    final partes = <String>[
      'Fecha propuesta: ${_fechaSolicitud(solicitud['fecha_solicitada'])}',
      'Lugar: ${solicitud['lugar']?.toString().trim().isNotEmpty == true ? solicitud['lugar'] : 'sin dirección'}',
      if (solicitud['lineas_micro']?.toString().trim().isNotEmpty == true)
        'Micros: ${solicitud['lineas_micro']}',
      if (solicitud['mensaje']?.toString().trim().isNotEmpty == true)
        'Nota: ${solicitud['mensaje']}',
    ];
    return partes.join(' · ');
  }

  bool _fechaOcupada(DateTime fecha, {String? excluirEventoId}) {
    final dia = DateUtils.dateOnly(fecha);
    return _eventos.any((evento) {
      if (evento['estado'] != 'programado' ||
          evento['id']?.toString() == excluirEventoId) {
        return false;
      }
      final inicio = DateTime.tryParse(
        evento['empieza_en']?.toString() ?? '',
      )?.toLocal();
      return inicio != null && DateUtils.isSameDay(inicio, dia);
    });
  }

  DateTime? _primeraFechaDisponible(DateTime desde, {String? excluirEventoId}) {
    var dia = DateUtils.dateOnly(desde);
    for (var intento = 0; intento < 3650; intento++) {
      if (!_fechaOcupada(dia, excluirEventoId: excluirEventoId)) return dia;
      dia = dia.add(const Duration(days: 1));
    }
    return null;
  }

  Future<void> _reprogramarCulto(Map<String, dynamic> evento) async {
    if (_guardando || _miembroId == null) return;
    if (evento['estado'] != 'programado') {
      _mensaje('Solo se puede reprogramar un culto que sigue programado.');
      return;
    }
    final reprogramaciones = (evento['reprogramaciones'] as num?)?.toInt() ?? 0;
    if (reprogramaciones >= 1) {
      _mensaje(
        widget.modoAireLibre
            ? 'Este culto al aire libre ya fue reprogramado una vez.'
            : 'Este culto ya fue reprogramado una vez. Coordina otro anfitrión.',
      );
      return;
    }
    final fechaActual =
        DateTime.tryParse(evento['empieza_en']?.toString() ?? '')?.toLocal() ??
        DateTime.now().add(const Duration(days: 7));
    if (DateTime.now().isAfter(fechaActual.subtract(const Duration(days: 7)))) {
      _mensaje(
        widget.modoAireLibre
            ? 'El plazo para reprogramar este culto cerró.'
            : 'El plazo para reprogramar cerró. Coordina otro anfitrión para el culto.',
      );
      return;
    }
    final fechaMinima = DateUtils.dateOnly(
      DateTime.now().add(const Duration(days: 7)),
    );
    final fechaInicial =
        !DateUtils.dateOnly(fechaActual).isBefore(fechaMinima) &&
            !_fechaOcupada(
              fechaActual,
              excluirEventoId: evento['id'].toString(),
            )
        ? DateUtils.dateOnly(fechaActual)
        : _primeraFechaDisponible(
            fechaMinima,
            excluirEventoId: evento['id'].toString(),
          );
    if (fechaInicial == null) {
      _mensaje('No se encontraron fechas disponibles para reprogramar.');
      return;
    }
    final fecha = await showDatePicker(
      context: context,
      initialDate: fechaInicial,
      firstDate: fechaMinima,
      lastDate: DateTime(2100),
      helpText: 'Selecciona una fecha disponible',
      selectableDayPredicate: (dia) =>
          !_fechaOcupada(dia, excluirEventoId: evento['id'].toString()),
    );
    if (fecha == null || !mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(fechaActual),
    );
    if (hora == null || !mounted) return;
    final nuevaFecha = DateTime(
      fecha.year,
      fecha.month,
      fecha.day,
      hora.hour,
      hora.minute,
    );
    if (nuevaFecha.isBefore(DateTime.now().add(const Duration(days: 7)))) {
      _mensaje(
        'La nueva fecha también debe quedar al menos una semana adelante.',
      );
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db
          .from('cultos_familiares_eventos')
          .update({'empieza_en': nuevaFecha.toUtc().toIso8601String()})
          .eq('id', evento['id'].toString());
      await _cargar();
      _mensaje(
        widget.modoAireLibre
            ? 'Culto al aire libre reprogramado. Se avisó a las áreas involucradas.'
            : 'Culto reprogramado. Se avisó al anfitrión y a las áreas involucradas.',
      );
    } catch (e) {
      _mensaje('No se pudo reprogramar el culto: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _solicitarCulto() async {
    if (_miembroId == null || _guardando) return;
    final datos = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => _SolicitudCultoFamiliarForm(
          nombreMiembro: _nombreMiembro(_miembroId),
          correo: _db.auth.currentUser?.email,
          abrirMaps: _abrirGoogleMaps,
        ),
      ),
    );
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db.from('cultos_familiares_solicitudes').insert({
        'organizacion_id': widget.organizacionId,
        'solicitante_miembro_id': _miembroId,
        'fecha_solicitada': datos['fecha_solicitada'],
        'lugar': datos['lugar'],
        'maps_url': datos['maps_url'],
        'lineas_micro': datos['lineas_micro'],
        'mensaje': datos['mensaje'],
      });
      await _cargar();
      _mensaje(
        'Solicitud enviada a la persona encargada de Cultos familiares.',
      );
    } catch (e) {
      _mensaje('No se pudo enviar la solicitud: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _programarCulto([Map<String, dynamic>? solicitud]) async {
    if (!_esTitular || _guardando) return;
    if (_encargadosCulto.isEmpty) {
      _mensaje(
        widget.modoAireLibre
            ? 'No se pudo identificar al encargado de Evangelismo.'
            : 'Asigna al titular y sus tres colaboradores manuales en Directiva y equipos antes de programar.',
      );
      return;
    }
    final titulo = TextEditingController(
      text: widget.modoAireLibre ? 'Culto al aire libre' : 'Culto familiar',
    );
    final lugar = TextEditingController(
      text: solicitud?['lugar']?.toString() ?? '',
    );
    final mapa = TextEditingController(
      text: solicitud?['maps_url']?.toString() ?? '',
    );
    final lineas = TextEditingController(
      text: solicitud?['lineas_micro']?.toString() ?? '',
    );
    final predicadorExterno = TextEditingController();
    final solicitanteId = solicitud?['solicitante_miembro_id']?.toString();
    // Una solicitud de miembro propone a esa persona como anfitrión. Si el
    // culto se crea manualmente, el líder debe elegir anfitrión explícitamente.
    var anfitrionId = _miembros.any((m) => m['id'].toString() == solicitanteId)
        ? solicitanteId
        : null;
    var encargadoId = _encargadosCulto.first['id'].toString();
    String? predicadorId;
    var usaPredicadorExterno = false;
    var fecha =
        DateTime.tryParse(solicitud?['fecha_solicitada']?.toString() ?? '') ??
        DateTime.now().add(const Duration(days: 7));
    var hora = const TimeOfDay(hour: 18, minute: 0);
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 18,
            ),
            title: Text(
              widget.modoAireLibre
                  ? 'Programar culto al aire libre'
                  : 'Programar culto familiar',
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titulo,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del culto',
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Inicio del culto'),
                      subtitle: Text(
                        '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year} · ${hora.format(context)}${_fechaOcupada(fecha) ? ' · Fecha ocupada, elige otra' : ''}',
                      ),
                      trailing: const Icon(Icons.edit_calendar_outlined),
                      onTap: () async {
                        final fechaMinima = DateUtils.dateOnly(
                          DateTime.now().subtract(const Duration(days: 1)),
                        );
                        final primeraLibre = _primeraFechaDisponible(
                          fechaMinima,
                        );
                        if (primeraLibre == null) {
                          _mensaje('No se encontraron fechas disponibles.');
                          return;
                        }
                        final fechaInicial =
                            DateUtils.dateOnly(fecha).isBefore(fechaMinima) ||
                                _fechaOcupada(fecha)
                            ? primeraLibre
                            : DateUtils.dateOnly(fecha);
                        final elegida = await showDatePicker(
                          context: context,
                          initialDate: fechaInicial,
                          firstDate: fechaMinima,
                          lastDate: DateTime(2100),
                          helpText: 'Selecciona una fecha disponible',
                          selectableDayPredicate: (dia) => !_fechaOcupada(dia),
                        );
                        if (elegida == null || !context.mounted) return;
                        final horaElegida = await showTimePicker(
                          context: context,
                          initialTime: hora,
                        );
                        if (horaElegida == null) return;
                        refrescar(() {
                          fecha = elegida;
                          hora = horaElegida;
                        });
                      },
                    ),
                    if (!widget.modoAireLibre)
                      DropdownButtonFormField<String>(
                        initialValue: anfitrionId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Casa del miembro anfitrión',
                        ),
                        items: _miembros
                            .map(
                              (m) => DropdownMenuItem(
                                value: m['id'].toString(),
                                child: Text(
                                  m['nombre'].toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            refrescar(() => anfitrionId = value),
                      )
                    else
                      const ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.campaign_outlined),
                        title: Text('Actividad coordinada por Evangelismo'),
                      ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Predicador externo a la organización'),
                      value: usaPredicadorExterno,
                      onChanged: (value) => refrescar(() {
                        usaPredicadorExterno = value;
                        predicadorId = null;
                      }),
                    ),
                    if (usaPredicadorExterno)
                      TextField(
                        controller: predicadorExterno,
                        decoration: const InputDecoration(
                          labelText: 'Nombre del predicador',
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: predicadorId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Predicador de la organización (opcional)',
                        ),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('Elegir después'),
                          ),
                          ..._miembros.map(
                            (m) => DropdownMenuItem(
                              value: m['id'].toString(),
                              child: Text(
                                m['nombre'].toString(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            refrescar(() => predicadorId = value),
                      ),
                    if (!widget.modoAireLibre)
                      DropdownButtonFormField<String>(
                        initialValue: encargadoId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Encargado de este culto',
                        ),
                        items: _encargadosCulto
                            .map(
                              (m) => DropdownMenuItem(
                                value: m['id'].toString(),
                                child: Text(
                                  m['nombre'].toString(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) => refrescar(() {
                          if (value != null) encargadoId = value;
                        }),
                      )
                    else
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Encargado de Evangelismo'),
                        subtitle: Text(_nombreMiembro(_miembroId)),
                      ),
                    TextField(
                      controller: lugar,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Ubicación o dirección',
                      ),
                    ),
                    TextField(
                      controller: mapa,
                      keyboardType: TextInputType.url,
                      onChanged: (_) => refrescar(() {}),
                      decoration: InputDecoration(
                        labelText: 'Enlace de Google Maps',
                        prefixIcon: const Icon(Icons.map_outlined),
                        suffixIcon: IconButton(
                          tooltip: 'Abrir ubicación',
                          onPressed: () =>
                              _abrirGoogleMaps(lugar.text.trim(), mapa.text),
                          icon: const Icon(Icons.open_in_new),
                        ),
                      ),
                    ),
                    TextField(
                      controller: lineas,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Líneas de micro cercanas',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed:
                    (!widget.modoAireLibre && anfitrionId == null) ||
                        titulo.text.trim().length < 3 ||
                        _fechaOcupada(fecha)
                    ? null
                    : () => Navigator.pop(dialogContext, {
                        'titulo': titulo.text.trim(),
                        'lugar': lugar.text.trim(),
                        'maps_url': mapa.text.trim(),
                        'lineas': lineas.text.trim(),
                        'anfitrion_id': widget.modoAireLibre
                            ? _miembroId
                            : anfitrionId,
                        'encargado_id': encargadoId,
                        'predicador_id': usaPredicadorExterno
                            ? null
                            : predicadorId,
                        'predicador_externo': usaPredicadorExterno
                            ? predicadorExterno.text.trim()
                            : null,
                        'empieza_en': DateTime(
                          fecha.year,
                          fecha.month,
                          fecha.day,
                          hora.hour,
                          hora.minute,
                        ).toUtc().toIso8601String(),
                      }),
                icon: const Icon(Icons.event_available_outlined),
                label: const Text('Programar y compartir'),
              ),
            ],
          );
        },
      ),
    );
    titulo.dispose();
    lugar.dispose();
    mapa.dispose();
    lineas.dispose();
    predicadorExterno.dispose();
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      final evento = await _db
          .from('cultos_familiares_eventos')
          .insert({
            'organizacion_id': widget.organizacionId,
            'tipo_evento': widget.modoAireLibre ? 'aire_libre' : 'familiar',
            'titulo': datos['titulo'],
            'empieza_en': datos['empieza_en'],
            'anfitrion_miembro_id': datos['anfitrion_id'],
            'predicador_miembro_id': datos['predicador_id'],
            'predicador_externo': datos['predicador_externo'],
            'lugar': datos['lugar'],
            'maps_url': datos['maps_url'],
            'lineas_micro': datos['lineas'],
            'encargado_miembro_id': datos['encargado_id'],
            'creado_por': _db.auth.currentUser!.id,
          })
          .select('id')
          .single();
      if (solicitud != null) {
        await _db
            .from('cultos_familiares_solicitudes')
            .update({
              'estado': 'programada',
              'revisada_por': _db.auth.currentUser!.id,
              'evento_id': evento['id'],
              'actualizada_en': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', solicitud['id'].toString());
      }
      await _cargar();
      _mensaje('Culto programado en el calendario general.');
    } catch (e) {
      _mensaje('No se pudo programar el culto: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            widget.modoAireLibre
                ? 'Culto al aire libre'
                : 'Solicitar culto familiar',
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final misSolicitudes = _solicitudes
        .where((s) => s['solicitante_miembro_id'].toString() == _miembroId)
        .toList();
    final pendientes = _solicitudes
        .where((s) => s['estado'] == 'pendiente')
        .toList();
    final vistaEncargado =
        _esTitular && (widget.modoEncargado || widget.modoAireLibre);
    final eventosVisibles = _eventos.where(
      (evento) =>
          evento['tipo_evento'] ==
          (widget.modoAireLibre ? 'aire_libre' : 'familiar'),
    );
    final cultosProgramados = <Widget>[
      const SizedBox(height: 16),
      Text(
        widget.modoAireLibre
            ? 'Cultos al aire libre programados'
            : 'Cultos familiares programados',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (eventosVisibles.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              widget.modoAireLibre
                  ? 'Todavía no hay cultos al aire libre programados.'
                  : 'Todavía no hay cultos familiares programados.',
            ),
          ),
        ),
      ...eventosVisibles.map(
        (evento) => Card(
          child: ExpansionTile(
            initiallyExpanded:
                evento['id'].toString() == widget.eventoIdInicial,
            leading: const Icon(Icons.event_available_outlined),
            title: Text(evento['titulo'].toString()),
            subtitle: Text(
              '${_fechaHora(evento['empieza_en'])} · ${evento['lugar']?.toString().isNotEmpty == true ? evento['lugar'] : 'Ubicación pendiente'}',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _tarjetaCronogramaLimpio(
                evento,
                mostrarComisiones: vistaEncargado,
              ),
              if (!vistaEncargado &&
                  evento['estado'] == 'programado' &&
                  evento['anfitrion_miembro_id']?.toString() == _miembroId &&
                  _puedeReprogramarAhora(evento))
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _guardando
                        ? null
                        : () => _reprogramarCulto(evento),
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Reprogramar fecha'),
                  ),
                ),
              if (vistaEncargado) ...[
                _detalle(
                  evento['tipo_evento'] == 'aire_libre'
                      ? 'Responsable de Evangelismo'
                      : 'Anfitrión',
                  _nombreMiembro(evento['anfitrion_miembro_id']),
                ),
                if (evento['maps_url']?.toString().trim().isNotEmpty == true ||
                    evento['lugar']?.toString().trim().isNotEmpty == true)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _abrirGoogleMaps(
                        evento['lugar']?.toString() ?? '',
                        evento['maps_url']?.toString(),
                      ),
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Abrir ubicación en Google Maps'),
                    ),
                  ),
                if (evento['estado'] == 'programado' &&
                    (_esTitular ||
                        evento['anfitrion_miembro_id']?.toString() ==
                            _miembroId)) ...[
                  if (((evento['reprogramaciones'] as num?)?.toInt() ?? 0) <
                          1 &&
                      !DateTime.now().isAfter(
                        (DateTime.tryParse(
                                  evento['empieza_en']?.toString() ?? '',
                                )?.toLocal() ??
                                DateTime.now())
                            .subtract(const Duration(days: 7)),
                      ))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _guardando
                            ? null
                            : () => _reprogramarCulto(evento),
                        icon: const Icon(Icons.edit_calendar_outlined),
                        label: const Text('Reprogramar fecha'),
                      ),
                    )
                  else
                    _detalle(
                      'Reprogramación',
                      ((evento['reprogramaciones'] as num?)?.toInt() ?? 0) >= 1
                          ? 'Ya se utilizó la única reprogramación permitida.'
                          : 'El plazo cerró una semana antes del culto.',
                    ),
                ],
                _detalle(
                  evento['tipo_evento'] == 'aire_libre'
                      ? 'Encargado de Evangelismo'
                      : 'Encargado de este culto',
                  _nombreMiembro(evento['encargado_miembro_id']),
                ),
                _detalle(
                  'Predicador',
                  evento['predicador_externo']?.toString().trim().isNotEmpty ==
                          true
                      ? evento['predicador_externo'].toString()
                      : evento['predicador_miembro_id'] == null
                      ? 'Pendiente de definir'
                      : _nombreMiembro(evento['predicador_miembro_id']),
                ),
                if (evento['lineas_micro']?.toString().trim().isNotEmpty ==
                    true)
                  _detalle(
                    'Líneas de micro',
                    evento['lineas_micro'].toString(),
                  ),
                const SizedBox(height: 12),
                Text(
                  evento['tipo_evento'] == 'aire_libre'
                      ? 'Comisiones del culto al aire libre'
                      : 'Comisiones del culto familiar',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                ..._comisiones
                    .where(
                      (fila) =>
                          fila['evento_id'].toString() ==
                          evento['id'].toString(),
                    )
                    .map((comision) {
                      final detalleComision = [
                        if (comision['detalle']?.toString().trim().isNotEmpty ==
                            true)
                          comision['detalle'].toString(),
                        if (comision['logistica_transporte']
                                ?.toString()
                                .trim()
                                .isNotEmpty ==
                            true)
                          'Transporte: ${comision['logistica_transporte']}',
                        if (comision['logistica_materiales']
                                ?.toString()
                                .trim()
                                .isNotEmpty ==
                            true)
                          'Materiales: ${comision['logistica_materiales']}',
                        if (comision['logistica_iluminacion']
                                ?.toString()
                                .trim()
                                .isNotEmpty ==
                            true)
                          'Iluminación: ${comision['logistica_iluminacion']}',
                        if (comision['logistica_observaciones']
                                ?.toString()
                                .trim()
                                .isNotEmpty ==
                            true)
                          'Notas: ${comision['logistica_observaciones']}',
                      ];
                      final esTitularComision =
                          comision['cargo_id'] != null &&
                          _misCargoIds.contains(
                            comision['cargo_id'].toString(),
                          );
                      final esRefrigerio = comision['codigo'] == 'REF';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          _nombreComision(comision['codigo']?.toString()),
                        ),
                        subtitle: Text(
                          [
                            _estadoComision(comision['estado']?.toString()),
                            ...detalleComision,
                          ].join(' · '),
                        ),
                        trailing: esTitularComision
                            ? IconButton(
                                tooltip: 'Asignar equipo',
                                icon: const Icon(Icons.group_add_outlined),
                                onPressed: _guardando
                                    ? null
                                    : () => _responderComision(comision),
                              )
                            : null,
                        onTap: esRefrigerio
                            ? () => _abrirMenuRefrigerio(evento)
                            : null,
                      );
                    }),
                if (_comisiones
                    .where(
                      (fila) =>
                          fila['evento_id'].toString() ==
                              evento['id'].toString() &&
                          fila['codigo'] == 'REF',
                    )
                    .isEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Refrigerio'),
                    subtitle: const Text('Sin equipo asignado'),
                  ),
                if (widget.modoAireLibre) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Equipos para repartir folletos',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Cuatro equipos de cuatro personas. Cada equipo trabaja como máximo a dos cuadras del lugar del culto.',
                  ),
                  ..._tarjetasEquiposAireLibre(evento),
                  if (vistaEncargado &&
                      _equiposDelEventoAireLibre(evento).isEmpty &&
                      evento['estado'] == 'programado') ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _guardando
                          ? null
                          : () => _generarEquiposAireLibre(evento),
                      icon: const Icon(Icons.groups_2_outlined),
                      label: const Text('Formar los cuatro equipos'),
                    ),
                  ],
                ],
                if (evento['tipo_evento'] != 'aire_libre' &&
                    _puedeChatearLogistica(evento)) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _abrirChatLogistica(evento),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text(
                      'Conversación entre Logística y anfitrión',
                    ),
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: evento['calendario_id'] == null
                        ? null
                        : () => context.push(
                            '/organizacion/${widget.organizacionId}/calendario?evento=${evento['calendario_id']}',
                          ),
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: const Text('Ver en calendario general'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.modoAireLibre
              ? 'Culto al aire libre'
              : vistaEncargado
              ? 'Cultos familiares'
              : 'Solicitar culto familiar',
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (vistaEncargado || widget.modoAireLibre) ...cultosProgramados,
            if (!vistaEncargado && !widget.modoAireLibre)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.home_work_outlined),
                  title: const Text('Quiero un culto familiar'),
                  subtitle: const Text(
                    'Envía la fecha, dirección y referencias de transporte a la persona encargada.',
                  ),
                  trailing: _guardando
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: _guardando ? null : _solicitarCulto,
                ),
              ),
            if (!vistaEncargado &&
                !widget.modoAireLibre &&
                misSolicitudes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Mis solicitudes',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ...misSolicitudes.map(
                (s) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.mark_email_read_outlined),
                    title: Text(_estadoSolicitud(s['estado']?.toString())),
                    subtitle: Text(_resumenSolicitud(s)),
                    trailing: Text(_fechaHora(s['creada_en'])),
                  ),
                ),
              ),
            ],
            if (vistaEncargado && !widget.modoAireLibre) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Solicitudes de culto familiar',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      if (pendientes.isEmpty)
                        const Text('No hay solicitudes pendientes.'),
                      ...pendientes.map(
                        (s) => Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.home_work_outlined),
                              title: Text(
                                _nombreMiembro(s['solicitante_miembro_id']),
                              ),
                              subtitle: Text(_resumenSolicitud(s)),
                              trailing: IconButton(
                                tooltip: 'Ver ubicación en Google Maps',
                                icon: const Icon(Icons.map_outlined),
                                onPressed: _guardando
                                    ? null
                                    : () => _abrirGoogleMaps(
                                        s['lugar']?.toString() ?? '',
                                        s['maps_url']?.toString(),
                                      ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: _guardando
                                    ? null
                                    : () => _programarCulto(s),
                                icon: const Icon(
                                  Icons.event_available_outlined,
                                ),
                                label: const Text('Programar culto familiar'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _guardando ? null : () => _programarCulto(),
                icon: const Icon(Icons.add),
                label: Text('Programar nuevo culto'),
              ),
            ],
            if (vistaEncargado && widget.modoAireLibre)
              FilledButton.icon(
                onPressed: _guardando ? null : () => _programarCulto(),
                icon: const Icon(Icons.add),
                label: const Text('Programar culto al aire libre'),
              ),
            if (!vistaEncargado && !widget.modoAireLibre) ...cultosProgramados,
          ],
        ),
      ),
    );
  }

  String _estadoSolicitud(String? estado) => switch (estado) {
    'programada' => 'Culto programado',
    'en_revision' => 'Solicitud en revisión',
    'cerrada' => 'Solicitud cerrada',
    _ => 'Solicitud pendiente',
  };

  bool _puedeGestionarMenu(Map<String, dynamic> evento) {
    final comisiones = _comisiones.where(
      (comision) =>
          comision['evento_id'].toString() == evento['id'].toString() &&
          comision['codigo'] == 'REF',
    );
    if (comisiones.isEmpty) return false;
    final refrigerio = comisiones.first;
    // La comisión puede incluir colaboradores para participar en el evento,
    // pero administrar el menú y pedir su compra corresponde al titular actual.
    return refrigerio['cargo_id'] != null &&
        _misCargoIds.contains(refrigerio['cargo_id'].toString());
  }

  double _totalMenu(Map<String, dynamic> menu) {
    final ingredientes = menu['ingredientes'] as List? ?? const [];
    return ingredientes.fold<double>(0, (total, raw) {
      final ingrediente = Map<String, dynamic>.from(raw as Map);
      final cantidad = (ingrediente['cantidad'] as num?)?.toDouble() ?? 0;
      final costo =
          (ingrediente['costo_unitario_estimado'] as num?)?.toDouble() ?? 0;
      return total + cantidad * costo;
    });
  }

  Future<void> _abrirMenuRefrigerio(Map<String, dynamic> evento) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
        title: const Text('Refrigerio'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: _panelMenuRefrigerio(
              evento,
              cerrarPanel: () => Navigator.pop(dialogContext),
            ),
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

  Widget _panelMenuRefrigerio(
    Map<String, dynamic> evento, {
    required VoidCallback cerrarPanel,
  }) {
    final menu = _menuPorEvento[evento['id'].toString()];
    final puedeGestionar = _puedeGestionarMenu(evento);
    final ingredientes = (menu?['ingredientes'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (menu == null) ...[
            const SizedBox(height: 4),
            const Text('El equipo todavía no ha preparado el menú.'),
          ] else ...[
            const SizedBox(height: 6),
            Text(
              menu['nombre'].toString(),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (puedeGestionar) ...[
              const SizedBox(height: 6),
              Text('${menu['porciones']} porciones'),
              if (menu['notas']?.toString().trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(menu['notas'].toString()),
                ),
              const SizedBox(height: 8),
              const Text('Ingredientes'),
              ...ingredientes.map((ingrediente) {
                final cantidad = ingrediente['cantidad'];
                final unidad = ingrediente['unidad']?.toString() ?? '';
                final nombre = ingrediente['nombre']?.toString() ?? '';
                final precio =
                    (ingrediente['costo_unitario_estimado'] as num?)
                        ?.toDouble() ??
                    0;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.shopping_basket_outlined, size: 20),
                  title: Text('$cantidad $unidad · $nombre'),
                  subtitle: Text(
                    'Estimado: Bs ${precio.toStringAsFixed(2)} por unidad',
                  ),
                );
              }),
              Text(
                'Total estimado: Bs ${_totalMenu(menu).toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
          if (puedeGestionar) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _guardando
                      ? null
                      : () => _editarMenuRefrigerio(
                          evento,
                          menu,
                          cerrarPanel: cerrarPanel,
                        ),
                  icon: const Icon(Icons.restaurant_menu_outlined),
                  label: Text(menu == null ? 'Preparar menú' : 'Editar menú'),
                ),
                if (menu != null)
                  FilledButton.tonalIcon(
                    onPressed: _guardando || ingredientes.isEmpty
                        ? null
                        : () => _solicitarCompraMenu(
                            evento,
                            menu,
                            cerrarPanel: cerrarPanel,
                          ),
                    icon: const Icon(Icons.shopping_cart_outlined),
                    label: const Text('Enviar lista a Tesorería'),
                  ),
              ],
            ),
          ],
          _panelPagoRefrigerio(evento),
        ],
      ),
    );
  }

  Widget _panelPagoRefrigerio(Map<String, dynamic> evento) {
    final gasto = _gastoPorEvento[evento['id'].toString()];
    if (gasto == null || gasto['solicitado_por'] != _db.auth.currentUser?.id) {
      return const SizedBox.shrink();
    }
    final estado = gasto['estado']?.toString() ?? 'pendiente';
    final reportado = gasto['pago_reportado_en'] != null;
    final monto = (gasto['monto'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          Text(
            'Solicitud a Tesorería: Bs ${monto.toStringAsFixed(2)} · $estado',
          ),
          if (estado == 'aprobado' && !reportado)
            FilledButton.icon(
              onPressed: _guardando ? null : () => _reportarPagoCulto(gasto),
              icon: const Icon(Icons.qr_code_2_outlined),
              label: const Text('Pagar y enviar comprobante'),
            ),
          if (reportado)
            Text(
              'Pago informado por ${gasto['forma_pago_reportada']} · ${_fechaHora(gasto['pago_reportado_en'])}${estado == 'pagado' ? ' · Registrado en caja' : ' · Pendiente de verificación por Tesorería'}',
            ),
          if (gasto['comprobante_pago_reportado_path'] != null)
            TextButton.icon(
              onPressed: () => _verComprobantePagoCulto(gasto),
              icon: const Icon(Icons.image_outlined),
              label: const Text('Ver comprobante guardado'),
            ),
        ],
      ),
    );
  }

  Future<void> _reportarPagoCulto(Map<String, dynamic> gasto) async {
    var formaPago = 'qr';
    XFile? comprobante;
    final referencia = TextEditingController();
    final monto = (gasto['monto'] as num?)?.toDouble() ?? 0;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          title: const Text('Reportar pago de Refrigerio'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tesorería aprobó Bs ${monto.toStringAsFixed(2)}.'),
                  if (formaPago == 'qr') ...[
                    const SizedBox(height: 10),
                    if (_qrRecepcionUrl != null)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: 210,
                            maxWidth: 250,
                          ),
                          child: Image.network(
                            _qrRecepcionUrl!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      )
                    else
                      const Text(
                        'Tesorería todavía no cargó su QR de recepción.',
                      ),
                  ],
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'qr', label: Text('QR')),
                      ButtonSegment(value: 'efectivo', label: Text('Efectivo')),
                    ],
                    selected: {formaPago},
                    onSelectionChanged: (value) => refrescar(() {
                      formaPago = value.first;
                      comprobante = null;
                    }),
                  ),
                  if (formaPago == 'qr')
                    OutlinedButton.icon(
                      onPressed: () async {
                        final archivo = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 85,
                        );
                        if (archivo != null && context.mounted) {
                          refrescar(() => comprobante = archivo);
                        }
                      },
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(comprobante?.name ?? 'Subir comprobante QR'),
                    ),
                  TextField(
                    controller: referencia,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Referencia o nota (opcional)',
                    ),
                  ),
                  const Text(
                    'Tesorería verificará el pago y lo registrará en el libro de caja.',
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
              child: const Text('Reportar pago'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true || !mounted) {
      referencia.dispose();
      return;
    }
    if (formaPago == 'qr' && comprobante == null) {
      referencia.dispose();
      _mensaje('Adjunta el comprobante QR.');
      return;
    }
    if (formaPago == 'qr' && _qrRecepcionUrl == null) {
      referencia.dispose();
      _mensaje('Tesorería debe cargar el QR de recepción antes del pago.');
      return;
    }
    setState(() => _guardando = true);
    String? path;
    try {
      if (formaPago == 'qr' && comprobante != null) {
        final extension = comprobante!.name.split('.').last.toLowerCase();
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (contentType == null) {
          throw Exception('Usa una imagen JPG, PNG o WEBP.');
        }
        path =
            '${widget.organizacionId}/refrigerio_pagos/${gasto['id']}/${DateTime.now().microsecondsSinceEpoch}.$extension';
        await _db.storage
            .from('tesoreria_comprobantes')
            .uploadBinary(
              path,
              await comprobante!.readAsBytes(),
              fileOptions: FileOptions(contentType: contentType),
            );
      }
      await _db.rpc(
        'coral_refrigerio_reportar_pago',
        params: {
          'p_solicitud_gasto_id': gasto['id'],
          'p_forma_pago': formaPago,
          'p_comprobante_path': path,
          'p_referencia': referencia.text.trim().isEmpty
              ? null
              : referencia.text.trim(),
        },
      );
      await _cargar();
      _mensaje(
        'Pago informado. Tesorería debe verificarlo y registrarlo en caja.',
      );
    } catch (e) {
      if (path != null) {
        try {
          await _db.storage.from('tesoreria_comprobantes').remove([path]);
        } catch (_) {}
      }
      _mensaje('No se pudo reportar el pago: $e');
    } finally {
      referencia.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _verComprobantePagoCulto(Map<String, dynamic> gasto) async {
    final path = gasto['comprobante_pago_reportado_path']?.toString();
    if (path == null || path.isEmpty) return;
    try {
      final url = await _db.storage
          .from('tesoreria_comprobantes')
          .createSignedUrl(path, 3600);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Comprobante de Refrigerio'),
          content: SizedBox(
            width: 460,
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

  Future<void> _editarMenuRefrigerio(
    Map<String, dynamic> evento,
    Map<String, dynamic>? menuExistente, {
    VoidCallback? cerrarPanel,
  }) async {
    if (!_puedeGestionarMenu(evento) || _guardando) return;
    final nombre = TextEditingController(
      text: menuExistente?['nombre']?.toString() ?? '',
    );
    final porciones = TextEditingController(
      text: menuExistente?['porciones']?.toString() ?? '',
    );
    final notas = TextEditingController(
      text: menuExistente?['notas']?.toString() ?? '',
    );
    final filasIniciales = menuExistente?['ingredientes'] as List? ?? const [];
    Map<String, TextEditingController> crearFila([
      Map<String, dynamic>? origen,
    ]) => {
      'nombre': TextEditingController(
        text: origen?['nombre']?.toString() ?? '',
      ),
      'cantidad': TextEditingController(
        text: origen?['cantidad']?.toString() ?? '',
      ),
      'unidad': TextEditingController(
        text: origen?['unidad']?.toString() ?? '',
      ),
      'costo': TextEditingController(
        text: origen?['costo_unitario_estimado']?.toString() ?? '',
      ),
    };
    final filas = filasIniciales
        .map((fila) => crearFila(Map<String, dynamic>.from(fila as Map)))
        .toList();
    if (filas.isEmpty) filas.add(crearFila());
    String? errorFormulario;
    final datos = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          title: const Text('Menú y lista de ingredientes'),
          content: SizedBox(
            width: 540,
            height: 540,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextField(
                    controller: nombre,
                    maxLength: 160,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del menú',
                    ),
                  ),
                  TextField(
                    controller: porciones,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Porciones previstas',
                    ),
                  ),
                  TextField(
                    controller: notas,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Notas del menú, servicio o restricciones',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Ingredientes y costo estimado por unidad',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  ...filas.asMap().entries.map((entrada) {
                    final indice = entrada.key;
                    final fila = entrada.value;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            TextField(
                              controller: fila['nombre'],
                              maxLength: 160,
                              decoration: const InputDecoration(
                                labelText: 'Ingrediente',
                              ),
                            ),
                            TextField(
                              controller: fila['cantidad'],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Cantidad',
                              ),
                            ),
                            TextField(
                              controller: fila['unidad'],
                              maxLength: 40,
                              decoration: const InputDecoration(
                                labelText: 'Unidad (kg, litro, unidad...)',
                              ),
                            ),
                            TextField(
                              controller: fila['costo'],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Costo unitario estimado (Bs)',
                                prefixText: 'Bs ',
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: filas.length == 1
                                    ? null
                                    : () => refrescar(() {
                                        final quitada = filas.removeAt(indice);
                                        for (final controller
                                            in quitada.values) {
                                          controller.dispose();
                                        }
                                      }),
                                icon: const Icon(Icons.remove_circle_outline),
                                label: const Text('Quitar ingrediente'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => refrescar(() => filas.add(crearFila())),
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir ingrediente'),
                    ),
                  ),
                  if (errorFormulario != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        errorFormulario!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                final raciones = int.tryParse(porciones.text.trim());
                if (nombre.text.trim().length < 3 ||
                    raciones == null ||
                    raciones < 1) {
                  refrescar(
                    () => errorFormulario =
                        'Indica un nombre y una cantidad válida de porciones.',
                  );
                  return;
                }
                final items = <Map<String, dynamic>>[];
                for (final fila in filas) {
                  final cantidad = double.tryParse(
                    fila['cantidad']!.text.trim().replaceAll(',', '.'),
                  );
                  final costo = double.tryParse(
                    fila['costo']!.text.trim().replaceAll(',', '.'),
                  );
                  if (fila['nombre']!.text.trim().length < 2 ||
                      fila['unidad']!.text.trim().isEmpty ||
                      cantidad == null ||
                      cantidad <= 0 ||
                      costo == null ||
                      costo <= 0) {
                    refrescar(
                      () => errorFormulario =
                          'Completa cada ingrediente con cantidad, unidad y costo mayor a cero.',
                    );
                    return;
                  }
                  items.add({
                    'nombre': fila['nombre']!.text.trim(),
                    'cantidad': cantidad,
                    'unidad': fila['unidad']!.text.trim(),
                    'costo_unitario_estimado': costo,
                  });
                }
                Navigator.pop(dialogContext, {
                  'nombre': nombre.text.trim(),
                  'porciones': raciones,
                  'notas': notas.text.trim(),
                  'ingredientes': items,
                });
              },
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar menú'),
            ),
          ],
        ),
      ),
    );
    nombre.dispose();
    porciones.dispose();
    notas.dispose();
    for (final fila in filas) {
      for (final controller in fila.values) {
        controller.dispose();
      }
    }
    if (datos == null || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_culto_refrigerio_guardar_menu',
        params: {
          'p_evento_id': evento['id'],
          'p_nombre': datos['nombre'],
          'p_porciones': datos['porciones'],
          'p_notas': datos['notas'],
          'p_ingredientes': datos['ingredientes'],
        },
      );
      await _cargar();
      _mensaje('Menú e ingredientes guardados.');
      cerrarPanel?.call();
    } catch (e) {
      _mensaje('No se pudo guardar el menú: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _solicitarCompraMenu(
    Map<String, dynamic> evento,
    Map<String, dynamic> menu, {
    VoidCallback? cerrarPanel,
  }) async {
    if (!_puedeGestionarMenu(evento) || _guardando) return;
    final total = _totalMenu(menu);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Enviar lista a Tesorería'),
        content: Text(
          'Se enviará la lista de ingredientes del menú ${menu['nombre']} '
          'por un estimado de Bs ${total.toStringAsFixed(2)}. '
          'Tesorería deberá aprobar la solicitud antes de registrar el gasto.',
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
    );
    if (confirmar != true || !mounted) return;
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_culto_refrigerio_solicitar_compra_menu',
        params: {'p_evento_id': evento['id']},
      );
      await _cargar();
      _mensaje('Lista enviada a Tesorería para aprobación.');
      cerrarPanel?.call();
    } catch (e) {
      _mensaje('No se pudo enviar la lista a Tesorería: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String _nombreComision(String? codigo) => switch (codigo) {
    'LOG' => 'Logística',
    'MUS' => 'Músicos',
    'ALB' => 'Alabanza',
    'REF' => 'Refrigerio',
    'SOC' => 'Redes sociales',
    'INT' => 'Intercesión',
    'CON' => 'Consolidación y nuevos convertidos',
    'EVA' => 'Evangelismo',
    _ => 'Comisión',
  };

  List<Map<String, dynamic>> _equiposDelEventoAireLibre(
    Map<String, dynamic> evento,
  ) => _equiposAireLibre
      .where((fila) => fila['evento_id'].toString() == evento['id'].toString())
      .toList()
    ..sort((a, b) => (a['grupo'] as num).compareTo(b['grupo'] as num));

  List<Widget> _tarjetasEquiposAireLibre(Map<String, dynamic> evento) {
    final filas = _equiposDelEventoAireLibre(evento);
    final grupos = <int, List<Map<String, dynamic>>>{};
    for (final fila in filas) {
      final grupo = (fila['grupo'] as num).toInt();
      grupos.putIfAbsent(grupo, () => []).add(fila);
    }
    return grupos.entries.map((entrada) {
      final integrantes = entrada.value;
      final jefe = integrantes.where((fila) => fila['es_lider'] == true);
      final nombres = integrantes
          .where((fila) => fila['es_lider'] != true)
          .map((fila) => _nombreMiembro(fila['miembro_id']))
          .toList();
      return Card(
        child: ListTile(
          leading: CircleAvatar(child: Text('${entrada.key}')),
          title: Text('Grupo ${entrada.key} · ${integrantes.first['sector']}'),
          subtitle: Text(
            'Jefe: ${jefe.isEmpty ? 'Pendiente' : _nombreMiembro(jefe.first['miembro_id'])}\n'
            'Equipo: ${nombres.isEmpty ? 'Pendiente' : nombres.join(', ')}',
          ),
          isThreeLine: true,
        ),
      );
    }).toList();
  }

  Future<void> _generarEquiposAireLibre(Map<String, dynamic> evento) async {
    setState(() => _guardando = true);
    try {
      await _db.rpc(
        'coral_aire_libre_generar_equipos',
        params: {
          'p_organizacion_id': widget.organizacionId,
          'p_evento_id': evento['id'].toString(),
        },
      );
      await _cargar();
      _mensaje('Se formaron los cuatro equipos de evangelismo.');
    } catch (e) {
      _mensaje('No se pudieron formar los equipos: $e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String _nombreSeccion(String? seccion) => switch (seccion) {
    'inicio' => 'Inicio',
    'alabanza' => 'Alabanza',
    'lectura_central' => 'Lectura central',
    'participaciones' => 'Participaciones',
    'adoracion' => 'Alabanza de adoración',
    'mensaje' => 'Mensaje',
    _ => 'Actividad',
  };

  bool _puedeReprogramarAhora(Map<String, dynamic> evento) {
    final reprogramaciones = (evento['reprogramaciones'] as num?)?.toInt() ?? 0;
    final fecha = DateTime.tryParse(
      evento['empieza_en']?.toString() ?? '',
    )?.toLocal();
    return reprogramaciones < 1 &&
        fecha != null &&
        DateTime.now().isBefore(fecha.subtract(const Duration(days: 7)));
  }

  Widget _tarjetaCronogramaLimpio(
    Map<String, dynamic> evento, {
    required bool mostrarComisiones,
  }) {
    final filasPrograma =
        _programa
            .where(
              (fila) => fila['evento_id'].toString() == evento['id'].toString(),
            )
            .toList()
          ..sort(
            (a, b) =>
                (a['orden'] as num? ?? 0).compareTo(b['orden'] as num? ?? 0),
          );
    final filasComisiones = _comisiones
        .where(
          (fila) => fila['evento_id'].toString() == evento['id'].toString(),
        )
        .toList();

    Widget punto(String titulo, String responsables) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4, right: 9),
            child: Icon(Icons.check_circle_outline, size: 17),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(responsables),
              ],
            ),
          ),
        ],
      ),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cronograma del culto',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text('${_fechaHora(evento['empieza_en'])} · ${evento['lugar']}'),
            const Divider(height: 18),
            ...filasPrograma.map((fila) {
              final ids = (fila['asignados_miembro_ids'] as List? ?? const [])
                  .map((id) => _nombreMiembro(id))
                  .toList();
              final externo = fila['texto_externo']?.toString().trim();
              final responsables = externo?.isNotEmpty == true
                  ? externo!
                  : ids.isEmpty
                  ? 'Pendiente de asignar'
                  : ids.join(', ');
              return punto(
                _nombreSeccion(fila['seccion']?.toString()),
                responsables,
              );
            }),
            if (mostrarComisiones && filasComisiones.isNotEmpty) ...[
              const Divider(height: 18),
              Text('Comisiones', style: Theme.of(context).textTheme.titleSmall),
              ...filasComisiones.map((fila) {
                final ids = (fila['asignados_miembro_ids'] as List? ?? const [])
                    .map((id) => _nombreMiembro(id))
                    .toList();
                final estado = _estadoComision(fila['estado']?.toString());
                return punto(
                  _nombreComision(fila['codigo']?.toString()),
                  ids.isEmpty ? estado : '$estado · ${ids.join(', ')}',
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  String _estadoComision(String? estado) => switch (estado) {
    'respondida' => 'Equipo confirmado',
    'sin_equipo' => 'Cargo sin titular asignado',
    _ => 'Solicitud enviada',
  };

  Future<void> _responderComision(Map<String, dynamic> comision) async {
    final seleccionados =
        (comision['asignados_miembro_ids'] as List? ?? const [])
            .map((id) => id.toString())
            .toSet();
    final detalle = TextEditingController(
      text: comision['detalle']?.toString() ?? '',
    );
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 20,
            ),
            title: Text(
              'Asignar ${_nombreComision(comision['codigo']?.toString())}',
            ),
            content: SizedBox(
              width: 500,
              height: 520,
              child: Column(
                children: [
                  TextField(
                    controller: detalle,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 3000,
                    decoration: const InputDecoration(
                      labelText: 'Detalle para el cronograma',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _miembros.length,
                      itemBuilder: (context, index) {
                        final miembro = _miembros[index];
                        final id = miembro['id'].toString();
                        return CheckboxListTile(
                          value: seleccionados.contains(id),
                          title: Text(miembro['nombre'].toString()),
                          onChanged: (valor) => refrescar(() {
                            if (valor == true) {
                              seleccionados.add(id);
                            } else {
                              seleccionados.remove(id);
                            }
                          }),
                        );
                      },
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
                child: const Text('Enviar equipo'),
              ),
            ],
          );
        },
      ),
    );
    if (guardar != true || !mounted) {
      detalle.dispose();
      return;
    }
    setState(() => _guardando = true);
    try {
      await _db
          .from('cultos_familiares_comisiones')
          .update({
            'asignados_miembro_ids': seleccionados.toList(),
            'detalle': detalle.text.trim(),
            'estado': seleccionados.isEmpty ? 'pendiente' : 'respondida',
            'actualizada_por': _db.auth.currentUser!.id,
            'actualizada_en': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', comision['id'].toString());
      await _cargar();
      _mensaje('Asignación enviada al cronograma del culto.');
    } catch (e) {
      _mensaje('No se pudo enviar la asignación: $e');
    } finally {
      detalle.dispose();
      if (mounted) setState(() => _guardando = false);
    }
  }

  bool _puedeChatearLogistica(Map<String, dynamic> evento) {
    if (_miembroId == evento['anfitrion_miembro_id']?.toString()) return true;
    final logistica = _comisiones.where(
      (c) =>
          c['evento_id'].toString() == evento['id'].toString() &&
          c['codigo'] == 'LOG',
    );
    return _misCargoIds.any(
      (id) => logistica.any((c) => c['cargo_id']?.toString() == id),
    );
  }

  Future<void> _abrirChatLogistica(Map<String, dynamic> evento) async {
    if (!_puedeChatearLogistica(evento)) return;
    final mensaje = TextEditingController();
    var cargando = true;
    var cargado = false;
    List<Map<String, dynamic>> mensajes = [];
    void Function(void Function())? refrescarVista;
    Future<void> cargar() async {
      if (cargado) return;
      cargado = true;
      try {
        final filas = await _db
            .from('cultos_familiares_logistica_chat')
            .select('id, autor_miembro_id, mensaje, creada_en')
            .eq('evento_id', evento['id'].toString())
            .order('creada_en');
        mensajes = List<Map<String, dynamic>>.from(filas);
      } catch (e) {
        _mensaje('No se pudo cargar la conversación: $e');
      } finally {
        cargando = false;
        refrescarVista?.call(() {});
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refrescar) {
          refrescarVista = refrescar;
          if (!cargado) cargar();
          return AlertDialog(
            title: const Text('Logística y anfitrión'),
            content: SizedBox(
              width: 480,
              height: 440,
              child: Column(
                children: [
                  Expanded(
                    child: cargando
                        ? const Center(child: CircularProgressIndicator())
                        : mensajes.isEmpty
                        ? const Center(child: Text('Aún no hay mensajes.'))
                        : ListView(
                            children: mensajes
                                .map(
                                  (fila) => ListTile(
                                    title: Text(
                                      _nombreMiembro(fila['autor_miembro_id']),
                                    ),
                                    subtitle: Text(fila['mensaje'].toString()),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  TextField(
                    controller: mensaje,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Escribe un mensaje',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cerrar'),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final texto = mensaje.text.trim();
                  if (texto.isEmpty || _miembroId == null) return;
                  try {
                    await _db.from('cultos_familiares_logistica_chat').insert({
                      'organizacion_id': widget.organizacionId,
                      'evento_id': evento['id'],
                      'autor_miembro_id': _miembroId,
                      'mensaje': texto,
                    });
                    mensaje.clear();
                    cargado = false;
                    cargando = true;
                    await cargar();
                  } catch (e) {
                    _mensaje('No se pudo enviar el mensaje: $e');
                  }
                },
                icon: const Icon(Icons.send_outlined),
                label: const Text('Enviar'),
              ),
            ],
          );
        },
      ),
    );
    mensaje.dispose();
  }

  Widget _detalle(String etiqueta, String valor) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 160,
          child: Text(
            etiqueta,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: Text(valor)),
      ],
    ),
  );
}

class _SolicitudCultoFamiliarForm extends StatefulWidget {
  const _SolicitudCultoFamiliarForm({
    required this.nombreMiembro,
    required this.correo,
    required this.abrirMaps,
  });

  final String nombreMiembro;
  final String? correo;
  final Future<void> Function(String ubicacion, [String? enlace]) abrirMaps;

  @override
  State<_SolicitudCultoFamiliarForm> createState() =>
      _SolicitudCultoFamiliarFormState();
}

class _SolicitudCultoFamiliarFormState
    extends State<_SolicitudCultoFamiliarForm> {
  final _formKey = GlobalKey<FormState>();
  final _ubicacion = TextEditingController();
  final _enlaceMapa = TextEditingController();
  final _lineas = TextEditingController();
  final _nota = TextEditingController();
  DateTime _fecha = DateTime.now().add(const Duration(days: 7));
  bool _pegandoEnlace = false;

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (!mounted || elegida == null) return;
    setState(() => _fecha = elegida);
  }

  Future<void> _pegarEnlaceMaps() async {
    setState(() => _pegandoEnlace = true);
    try {
      final contenido = await Clipboard.getData(Clipboard.kTextPlain);
      final texto = contenido?.text?.trim() ?? '';
      final uri = Uri.tryParse(texto);
      final host = uri?.host.toLowerCase() ?? '';
      final esMaps = host == 'maps.app.goo.gl' ||
          host == 'goo.gl' ||
          host == 'google.com' ||
          host.endsWith('.google.com');
      if (uri == null || uri.scheme != 'https' || !esMaps) {
        _mostrarMensaje(
          'No encontré un enlace de Google Maps. En Maps, pulsa Compartir y luego Copiar vínculo.',
        );
        return;
      }
      _enlaceMapa.text = texto;
      final direccionCompartida = uri.queryParameters['q'] ??
          uri.queryParameters['query'] ??
          _nombreDesdeRuta(uri.path);
      if (_ubicacion.text.trim().isEmpty && direccionCompartida.isNotEmpty) {
        _ubicacion.text = direccionCompartida;
      }
      _mostrarMensaje('Enlace de Google Maps agregado a la solicitud.');
    } finally {
      if (mounted) setState(() => _pegandoEnlace = false);
    }
  }

  String _nombreDesdeRuta(String ruta) {
    final partes = ruta.split('/');
    final indice = partes.indexWhere((parte) => parte == 'place');
    if (indice < 0 || indice + 1 >= partes.length) return '';
    return Uri.decodeComponent(partes[indice + 1]).replaceAll('+', ' ');
  }

  void _mostrarMensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  void _enviar() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(<String, dynamic>{
      'fecha_solicitada':
          '${_fecha.year.toString().padLeft(4, '0')}-${_fecha.month.toString().padLeft(2, '0')}-${_fecha.day.toString().padLeft(2, '0')}',
      'lugar': _ubicacion.text.trim(),
      'maps_url': _enlaceMapa.text.trim(),
      'lineas_micro': _lineas.text.trim(),
      'mensaje': _nota.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Solicitar culto familiar'),
        leading: IconButton(
          tooltip: 'Cancelar',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(widget.nombreMiembro),
                  subtitle: Text(
                    widget.correo ?? 'Correo de la cuenta no disponible',
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: const Text('Fecha propuesta'),
                  subtitle: Text(
                    '${_fecha.day.toString().padLeft(2, '0')}/${_fecha.month.toString().padLeft(2, '0')}/${_fecha.year}',
                  ),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: _elegirFecha,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _ubicacion,
                  maxLength: 500,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Dirección de la casa',
                    hintText: 'Zona, calle, número o referencia',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Escribe la dirección o una referencia de la casa.'
                      : null,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => widget.abrirMaps(
                    _ubicacion.text.trim(),
                    _enlaceMapa.text.trim(),
                  ),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Abrir Google Maps para buscar la casa'),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 4, bottom: 8),
                  child: Text(
                    'En Google Maps, busca la casa y usa Compartir > Copiar vínculo. Vuelve a Coral y pega el vínculo aquí.',
                  ),
                ),
                TextFormField(
                  controller: _enlaceMapa,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Enlace de Google Maps (opcional)',
                    hintText: 'Pega el vínculo compartido desde Maps',
                    prefixIcon: Icon(Icons.link_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _pegandoEnlace ? null : _pegarEnlaceMaps,
                    icon: _pegandoEnlace
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.content_paste_outlined),
                    label: const Text('Pegar enlace copiado de Google Maps'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _lineas,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Líneas de micro que pasan cerca',
                    prefixIcon: Icon(Icons.directions_bus_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nota,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nota adicional (opcional)',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _enviar,
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Enviar solicitud'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ubicacion.dispose();
    _enlaceMapa.dispose();
    _lineas.dispose();
    _nota.dispose();
    super.dispose();
  }
}
