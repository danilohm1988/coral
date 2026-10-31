import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CuestionarioScreen extends StatefulWidget {
  const CuestionarioScreen({super.key});

  @override
  State<CuestionarioScreen> createState() => _CuestionarioScreenState();
}

class _CuestionarioScreenState extends State<CuestionarioScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  final int _totalPreguntas = 6;

  // Ahora guardamos una lista de respuestas por cada página (del índice 0 al 5)
  final Map<int, List<String>> _respuestasSeleccionadas = {
    0: [],
    1: [],
    2: [],
    3: [],
    4: [],
    5: [],
  };

  String _calcularPerfil() {
    List<String> todasLasRespuestas = [];

    // Solución: Usamos un ciclo 'for' normal como sugiere Flutter
    for (var lista in _respuestasSeleccionadas.values) {
      todasLasRespuestas.addAll(lista);
    }

    String textoCompleto = todasLasRespuestas.join(" ").toLowerCase();

    if (textoCompleto.contains("cantar") ||
        textoCompleto.contains("instrumentos") ||
        textoCompleto.contains("música")) {
      return "Alabanza y Adoración";
    } else if (textoCompleto.contains("actuar") ||
        textoCompleto.contains("teatro") ||
        textoCompleto.contains("dramas")) {
      return "Artes y Teatro";
    } else if (textoCompleto.contains("predicar") ||
        textoCompleto.contains("dirigir") ||
        textoCompleto.contains("líder")) {
      return "Enseñanza y Liderazgo";
    } else if (textoCompleto.contains("evangelizar") ||
        textoCompleto.contains("misiones")) {
      return "Misiones y Evangelismo";
    } else if (textoCompleto.contains("logística") ||
        textoCompleto.contains("orden")) {
      return "Logística y Servicio";
    } else {
      return "Apoyo General";
    }
  }

  void _siguientePregunta() async {
    if (_currentPage < _totalPreguntas - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      String perfilFinal = _calcularPerfil();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Guardando tu llamado en la base de datos...'),
        ),
      );

      try {
        final userId = Supabase.instance.client.auth.currentUser!.id;

        await Supabase.instance.client
            .from('usuarios')
            .update({'vocacion': perfilFinal})
            .eq('id', userId);

        if (!mounted) return;
        context.go('/resultados/$perfilFinal');
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al guardar: $e')));
      }
    }
  }

  Widget _buildBloque(
    int pageIndex,
    String bloque,
    String pregunta,
    List<String> opciones,
  ) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            bloque,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            pregunta,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 40),
          ...opciones.map((opcion) {
            // Verificamos si esta opción ya fue seleccionada por el usuario
            bool isSelected = _respuestasSeleccionadas[pageIndex]!.contains(
              opcion,
            );

            return Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  // Cambiamos el color de fondo y texto si está seleccionada
                  backgroundColor: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white,
                  foregroundColor: isSelected ? Colors.white : Colors.black87,
                  padding: const EdgeInsets.symmetric(
                    vertical: 18,
                    horizontal: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.grey.shade300,
                    ),
                  ),
                  elevation: 0,
                ),
                onPressed: () {
                  setState(() {
                    // Si ya estaba seleccionada, la quitamos. Si no, la agregamos.
                    if (isSelected) {
                      _respuestasSeleccionadas[pageIndex]!.remove(opcion);
                    } else {
                      _respuestasSeleccionadas[pageIndex]!.add(opcion);
                    }
                  });
                },
                child: Text(
                  opcion,
                  style: const TextStyle(fontSize: 15),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }),
          const SizedBox(height: 24),
          // Botón principal para avanzar. Se desactiva si no hay nada seleccionado.
          FilledButton(
            onPressed: _respuestasSeleccionadas[pageIndex]!.isEmpty
                ? null
                : _siguientePregunta,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: Text(
              _currentPage == _totalPreguntas - 1
                  ? 'Descubrir mi Ministerio'
                  : 'Siguiente',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Pregunta ${_currentPage + 1} de $_totalPreguntas'),
        elevation: 0,
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_currentPage + 1) / _totalPreguntas,
            backgroundColor: Colors.grey[200],
            color: Theme.of(context).colorScheme.primary,
            minHeight: 6,
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (int page) {
                setState(() {
                  _currentPage = page;
                });
              },
              children: [
                // Nota: Ahora pasamos el índice de la página (0 al 5) al inicio de cada bloque
                _buildBloque(
                  0,
                  'Bloque 1: Etapa Espiritual',
                  '¿Cómo describirías tu relación actual con Dios?',
                  [
                    'Acabo de llegar / Quiero conocerlo',
                    'Ya me bauticé y quiero crecer',
                    'Sirvo activamente en la iglesia',
                    'Soy líder o mentor de otros',
                  ],
                ),
                _buildBloque(
                  1,
                  'Bloque 2: Habilidades Actuales',
                  '¿Qué talentos o habilidades prácticas tienes ahora mismo?',
                  [
                    'Cantar o tocar instrumentos musicales',
                    'Actuar u organizar obras de teatro (Dramas)',
                    'Liderar cultos familiares o células',
                    'Buena logística y organización',
                  ],
                ),
                _buildBloque(
                  2,
                  'Bloque 3: Intereses de Aprendizaje',
                  '¿Qué es lo que más te gustaría aprender o hacer en el ministerio?',
                  [
                    'Música: Tocar un instrumento, cantar o dirigir el coro',
                    'Palabra: Predicar o dirigir el culto',
                    'Misiones: Evangelizar a otros en la calle',
                    'Espiritualidad: Hacer vigilias y ayunos',
                  ],
                ),
                _buildBloque(
                  3,
                  'Bloque 4: Temperamento',
                  '¿Cómo actúas en un grupo grande de jóvenes?',
                  [
                    'Soy extrovertido y animo a todos',
                    'Prefiero observar y escuchar',
                    'Me aseguro de que haya orden',
                    'Tomo el liderazgo naturalmente',
                  ],
                ),
                _buildBloque(
                  4,
                  'Bloque 5: Disponibilidad',
                  '¿Cuánto tiempo tienes para servir a la semana?',
                  [
                    '1 a 2 horas',
                    '3 a 5 horas',
                    'Fines de semana',
                    'Todo el tiempo posible',
                  ],
                ),
                _buildBloque(
                  5,
                  'Bloque 6: Compromiso',
                  '¿Estás dispuesto a liderar a otros en el futuro?',
                  [
                    'Sí, totalmente',
                    'Me da nervios, pero quiero aprender',
                    'Prefiero servir apoyando a otros',
                    'Aún no lo sé, soy nuevo',
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
