import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/app/theme_settings.dart';
import 'package:sensor_modbus/features/home/home_page.dart';

class SensorModbusApp extends StatefulWidget {
  const SensorModbusApp({super.key});

  @override
  State<SensorModbusApp> createState() => _SensorModbusAppState();
}

class _SensorModbusAppState extends State<SensorModbusApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    ThemeSettings.load().then((mode) {
      if (mounted) setState(() => _themeMode = mode);
    });
  }

  void _changeTheme(ThemeMode mode) {
    setState(() => _themeMode = mode);
    ThemeSettings.save(mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sensor Modbus Mertani',
      debugShowCheckedModeBanner: false,
      theme: sensorTheme(Brightness.light),
      darkTheme: sensorTheme(Brightness.dark),
      themeMode: _themeMode,
      home: HomePage(themeMode: _themeMode, onThemeChanged: _changeTheme),
    );
  }
}
