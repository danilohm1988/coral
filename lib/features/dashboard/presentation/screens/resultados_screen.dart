import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class ResultadosScreen extends StatelessWidget {
  final String perfil;

  const ResultadosScreen({super.key, required this.perfil});

  String get _descripcion {
    switch (perfil.toLowerCase()) {
      case 'alabanza y adoración':
        return 'Tienes interés en expresar tu fe a través de la música y la adoración. Puedes desarrollar tus talentos y ayudar a otros a conectar con Dios.';
      case 'artes y teatro':
        return 'Te interesan las formas creativas de comunicar mensajes. El teatro, las expresiones artísticas y la creatividad pueden ser espacios para servir.';
      case 'enseñanza y liderazgo':
        return 'Muestras interés en compartir conocimientos, acompañar a otros y desarrollar capacidades de liderazgo dentro de tu comunidad.';
      case 'misiones y evangelismo':
        return 'Te interesa compartir tu fe y acercarte a otras personas. Puedes desarrollar habilidades para servir y comunicar el mensaje cristiano.';
      case 'logística y servicio':
        return 'Tienes interés en organizar, colaborar y ayudar a que las actividades funcionen. Tu disposición para servir puede aportar mucho a la comunidad.';
      default:
        return 'Este es un punto de partida para descubrir tus talentos, conocer nuevas áreas de servicio y crecer junto a tu comunidad.';
    }
  }

  IconData get _icono {
    switch (perfil.toLowerCase()) {
      case 'alabanza y adoración':
        return Icons.music_note_rounded;
      case 'artes y teatro':
        return Icons.theater_comedy_rounded;
      case 'enseñanza y liderazgo':
        return Icons.menu_book_rounded;
      case 'misiones y evangelismo':
        return Icons.public_rounded;
      case 'logística y servicio':
        return Icons.volunteer_activism_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorPrimario = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colorPrimario,
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Coral',
              style: TextStyle(
                color: Color(0xFF17233C),
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 20),
                      Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F7EF),
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: const Icon(
                          Icons.celebration_rounded,
                          color: Color(0xFF21965B),
                          size: 43,
                        ),
                      ),
                      const SizedBox(height: 25),
                      const Text(
                        '¡Has completado el cuestionario!',
                        style: TextStyle(
                          color: Color(0xFF17233C),
                          fontSize: 25,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Este resultado es una orientación inicial para ayudarte a explorar tus talentos y áreas de servicio.',
                        style: TextStyle(
                          color: Color(0xFF7B879B),
                          fontSize: 14,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Container(
                        padding: const EdgeInsets.all(25),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              colorPrimario,
                              colorPrimario.withValues(alpha: 0.82),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: colorPrimario.withValues(alpha: 0.18),
                              blurRadius: 25,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 65,
                              height: 65,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.17),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Icon(
                                _icono,
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'TU ÁREA DE INTERÉS',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.8,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              perfil,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Container(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              _descripcion,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                height: 1.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        padding: const EdgeInsets.all(19),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(color: const Color(0xFFE9EDF4)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.lightbulb_outline_rounded,
                              color: Color(0xFFE6A23C),
                              size: 25,
                            ),
                            SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Un comienzo, no una etiqueta',
                                    style: TextStyle(
                                      color: Color(0xFF17233C),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Tus talentos pueden crecer con el tiempo. Conversa con tus líderes y descubre cómo desarrollar tus capacidades.',
                                    style: TextStyle(
                                      color: Color(0xFF7B879B),
                                      fontSize: 13,
                                      height: 1.55,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      FilledButton.icon(
                        onPressed: () => context.go('/home'),
                        icon: const Icon(Icons.home_rounded),
                        label: const Text('Ir al inicio'),
                        style: FilledButton.styleFrom(
                          backgroundColor: colorPrimario,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 55),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          elevation: 0,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/cuestionario'),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Volver a realizar el cuestionario'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colorPrimario,
                          side: BorderSide(
                            color: colorPrimario.withValues(alpha: 0.35),
                          ),
                          minimumSize: const Size(double.infinity, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 25),
                      const Text(
                        'CORAL · CRECIENDO Y SIRVIENDO JUNTOS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF9AA4B5),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
