import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ExpenditureTrackerApp());
}

class ExpenditureTrackerApp extends StatelessWidget {
  const ExpenditureTrackerApp({super.key});

  static const _green = Color(0xFF006130);
  static const _background = Color(0xFFF6FBF2);

  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _green,
          brightness: Brightness.light,
        ).copyWith(
          primary: _green,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFF107C41),
          secondary: const Color(0xFF43664B),
          secondaryContainer: const Color(0xFFC2EAC7),
          tertiary: const Color(0xFF982E0D),
          tertiaryContainer: const Color(0xFFFFEDE8),
          surface: _background,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xFFF0F5ED),
          surfaceContainer: const Color(0xFFEAEFE7),
          surfaceContainerHigh: const Color(0xFFE5EAE1),
          onSurface: const Color(0xFF181D18),
          onSurfaceVariant: const Color(0xFF3F4940),
          outline: const Color(0xFF6F7A6F),
          outlineVariant: const Color(0xFFBECABD),
        );
    return MaterialApp(
      title: 'Expenditure Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _background,
        appBarTheme: const AppBarTheme(
          backgroundColor: _background,
          foregroundColor: Color(0xFF181D18),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      home: const DashboardScreen(),
    );
  }
}
