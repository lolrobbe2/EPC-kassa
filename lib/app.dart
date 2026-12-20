import 'package:flutter/material.dart';

import 'repositories/app_repositories.dart';
import 'screens/home_screen.dart';

class EpcQrCodeApp extends StatelessWidget {
  const EpcQrCodeApp({
    required this.repositories,
    super.key,
  });

  final AppRepositories repositories;

  @override
  Widget build(BuildContext context) {
    const Color forestGreen = Color(0xFF245B4B);
    const Color ink = Color(0xFF1E302B);
    const Color canvas = Color(0xFFF7F8F4);

    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: forestGreen,
      brightness: Brightness.light,
      surface: Colors.white,
    );

    return MaterialApp(
      title: 'EPC QR Code',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: canvas,
        appBarTheme: const AppBarTheme(
          backgroundColor: canvas,
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: ink,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFE7EBE5)),
          ),
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            color: ink,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
          titleMedium: TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          bodyMedium: TextStyle(
            color: Color(0xFF64716A),
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ),
      home: HomeScreen(repositories: repositories),
    );
  }
}
