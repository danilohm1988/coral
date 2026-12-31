import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Cuestionario dinámico Coral 1.0.
/// Lee preguntas/opciones de Supabase y guarda respuestas por evaluación.
/// Presenta los resultados calculados de forma segura por Supabase.

class CuestionarioScreen extends StatefulWidget {
  const CuestionarioScreen({super.key});

  @override
  State<CuestionarioScreen> createState() => _CuestionarioScreenState();
}

class _CuestionarioScreenState extends State<CuestionarioScreen>
    with WidgetsBindingObserver {
  late String _versionId;

  final SupabaseClient _supabase = Supabase.instance.client;
  final PageController _pageController = PageController();

  final Color _fondo = const Color(0xFFF5F7FC);
  final Color _textoPrincipal = const Color(0xFF17233C);
  final Color _textoSecundario = const Color(0xFF7B879B);

  bool _cargando = true;
  bool _guardando = false;
  String? _error;
  String? _errorAccion;
  int _currentPage = 0;

  List<Map<String, dynamic>> _membresias = [];
  Map<String, dynamic>? _membresiaElegida;
  List<Map<String, dynamic>> _preguntas = [];
  Map<String, String> _nombresAfinidad = {};
  Map<String, int> _ordenAreasAfinidad = {};

  String? _evaluacionId;
  bool _evaluacionFinalizada = false;
  List<Map<String, dynamic>> _resultados = [];
  bool _resultadosDisponibles = false;

  Timer? _temporizadorTexto;
  Future<void> _colaGuardado = Future<void>.value();
  Future<void>? _creacionEvaluacionEnCurso;
  bool _restaurando = false;
  final Map<String, Map<String, dynamic>> _preguntasPendientesGuardar = {};

  String? get _claveProgreso {
    final userId = _supabase.auth.currentUser?.id;
    final membresiaId = _membresiaElegida?['id']?.toString();
    if (userId == null || membresiaId == null) return null;
    return 'coral_cuestionario_pagina_${userId}_${membresiaId}_$_versionId';
  }

  // Las respuestas se mantienen en memoria al navegar hacia atrás/adelante.
  final Map<String, Set<String>> _opcionesSeleccionadas = {};
  final Map<String, String> _respuestasTexto = {};

  int get _totalPreguntas => _preguntas.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inicializar();
  }

  Future<void> _inicializar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        throw Exception('No hay una sesión activa. Inicia sesión nuevamente.');
      }

      // La membresía activa identifica el contexto organizacional del intento.
      final membresiasRaw = await _supabase
          .from('organizacion_miembros')
          .select(
            'id, organizacion_id, usuario_id, estado, rol, organizaciones(id, nombre)',
          )
          .eq('usuario_id', user.id)
          .eq('estado', 'activo');

      _membresias = List<Map<String, dynamic>>.from(membresiasRaw)
          .where((m) => m['rol']?.toString().toLowerCase() != 'propietario')
          .toList();

      if (_membresias.isEmpty) {
        if (mounted) context.go('/inicio');
        return;
      }

      // Si hay más de una membresía activa, el usuario elige; no se escoge
      // arbitrariamente una organización.
      if (_membresias.length == 1) {
        _membresiaElegida = _membresias.first;
        await _cargarPreguntas();
        await _cargarEvaluacionPendiente();
      }
    } catch (e) {
      _error = _mensajeError(e);
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients && _preguntas.isNotEmpty) {
            _pageController.jumpToPage(_currentPage);
          }
        });
      }
    }
  }

  Future<void> _cargarPreguntas() async {
    final membresiaId = _membresiaElegida?['id']?.toString();
    final organizacionId = _membresiaElegida?['organizacion_id']?.toString();
    final pendienteFuture = () async {
      if (membresiaId == null) return null;
      final fila = await _supabase
          .from('cuestionario_evaluaciones')
          .select('id, version_id')
          .eq('organizacion_miembro_id', membresiaId)
          .eq('estado', 'en_progreso')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return fila == null ? null : Map<String, dynamic>.from(fila);
    }();
    final areasFuture = () async {
      if (organizacionId == null) return <Map<String, dynamic>>[];
      final filas = await _supabase
          .from('cuestionario_areas_servicio')
          .select('codigo, nombre, orden')
          .eq('organizacion_id', organizacionId)
          .order('orden');
      return List<Map<String, dynamic>>.from(filas);
    }();
    final versionPublicadaFuture = _versionPublicadaOrganizacion(
      organizacionId,
    );
    final datosIniciales = await Future.wait<dynamic>(<Future<dynamic>>[
      pendienteFuture,
      areasFuture,
      versionPublicadaFuture,
    ]);
    final pendiente = datosIniciales[0] as Map<String, dynamic>?;
    final areas = datosIniciales[1] as List<Map<String, dynamic>>;
    final versionPublicada = datosIniciales[2] as Map<String, dynamic>?;

    _nombresAfinidad = {
      for (final area in areas)
        area['codigo'].toString(): area['nombre'].toString(),
    };
    _ordenAreasAfinidad = {
      for (final area in areas)
        area['codigo'].toString(): (area['orden'] as num?)?.toInt() ?? 999,
    };
    final version = pendiente == null
        ? versionPublicada
        : await _supabase
              .from('cuestionario_versiones')
              .select('id, numero_version, nombre, estado, cantidad_preguntas')
              .eq('id', pendiente['version_id'])
              .maybeSingle();

    if (version == null) {
      throw Exception(
        'No se encontró una versión disponible del cuestionario.',
      );
    }

    _versionId = version['id'] as String;

    final preguntasRaw = await _supabase
        .from('cuestionario_preguntas')
        .select(
          'id, version_id, codigo, numero, bloque, texto, tipo, obligatoria, '
          'configuracion, cuestionario_opciones('
          'id, pregunta_id, codigo, texto, orden, activa, puntuaciones)',
        )
        .eq('version_id', _versionId)
        .order('numero');

    // Al publicarse una versión con preguntas nuevas, quien ya terminó la
    // anterior responde solo las nuevas. Se mantiene ese filtro si la nueva
    // evaluación ya empezó y luego se reanuda; una evaluación pendiente de una
    // versión anterior conserva todas las preguntas de esa versión.
    Set<String> codigosYaRespondidos = <String>{};
    final pendienteEsVersionActual =
        pendiente != null && pendiente['version_id'] == _versionId;
    if (membresiaId != null &&
        (pendiente == null || pendienteEsVersionActual)) {
      final anterior = await _supabase
          .from('cuestionario_evaluaciones')
          .select('version_id')
          .eq('organizacion_miembro_id', membresiaId)
          .eq('estado', 'completada')
          .neq('version_id', _versionId)
          .order('completada_en', ascending: false)
          .limit(1)
          .maybeSingle();
      final versionAnteriorId = anterior?['version_id']?.toString();
      if (versionAnteriorId != null) {
        final codigos = await _supabase
            .from('cuestionario_preguntas')
            .select('codigo')
            .eq('version_id', versionAnteriorId);
        codigosYaRespondidos = (codigos as List)
            .map((fila) => (fila as Map)['codigo']?.toString() ?? '')
            .where((codigo) => codigo.isNotEmpty)
            .toSet();
      }
    }

    final preguntas = List<Map<String, dynamic>>.from(
      (preguntasRaw as List).map((item) {
        final pregunta = Map<String, dynamic>.from(item as Map);
        final opcionesRaw =
            (pregunta['cuestionario_opciones'] as List? ?? const []);
        final opciones = List<Map<String, dynamic>>.from(
          opcionesRaw
              .map((opcion) => Map<String, dynamic>.from(opcion as Map))
              .where((opcion) => opcion['activa'] == true)
              .toList()
            ..sort((a, b) => (a['orden'] as num).compareTo(b['orden'] as num)),
        );
        pregunta['opciones'] = opciones;
        return pregunta;
      }).where((pregunta) {
        final codigo = pregunta['codigo']?.toString();
        return codigo == null || !codigosYaRespondidos.contains(codigo);
      }),
    );
    for (final pregunta in preguntas) {
      final opciones = (pregunta['opciones'] as List? ?? const []).where(
        (opcion) => opcion['activa'] == true,
      );
      var mejorCodigo = '';
      var mayorPuntaje = 0.0;
      for (final codigo in _nombresAfinidad.keys) {
        final puntajes = opciones.map((opcion) {
          final pesos = opcion['puntuaciones'] as Map? ?? const {};
          return (pesos[codigo] as num?)?.toDouble() ?? 0;
        }).toList();
        final total = pregunta['tipo'] == 'seleccion_multiple'
            ? puntajes.fold<double>(0, (suma, valor) => suma + valor)
            : puntajes.fold<double>(
                0,
                (mayor, valor) => valor > mayor ? valor : mayor,
              );
        if (total > mayorPuntaje) {
          mejorCodigo = codigo;
          mayorPuntaje = total;
        }
      }
      pregunta['bloque'] = mejorCodigo.isEmpty ? 'general' : mejorCodigo;
    }
    preguntas.sort((a, b) {
      final areaA = a['bloque']?.toString() ?? 'general';
      final areaB = b['bloque']?.toString() ?? 'general';
      final ordenA = _ordenAreasAfinidad[areaA] ?? 100000;
      final ordenB = _ordenAreasAfinidad[areaB] ?? 100000;
      final porArea = ordenA.compareTo(ordenB);
      if (porArea != 0) return porArea;
      return (a['numero'] as num).compareTo(b['numero'] as num);
    });

    if (preguntas.isEmpty) {
      throw Exception(
        'La versión del cuestionario no tiene preguntas activas.',
      );
    }

    for (final pregunta in preguntas) {
      final tipo = pregunta['tipo'] as String?;
      final opciones = pregunta['opciones'] as List;
      if ((tipo == 'seleccion_unica' || tipo == 'seleccion_multiple') &&
          opciones.isEmpty) {
        throw Exception(
          'La pregunta ${pregunta['numero']} no tiene opciones activas.',
        );
      }
    }

    _preguntas = preguntas;
  }

  Future<Map<String, dynamic>?> _versionPublicadaOrganizacion(
    String? organizacionId,
  ) async {
    if (organizacionId != null) {
      final propia = await _supabase
          .from('cuestionario_versiones')
          .select('id, numero_version, nombre, estado, cantidad_preguntas')
          .eq('organizacion_id', organizacionId)
          .eq('estado', 'publicada')
          .order('numero_version', ascending: false)
          .limit(1)
          .maybeSingle();
      if (propia != null) return Map<String, dynamic>.from(propia);
    }
    final base = await _supabase
        .from('cuestionario_versiones')
        .select('id, numero_version, nombre, estado, cantidad_preguntas')
        .isFilter('organizacion_id', null)
        .eq('estado', 'publicada')
        .order('numero_version', ascending: false)
        .limit(1)
        .maybeSingle();
    return base == null ? null : Map<String, dynamic>.from(base);
  }

  /// Recupera el intento pendiente y todas las respuestas confirmadas en Supabase.
  /// La posición exacta se conserva localmente en el dispositivo; si se inicia
  /// sesión desde otro dispositivo, se retoma después de la última respuesta guardada.
  Future<void> _cargarEvaluacionPendiente() async {
    final membresia = _membresiaElegida;
    if (membresia == null) return;

    final evaluacion = await _supabase
        .from('cuestionario_evaluaciones')
        .select('id')
        .eq('organizacion_miembro_id', membresia['id'])
        .eq('version_id', _versionId)
        .eq('estado', 'en_progreso')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();

    _opcionesSeleccionadas.clear();
    _respuestasTexto.clear();
    _evaluacionId = evaluacion?['id']?.toString();

    if (_evaluacionId == null) {
      _currentPage = 0;
      await _guardarPaginaLocal(0);
      return;
    }

    _restaurando = true;
    try {
      final respuestasRaw = await _supabase
          .from('cuestionario_respuestas')
          .select('pregunta_id, opcion_id, respuesta_texto')
          .eq('evaluacion_id', _evaluacionId!);

      for (final item in respuestasRaw as List) {
        final respuesta = Map<String, dynamic>.from(item as Map);
        final preguntaId = respuesta['pregunta_id']?.toString();
        final opcionId = respuesta['opcion_id']?.toString();
        final texto = respuesta['respuesta_texto']?.toString();

        if (preguntaId == null) continue;
        if (opcionId != null && opcionId.isNotEmpty) {
          _opcionesSeleccionadas
              .putIfAbsent(preguntaId, () => <String>{})
              .add(opcionId);
        }
        if (texto != null && texto.isNotEmpty) {
          _respuestasTexto[preguntaId] = texto;
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final key = _claveProgreso;
      final guardada = key == null ? null : prefs.getInt(key);
      var pagina = guardada ?? 0;

      if (guardada == null) {
        var ultimaRespondida = -1;
        for (var i = 0; i < _preguntas.length; i++) {
          if (_tieneRespuesta(_preguntas[i])) ultimaRespondida = i;
        }
        pagina = _preguntas.isEmpty
            ? 0
            : (ultimaRespondida + 1).clamp(0, _preguntas.length - 1).toInt();
      }

      _currentPage = _preguntas.isEmpty
          ? 0
          : pagina.clamp(0, _preguntas.length - 1).toInt();
      if (mounted && _pageController.hasClients) {
        _pageController.jumpToPage(_currentPage);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients && _preguntas.isNotEmpty) {
            _pageController.jumpToPage(_currentPage);
          }
        });
      }
      if (mounted) setState(() {});
    } finally {
      _restaurando = false;
    }
  }

  Future<void> _guardarPaginaLocal(int pagina) async {
    final key = _claveProgreso;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, pagina);
    } catch (_) {
      // La persistencia remota de respuestas no depende de esta preferencia.
    }
  }

  /// Serializa los guardados para evitar que una respuesta anterior termine
  /// sobrescribiendo una selección más reciente.
  Future<void> _encolarGuardado(Map<String, dynamic> pregunta) {
    final preguntaId = pregunta['id'] as String;
    if (_evaluacionFinalizada) {
      _preguntasPendientesGuardar.remove(preguntaId);
      return Future<void>.value();
    }
    final siguiente = _colaGuardado.catchError((_) {}).then((_) async {
      if (_evaluacionFinalizada) return;
      await _crearEvaluacionSiHaceFalta();
      await _guardarRespuestaPregunta(pregunta);
      _preguntasPendientesGuardar.remove(preguntaId);
    });
    _colaGuardado = siguiente;
    return siguiente;
  }

  void _programarGuardado(Map<String, dynamic> pregunta) {
    if (_evaluacionFinalizada ||
        _restaurando ||
        (_evaluacionId == null && !_tieneRespuesta(pregunta))) {
      return;
    }
    _preguntasPendientesGuardar[pregunta['id'] as String] = pregunta;
    _temporizadorTexto?.cancel();
    _temporizadorTexto = Timer(const Duration(milliseconds: 650), () {
      _encolarGuardado(pregunta).catchError((error) {
        _comprobarSiYaFinalizo().then((yaFinalizo) {
          if (!yaFinalizo && mounted) {
            _mostrarMensaje(
              'No se pudo guardar automáticamente. Se intentará de nuevo al continuar. ${_mensajeError(error)}',
            );
          }
        });
      });
    });
  }

  Future<void> _vaciarGuardadosPendientes() async {
    if (_evaluacionFinalizada) return;
    _temporizadorTexto?.cancel();

    final pagina = _preguntas.isEmpty
        ? 0
        : _currentPage.clamp(0, _preguntas.length - 1).toInt();
    await _guardarPaginaLocal(pagina);

    // Guarda todas las preguntas modificadas, no solo la que está visible.
    final pendientes = _preguntasPendientesGuardar.values.toList();
    for (final pregunta in pendientes) {
      await _encolarGuardado(pregunta);
    }
    await _colaGuardado.catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _vaciarGuardadosPendientes().catchError((_) {});
    }
  }

  Future<void> _elegirMembresia(Map<String, dynamic> membresia) async {
    setState(() {
      _cargando = true;
      _error = null;
      _membresiaElegida = membresia;
    });

    try {
      _evaluacionId = null;
      _evaluacionFinalizada = false;
      _opcionesSeleccionadas.clear();
      _respuestasTexto.clear();
      _preguntasPendientesGuardar.clear();
      await _cargarPreguntas();
      await _cargarEvaluacionPendiente();
    } catch (e) {
      _error = _mensajeError(e);
    } finally {
      if (mounted) {
        setState(() => _cargando = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pageController.hasClients && _preguntas.isNotEmpty) {
            _pageController.jumpToPage(_currentPage);
          }
        });
      }
    }
  }

  Future<void> _crearEvaluacionSiHaceFalta() async {
    if (_evaluacionId != null) return;
    if (_creacionEvaluacionEnCurso != null) {
      await _creacionEvaluacionEnCurso;
      return;
    }

    final future = () async {
      final membresia = _membresiaElegida;
      if (membresia == null) {
        throw Exception('Selecciona la organización para continuar.');
      }

      // Reutiliza una evaluación pendiente existente para no duplicar intentos.
      final pendiente = await _supabase
          .from('cuestionario_evaluaciones')
          .select('id')
          .eq('organizacion_miembro_id', membresia['id'])
          .eq('version_id', _versionId)
          .eq('estado', 'en_progreso')
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (pendiente != null) {
        _evaluacionId = pendiente['id'] as String;
        return;
      }

      final inserted = await _supabase
          .from('cuestionario_evaluaciones')
          .insert({
            'organizacion_miembro_id': membresia['id'],
            'organizacion_id': membresia['organizacion_id'],
            'version_id': _versionId,
            'estado': 'en_progreso',
          })
          .select('id')
          .single();

      _evaluacionId = inserted['id'] as String;
    }();

    _creacionEvaluacionEnCurso = future;
    try {
      await future;
    } finally {
      _creacionEvaluacionEnCurso = null;
    }
  }

  bool _tieneRespuesta(Map<String, dynamic> pregunta) {
    final id = pregunta['id'] as String;
    final tipo = pregunta['tipo'] as String;
    if (tipo == 'texto' || tipo == 'escala') {
      return (_respuestasTexto[id] ?? '').trim().isNotEmpty;
    }
    return (_opcionesSeleccionadas[id]?.isNotEmpty ?? false);
  }

  bool _todasObligatoriasRespondidas() {
    for (final pregunta in _preguntas) {
      if (pregunta['obligatoria'] == true && !_tieneRespuesta(pregunta)) {
        return false;
      }
    }
    return true;
  }

  void _seleccionarOpcion(Map<String, dynamic> pregunta, String opcionId) {
    final preguntaId = pregunta['id'] as String;
    final tipo = pregunta['tipo'] as String;
    setState(() {
      _errorAccion = null;
      final seleccionadas = _opcionesSeleccionadas.putIfAbsent(
        preguntaId,
        () => <String>{},
      );
      if (tipo == 'seleccion_unica') {
        if (seleccionadas.contains(opcionId)) {
          seleccionadas.clear();
        } else {
          seleccionadas
            ..clear()
            ..add(opcionId);
        }
      } else {
        if (seleccionadas.contains(opcionId)) {
          seleccionadas.remove(opcionId);
        } else {
          seleccionadas.add(opcionId);
        }
      }
    });
    _programarGuardado(pregunta);
  }

  Future<void> _siguientePregunta() async {
    if (_guardando || _preguntas.isEmpty) return;

    final pregunta = _preguntas[_currentPage];
    if (pregunta['obligatoria'] == true && !_tieneRespuesta(pregunta)) {
      _mostrarMensaje('Responde esta pregunta para continuar.');
      return;
    }

    setState(() {
      _guardando = true;
      _errorAccion = null;
    });

    try {
      // Espera cualquier autoguardado pendiente y confirma el estado más reciente
      // de esta pregunta antes de avanzar o finalizar.
      final teniaGuardadoPendiente = _preguntasPendientesGuardar.containsKey(
        pregunta['id'] as String,
      );
      await _vaciarGuardadosPendientes();
      if (!teniaGuardadoPendiente) {
        await _encolarGuardado(pregunta);
      }

      if (!mounted) return;

      if (_currentPage < _totalPreguntas - 1) {
        await _pageController.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic,
        );
      } else {
        await _finalizarEvaluacion();
      }
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (await _comprobarSiYaFinalizo()) return;
      _mostrarMensaje('No se pudo guardar la respuesta: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      if (await _comprobarSiYaFinalizo()) return;
      _mostrarMensaje('No se pudo continuar: ${_mensajeError(e)}');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _guardarRespuestaPregunta(Map<String, dynamic> pregunta) async {
    if (_evaluacionFinalizada) return;
    final preguntaId = pregunta['id'] as String;
    final tipo = pregunta['tipo'] as String;

    // La RPC reemplaza todas las respuestas de esta pregunta en una sola
    // operación. Enviar [] también elimina selecciones que el usuario quitó.
    final opcionIds =
        (tipo == 'seleccion_unica' || tipo == 'seleccion_multiple')
        ? (_opcionesSeleccionadas[preguntaId] ?? <String>{}).toList()
        : <String>[];

    final respuestaTexto = (tipo == 'texto' || tipo == 'escala')
        ? (_respuestasTexto[preguntaId] ?? '').trim()
        : null;

    await _supabase.rpc(
      'coral_guardar_respuesta_cuestionario',
      params: {
        'p_evaluacion_id': _evaluacionId,
        'p_pregunta_id': preguntaId,
        'p_opcion_ids': opcionIds,
        'p_respuesta_texto': respuestaTexto,
      },
    );
  }

  Future<void> _finalizarEvaluacion() async {
    if (!_todasObligatoriasRespondidas()) {
      final indice = _preguntas.indexWhere(
        (p) => p['obligatoria'] == true && !_tieneRespuesta(p),
      );
      if (indice >= 0) {
        await _pageController.animateToPage(
          indice,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic,
        );
      }
      throw Exception('Aún hay preguntas obligatorias sin responder.');
    }

    // El backend vuelve a validar las obligatorias y cambia el estado dentro
    // de la misma operación protegida; no actualizar la tabla directamente.
    await _supabase.rpc(
      'coral_finalizar_evaluacion_cuestionario',
      params: {'p_evaluacion_id': _evaluacionId},
    );
    _evaluacionFinalizada = true;
    _temporizadorTexto?.cancel();
    _preguntasPendientesGuardar.clear();

    final keyProgreso = _claveProgreso;
    if (keyProgreso != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(keyProgreso);
      } catch (_) {
        // No afecta el estado final de la evaluación en Supabase.
      }
    }

    if (!mounted) return;

    // La política RLS cuestionario_resultados_lectura permite leer únicamente
    // resultados de la evaluación propia o de una organización administrada.
    try {
      final resultadosRaw = await _supabase
          .from('cuestionario_resultados')
          .select('afinidad_codigo, puntuacion, nivel_confianza, explicacion')
          .eq('evaluacion_id', _evaluacionId!)
          .order('puntuacion', ascending: false);

      _resultados = List<Map<String, dynamic>>.from(resultadosRaw);
      _resultadosDisponibles = _resultados.isNotEmpty;
    } catch (_) {
      // La evaluación ya fue finalizada. Si la lectura falla, no se presenta
      // como si el guardado hubiera fallado ni se intenta finalizar otra vez.
      _resultadosDisponibles = false;
    }

    if (!mounted) return;
    context.go('/home');
  }

  Future<bool> _comprobarSiYaFinalizo() async {
    final evaluacionId = _evaluacionId;
    if (evaluacionId == null) return false;
    try {
      final evaluacion = await _supabase
          .from('cuestionario_evaluaciones')
          .select('estado')
          .eq('id', evaluacionId)
          .maybeSingle();
      if (evaluacion?['estado'] != 'completada') return false;
      _evaluacionFinalizada = true;
      _temporizadorTexto?.cancel();
      _preguntasPendientesGuardar.clear();
      if (mounted) context.go('/home');
      return true;
    } catch (_) {
      return false;
    }
  }

  String _mensajeError(Object error) {
    if (error is PostgrestException) {
      return '${error.message} (código ${error.code ?? 'sin código'})';
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  void _mostrarMensaje(String mensaje) {
    if (!mounted) return;
    setState(() => _errorAccion = mensaje);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
      ),
    );
  }

  void _preguntaAnterior() {
    if (_currentPage > 0 && !_guardando) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  IconData _iconoBloque(String bloque) {
    switch (bloque) {
      case 'disponibilidad':
        return Icons.schedule_rounded;
      case 'habilidades':
        return Icons.workspace_premium_rounded;
      case 'temperamento':
        return Icons.groups_rounded;
      case 'compromiso':
        return Icons.flag_rounded;
      default:
        return Icons.assignment_rounded;
    }
  }

  String _nombreBloque(String bloque) {
    final area = _nombresAfinidad[bloque];
    if (area != null) return area;
    if (bloque == 'general') return 'Disponibilidad y preguntas generales';
    switch (bloque) {
      case 'disponibilidad':
        return 'DISPONIBILIDAD';
      case 'habilidades':
        return 'DONES';
      case 'temperamento':
        return 'TEMPERAMENTO';
      case 'compromiso':
        return 'MADUREZ';
      default:
        return bloque.toUpperCase();
    }
  }

  Widget _construirOpcion(
    Map<String, dynamic> pregunta,
    Map<String, dynamic> opcion,
  ) {
    final preguntaId = pregunta['id'] as String;
    final opcionId = opcion['id'] as String;
    final seleccionada =
        _opcionesSeleccionadas[preguntaId]?.contains(opcionId) ?? false;
    final colorPrimario = Theme.of(context).colorScheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: seleccionada
            ? colorPrimario.withValues(alpha: 0.07)
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: seleccionada ? colorPrimario : const Color(0xFFE6EAF1),
          width: seleccionada ? 1.7 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _guardando
              ? null
              : () => _seleccionarOpcion(pregunta, opcionId),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Icon(
                  seleccionada
                      ? (pregunta['tipo'] == 'seleccion_unica'
                            ? Icons.radio_button_checked
                            : Icons.check_box_rounded)
                      : (pregunta['tipo'] == 'seleccion_unica'
                            ? Icons.radio_button_unchecked
                            : Icons.check_box_outline_blank_rounded),
                  color: seleccionada ? colorPrimario : const Color(0xFFB9C2D0),
                  size: 23,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    opcion['texto'] as String? ?? '',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: seleccionada
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: _textoPrincipal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirCampoTexto(Map<String, dynamic> pregunta) {
    final id = pregunta['id'] as String;
    final tipo = pregunta['tipo'] as String;
    final configuracion = Map<String, dynamic>.from(
      pregunta['configuracion'] as Map? ?? {},
    );
    final min = (configuracion['min'] as num?)?.toDouble() ?? 1;
    final max = (configuracion['max'] as num?)?.toDouble() ?? 5;

    if (tipo == 'escala') {
      final actual = double.tryParse(_respuestasTexto[id] ?? '') ?? min;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            actual == actual.roundToDouble()
                ? actual.toInt().toString()
                : actual.toString(),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
          Slider(
            min: min,
            max: max > min ? max : min + 1,
            divisions: ((max > min ? max : min + 1) - min).round(),
            value: actual.clamp(min, max > min ? max : min + 1),
            label: actual.toString(),
            onChanged: _guardando
                ? null
                : (value) {
                    setState(() {
                      _respuestasTexto[id] = value == value.roundToDouble()
                          ? value.toInt().toString()
                          : value.toString();
                      _errorAccion = null;
                    });
                    _programarGuardado(pregunta);
                  },
          ),
        ],
      );
    }

    return TextFormField(
      initialValue: _respuestasTexto[id] ?? '',
      minLines: 3,
      maxLines: 5,
      enabled: !_guardando,
      onChanged: (value) {
        setState(() {
          _respuestasTexto[id] = value;
          _errorAccion = null;
        });
        _programarGuardado(pregunta);
      },
      decoration: InputDecoration(
        hintText: 'Escribe tu respuesta...',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE6EAF1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE6EAF1)),
        ),
      ),
    );
  }

  Widget _construirPregunta(int index) {
    final pregunta = _preguntas[index];
    final bloque = pregunta['bloque'] as String? ?? '';
    final tipo = pregunta['tipo'] as String? ?? 'seleccion_unica';
    final opciones = pregunta['opciones'] as List<Map<String, dynamic>>;
    final preguntaId = pregunta['id'] as String;
    final seleccionadas = _opcionesSeleccionadas[preguntaId]?.length ?? 0;
    final colorPrimario = Theme.of(context).colorScheme.primary;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colorPrimario.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    _iconoBloque(bloque),
                    color: colorPrimario,
                    size: 31,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'PREGUNTA ${index + 1} DE $_totalPreguntas',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colorPrimario,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _nombreBloque(bloque),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _textoSecundario,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                pregunta['texto'] as String? ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _textoPrincipal,
                  fontSize: 23,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 25),
              if (tipo == 'seleccion_unica' ||
                  tipo == 'seleccion_multiple') ...[
                Row(
                  children: [
                    const Text(
                      'Selecciona tu respuesta',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF34415A),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      tipo == 'seleccion_unica'
                          ? (seleccionadas > 0
                                ? '1 seleccionada'
                                : '0 seleccionadas')
                          : '$seleccionadas seleccionadas',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colorPrimario,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                ...opciones.map((opcion) => _construirOpcion(pregunta, opcion)),
                if (tipo == 'seleccion_multiple')
                  _nota('Puedes seleccionar varias opciones.'),
              ] else if (tipo == 'texto' || tipo == 'escala') ...[
                _construirCampoTexto(pregunta),
              ] else ...[
                _nota('Tipo de pregunta no reconocido: $tipo'),
              ],
              const SizedBox(height: 25),
              if (_errorAccion != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEEEE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE7A5A5)),
                  ),
                  child: Text(
                    _errorAccion!,
                    style: const TextStyle(color: Color(0xFF9B2226)),
                  ),
                ),
              ],
              FilledButton(
                onPressed: _guardando ? null : _siguientePregunta,
                style: FilledButton.styleFrom(
                  backgroundColor: colorPrimario,
                  disabledBackgroundColor: const Color(0xFFD7DCE5),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 55),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  elevation: 0,
                ),
                child: _guardando
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            index == _totalPreguntas - 1
                                ? 'Enviar cuestionario'
                                : 'Continuar',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 9),
                          const Icon(Icons.arrow_forward_rounded, size: 19),
                        ],
                      ),
              ),
              if (index > 0) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: _guardando ? null : _preguntaAnterior,
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: const Text('Volver a la pregunta anterior'),
                  style: TextButton.styleFrom(
                    foregroundColor: _textoSecundario,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _nota(String texto) {
    final colorPrimario = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF3FB),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 19, color: colorPrimario),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(color: _textoSecundario, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirSelectorOrganizacion() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.apartment_rounded, size: 48),
              const SizedBox(height: 18),
              const Text(
                'Selecciona la organización',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF17233C),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tu cuenta tiene más de una membresía activa. '
                'Elige dónde realizar esta evaluación.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF7B879B), height: 1.4),
              ),
              const SizedBox(height: 22),
              ..._membresias.map((membresia) {
                final orgId = membresia['organizacion_id'].toString();
                final organizacion = membresia['organizaciones'];
                final nombreOrganizacion = organizacion is Map
                    ? organizacion['nombre']?.toString()
                    : null;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton(
                    onPressed: _cargando || _guardando
                        ? null
                        : () => _elegirMembresia(membresia),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      alignment: Alignment.centerLeft,
                    ),
                    child: Text(
                      nombreOrganizacion == null || nombreOrganizacion.isEmpty
                          ? 'Organización $orgId'
                          : nombreOrganizacion,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirEstadoError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 16),
              const Text(
                'No se pudo cargar el cuestionario',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(_error ?? 'Error desconocido', textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _inicializar,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _nombreAfinidad(String codigo) {
    final personalizado = _nombresAfinidad[codigo];
    if (personalizado != null) return personalizado;
    switch (codigo) {
      case 'ALB':
        return 'Dirección del coral';
      case 'EVA':
        return 'Evangelismo';
      case 'LOG':
        return 'Logística';
      case 'ENS':
        return 'Cultos familiares';
      case 'ADM':
        return 'Multimedia';
      default:
        return 'Afinidad $codigo';
    }
  }

  Widget _construirResultados() {
    final colorPrimario = Theme.of(context).colorScheme.primary;

    if (!_resultadosDisponibles) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.green, size: 58),
              SizedBox(height: 16),
              Text(
                'Evaluación enviada',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF17233C),
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Tus respuestas quedaron registradas, pero no fue posible '
                'cargar los resultados en este momento. Puedes volver a '
                'consultarlos más tarde.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF7B879B), height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(22, 28, 22, 32),
        children: [
          const Icon(Icons.check_circle_rounded, color: Colors.green, size: 58),
          const SizedBox(height: 14),
          const Text(
            'Evaluación completada',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: Color(0xFF17233C),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Estos son tus resultados de afinidad. Los porcentajes '
            'representan la puntuación obtenida en cada perfil.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF7B879B), height: 1.45),
          ),
          const SizedBox(height: 26),
          ..._resultados.map((resultado) {
            final codigo = resultado['afinidad_codigo'] as String? ?? '';
            final puntuacion =
                (resultado['puntuacion'] as num?)?.toDouble() ?? 0;
            final confianza = resultado['nivel_confianza'] as String?;
            final explicacion = resultado['explicacion'] as String?;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE6EAF1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _nombreAfinidad(codigo),
                          style: const TextStyle(
                            color: Color(0xFF17233C),
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${puntuacion.toStringAsFixed(1)}%',
                        style: TextStyle(
                          color: colorPrimario,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: LinearProgressIndicator(
                      value: (puntuacion / 100).clamp(0.0, 1.0).toDouble(),
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE9EDF4),
                      color: colorPrimario,
                    ),
                  ),
                  if (confianza != null && confianza.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Confianza: $confianza',
                      style: const TextStyle(
                        color: Color(0xFF7B879B),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (explicacion != null && explicacion.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      explicacion,
                      style: const TextStyle(
                        color: Color(0xFF7B879B),
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          const Text(
            'Los perfiles pueden tener puntuaciones similares. '
            'Interprétalos como afinidades y no como etiquetas excluyentes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF7B879B),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorPrimario = Theme.of(context).colorScheme.primary;
    final progreso = _totalPreguntas == 0
        ? 0.0
        : (_currentPage + 1) / _totalPreguntas;

    return Scaffold(
      backgroundColor: _fondo,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 22,
        title: Row(
          children: [
            Container(
              width: 37,
              height: 37,
              decoration: BoxDecoration(
                color: colorPrimario,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: Colors.white,
                size: 21,
              ),
            ),
            const SizedBox(width: 11),
            const Text(
              'Coral',
              style: TextStyle(
                color: Color(0xFF17233C),
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const Spacer(),
            if (!_cargando && _error == null && _preguntas.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _fondo,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_currentPage + 1} / $_totalPreguntas',
                  style: TextStyle(
                    color: colorPrimario,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error == 'completed'
          ? _construirResultados()
          : _error != null
          ? _construirEstadoError()
          : _membresiaElegida == null
          ? _construirSelectorOrganizacion()
          : _preguntas.isEmpty
          ? _construirEstadoError()
          : Column(
              children: [
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Descubriendo tu propósito',
                            style: TextStyle(
                              color: _textoPrincipal,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${(progreso * 100).round()}%',
                            style: TextStyle(
                              color: colorPrimario,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          value: progreso,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFE9EDF4),
                          color: colorPrimario,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _totalPreguntas,
                    onPageChanged: (page) {
                      setState(() => _currentPage = page);
                      _guardarPaginaLocal(page);
                    },
                    itemBuilder: (context, index) => _construirPregunta(index),
                  ),
                ),
              ],
            ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _temporizadorTexto?.cancel();
    _pageController.dispose();
    super.dispose();
  }
}
