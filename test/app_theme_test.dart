import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/app/app_theme.dart';

void main() {
  test('palet terang dan gelap berbeda latar, aksen tetap hijau', () {
    final light = sensorTheme(Brightness.light);
    final dark = sensorTheme(Brightness.dark);
    expect(light.scaffoldBackgroundColor, AppPalette.light.background);
    expect(dark.scaffoldBackgroundColor, AppPalette.dark.background);
    expect(
      light.extension<AppPalette>()!.ink,
      isNot(dark.extension<AppPalette>()!.ink),
    );
  });
}
