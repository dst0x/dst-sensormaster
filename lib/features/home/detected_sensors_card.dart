import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';

class DetectedSensorsCard extends StatelessWidget {
  final bool scanning;
  final String scanProgress;
  final bool hasScanned;
  final List<DetectedSensor> detected;
  final VoidCallback onRescan;
  final VoidCallback onCancelScan;
  final void Function(DetectedSensor) onRead;
  final String? scanModeLabel;

  const DetectedSensorsCard({
    super.key,
    required this.scanning,
    required this.scanProgress,
    required this.hasScanned,
    required this.detected,
    required this.onRescan,
    required this.onCancelScan,
    required this.onRead,
    this.scanModeLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.radar_outlined,
                  size: 18,
                  color: context.palette.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    detected.isEmpty
                        ? 'Sensor terdeteksi'
                        : 'Sensor terdeteksi (${detected.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: context.palette.ink,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: scanning ? onCancelScan : onRescan,
                  icon: Icon(
                    scanning ? Icons.stop_outlined : Icons.refresh_outlined,
                    size: 16,
                  ),
                  label: Text(scanning ? 'Berhenti' : 'Scan ulang'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.palette.accent,
                    side: BorderSide(color: context.palette.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ),
            if (scanModeLabel != null) ...[
              const SizedBox(height: 2),
              Text(
                scanModeLabel!,
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
            ],
            const SizedBox(height: 8),
            if (scanning) ...[
              LinearProgressIndicator(
                color: context.palette.accent,
                backgroundColor: context.palette.indicator,
              ),
              const SizedBox(height: 6),
              Text(
                scanProgress.isEmpty ? 'Memindai otomatis…' : scanProgress,
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
              // Temuan yang sudah terverifikasi langsung tampil saat
              // itu juga, tidak menunggu scan selesai/Berhenti.
              if (detected.isNotEmpty) const SizedBox(height: 4),
            ],
            if (detected.isEmpty && !scanning)
              Text(
                hasScanned
                    ? 'Belum ada sensor terdeteksi. Periksa kabel A/B dan '
                          'power, lalu Scan ulang.'
                    : 'Memindai otomatis saat perangkat terhubung…',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              )
            else
              ...detected.map((sensor) => _detectedTile(context, sensor)),
          ],
        ),
      ),
    );
  }

  Widget _detectedTile(BuildContext context, DetectedSensor sensor) {
    final profile = sensor.profile;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        Icons.sensors_outlined,
        size: 20,
        color: context.palette.accent,
      ),
      title: Text(
        profile?.displayName ?? 'Perangkat Modbus (profil belum cocok)',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Slave ${sensor.slaveId} · ${sensor.settings.label}'
        '${profile != null ? ' · ${profile.category}' : ''}'
        '${sensor.identity == IdentityStatus.terkonfirmasi ? '\nTerkonfirmasi sidik jari profil ini' : ''}'
        '${sensor.identity == IdentityStatus.belumTentu ? '\nMenjawab — belum tentu profil ini' : ''}'
        // Diagnostik perangkat belum cocok harus terlihat di
        // kartu, bukan hanya di log: kandidat+skor dan register
        // mentah adalah bukti untuk memperbaiki pencocokan.
        '${profile == null ? '\n${sensor.diagnosticText.split('\n').skip(1).join('\n')}' : ''}'
        '${profile == null && sensor.candidates.isEmpty && sensor.rawRegisters.isEmpty ? 'Diagnostik belum terbaca — scan ulang, lalu salin log SCAN.' : ''}',
        style: TextStyle(fontSize: 12, color: context.palette.muted),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (profile == null)
            IconButton(
              tooltip: 'Salin diagnostik',
              icon: const Icon(Icons.copy_outlined, size: 18),
              onPressed: () =>
                  Clipboard.setData(ClipboardData(text: sensor.diagnosticText)),
            ),
          FilledButton(
            onPressed: () => onRead(sensor),
            child: const Text('Baca'),
          ),
        ],
      ),
    );
  }
}
