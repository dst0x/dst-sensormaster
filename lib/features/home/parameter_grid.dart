import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Nilai parameter yang sudah dikonversi dari register, lengkap dengan
// satuan. Hex mentahnya ada di kartu debug, bukan di sini.
class ParameterGrid extends StatelessWidget {
  final SensorProfile profile;
  final Map<String, double> readings;

  const ParameterGrid({
    super.key,
    required this.profile,
    required this.readings,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 900
            ? 4
            : constraints.maxWidth > 560
            ? 3
            : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: 1.9,
          children: profile.parameters.map(_parameterCard).toList(),
        );
      },
    );
  }

  Widget _parameterCard(SensorParameter parameter) {
    final reading = readings[parameter.name];
    final registerHex = parameter.address
        .toRadixString(16)
        .padLeft(4, '0')
        .toUpperCase();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              parameter.name,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  reading == null
                      ? '—'
                      : reading.toStringAsFixed(parameter.decimals),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  parameter.unit,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Text(
              'Register 0x$registerHex · ${parameter.type.label}'
              '${parameter.scale != 1 ? ' · skala ${parameter.scale}' : ''}',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
