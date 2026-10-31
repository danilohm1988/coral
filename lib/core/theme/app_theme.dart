import 'package:flutter/material.dart';

class AppTheme {
  // El azul característico de los botones en tus diseños
  static const Color primaryBlue = Color(0xFF246BFD);
  static const Color backgroundColor = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textLight = Color(0xFF9E9E9E);

  static ThemeData getTheme() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: backgroundColor,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryBlue,
        primary: primaryBlue,
      ),
      fontFamily: 'Segoe UI', // Cambia esto si descargas una fuente en assets
    );
  }
}
