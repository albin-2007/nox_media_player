import 'package:flutter/material.dart';

class NetflixTheme {
  static const Color red = Color(0xFFE50914);
  static const Color black = Color(0xFF000000);
  static const Color surface = Color(0xFF141414);

  static ThemeData get darkTheme => ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: black,
        colorScheme: const ColorScheme.dark(
          primary: red,
          surface: surface,
        ),
      );
}

