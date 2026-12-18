import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

/// Akar aplikasi Sensor Modbus Mertani.
class SensorModbusApp extends StatelessWidget {
  /// Buat aplikasi.
  const SensorModbusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sensor Modbus Mertani',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const HomePage(),
    );
  }
}
