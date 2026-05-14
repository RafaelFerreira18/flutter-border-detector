import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const DetectorDeBordasApp());
}

class DetectorDeBordasApp extends StatelessWidget {
  const DetectorDeBordasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Detector de Bordas',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1F6FEB),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0D1117),
      ),
      home: const HomeScreen(),
    );
  }
}
