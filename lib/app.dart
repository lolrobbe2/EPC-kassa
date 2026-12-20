import 'package:flutter/material.dart';

import 'repositories/app_repositories.dart';
import 'screens/home_screen.dart';
import 'screens/shared_event_import_screen.dart';
import 'screens/seller_mode_entry_screen.dart';
import 'utils/shared_event_bundle.dart';

class EpcQrCodeApp extends StatelessWidget {
  const EpcQrCodeApp({
    required this.repositories,
    this.sharedBundle,
    this.sharedImportError,
    this.sellerMode = false,
    super.key,
  });

  final AppRepositories repositories;
  final SharedEventBundle? sharedBundle;
  final String? sharedImportError;
  final bool sellerMode;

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
      // Always start at '/', including when the QR carries a share token in
      // the hash query. The token is parsed in main() before runApp().
      initialRoute: '/',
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
      home: sellerMode
          ? SellerModeEntryScreen(
              repositories: repositories,
              bundle: sharedBundle,
              errorMessage: sharedImportError,
            )
          : sharedBundle != null || sharedImportError != null
              ? SharedEventImportScreen(
                  repositories: repositories,
                  bundle: sharedBundle,
                  errorMessage: sharedImportError,
                )
              : HomeScreen(repositories: repositories),
    );
  }
}
