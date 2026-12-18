import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';

class DetectedSensorsCard extends StatelessWidget {
  final bool scanning;
  final String scanProgress;
  final bool hasScanned;
  final List<DetectedSensor> detected;
  final VoidCallback onRescan;
  final void Function(DetectedSensor) onRead;

  const DetectedSensorsCard({
    super.key,
    required this.scanning,
    required this.scanProgress,
    required this.hasScanned,
    required this.detected,
    required this.onRescan,
    required this.onRead,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.radar_outlined,
                  size: 18,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sensor terdeteksi',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: scanning ? null : onRescan,
                  icon: const Icon(Icons.refresh_outlined, size: 16),
                  label: const Text('Scan ulang'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (scanning) ...[
              const LinearProgressIndicator(
                color: AppColors.accent,
                backgroundColor: AppColors.indicator,
              ),
              const SizedBox(height: 6),
              Text(
                scanProgress.isEmpty ? 'Memindai otomatis…' : scanProgress,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ] else if (detected.isEmpty)
              Text(
                hasScanned
                    ? 'Belum ada sensor terdeteksi. Periksa kabel A/B dan '
                          'power, lalu Scan ulang.'
                    : 'Memindai otomatis saat perangkat terhubung…',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              )
            else
              ...detected.map(_detectedTile),
          ],
        ),
      ),
    );
  }

  Widget _detectedTile(DetectedSensor sensor) {
    final profile = sensor.profile;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(
        Icons.sensors_outlined,
        size: 20,
        color: AppColors.accent,
      ),
      title: Text(
        profile?.name ?? 'Perangkat Modbus (profil belum cocok)',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Slave ${sensor.slaveId} · ${sensor.settings.label}'
        '${profile != null ? ' · ${profile.category}' : ''}',
        style: const TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      trailing: FilledButton(
        onPressed: () => onRead(sensor),
        child: const Text('Baca'),
      ),
    );
  }
}
