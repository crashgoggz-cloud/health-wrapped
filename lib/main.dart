import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'screens/home_screen.dart';

Future<void> _cleanupTempShareCards() async {
  try {
    final dir = await getTemporaryDirectory();
    await for (final entity in dir.list()) {
      if (entity is File) {
        final name = entity.path.split('/').last;
        if (name.startsWith('health_wrapped_') || name.startsWith('hc_temp_')) {
          await entity.delete();
        }
      }
    }
  } catch (_) {
    // Non-critical cache cleanup
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF090910),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  _cleanupTempShareCards();
  runApp(const HealthWrappedApp());
}

class HealthWrappedApp extends StatelessWidget {
  const HealthWrappedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Health Wrapped',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF090910),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFC8FF00),
          secondary: Color(0xFF00F5D4),
          surface: Color(0xFF10111A),
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
