import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'screens/slot_selection_screen.dart';

void main() {
  runApp(
    // ProviderScope is required at the root — it initializes the Riverpod
    // dependency injection container for the entire app.
    const ProviderScope(child: FamCareApp()),
  );
}

class FamCareApp extends StatelessWidget {
  const FamCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FamCARE Scheduler',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5), // Premium Indigo
          primary: const Color(0xFF4F46E5),
          secondary: const Color(0xFF0D9488), // Aesthetic Teal
          surface: const Color(0xFFF8FAFC), // Modern Slate 50
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFF1F5F9)), // slate-100
          ),
          color: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 1,
          iconTheme: IconThemeData(color: Color(0xFF0F172A)), // slate-900
          titleTextStyle: TextStyle(
            color: Color(0xFF0F172A),
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        textTheme: const TextTheme(
          titleLarge: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
          ),
          bodyMedium: TextStyle(
            color: Color(0xFF334155), // slate-700
          ),
        ),
      ),
      home: const SlotSelectionScreen(),
    );
  }
}

