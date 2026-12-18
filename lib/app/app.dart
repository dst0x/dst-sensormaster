import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

class SensorModbusApp extends StatelessWidget {
  const SensorModbusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sensor Modbus Mertani',
      debugShowCheckedModeBanner: false,
      theme: sensorTheme(),
      home: const HomePage(),
    );
  }
}
