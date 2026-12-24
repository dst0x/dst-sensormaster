import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

// Tab Auto-Scan: scan semua sensor, tidak terpaku profil
// terpilih (Dani 24 Des 2026). Scan profil terpilih ada di
// Baca Sensor, di kartu Sensor terdeteksi.
class ScanPage extends StatelessWidget {
  final String? simulationNote;
  final bool scanning;
  final String scanProgress;
  final List<String> scanMessages;
  final VoidCallback onStartScan;
  final VoidCallback onCancelScan;
  final Widget connectionCard;

  const ScanPage({
    super.key,
    required this.simulationNote,
    required this.scanning,
    required this.scanProgress,
    required this.scanMessages,
    required this.onStartScan,
    required this.onCancelScan,
    required this.connectionCard,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 110),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-scan semua sensor',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Memindai semua sensor di bus: kombinasi baud '
                  'rate, parity, stop bit, dan slave ID 1-255, lalu '
                  'mencocokkan ke semua profil'
                  '${simulationNote ?? ''}. Tidak terpaku profil '
                  'terpilih; untuk mencari satu profil tertentu '
                  'pakai Scan ulang di Baca Sensor.',
                  style: TextStyle(fontSize: 13, color: context.palette.muted),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: scanning ? null : onStartScan,
                      icon: const Icon(Icons.radar_outlined, size: 18),
                      label: Text(scanning ? 'Memindai…' : 'Mulai scan'),
                    ),
                    if (scanning) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: onCancelScan,
                        icon: const Icon(Icons.stop_outlined, size: 18),
                        label: const Text('Berhenti'),
                      ),
                    ],
                  ],
                ),
                if (scanProgress.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    color: context.palette.accent,
                    backgroundColor: context.palette.indicator,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    scanProgress,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ...scanMessages.map(
                  (message) => _scanMessageTile(context, message),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 11),
        connectionCard,
      ],
    );
  }

  Widget _scanMessageTile(BuildContext context, String message) {
    final found = message.startsWith('Ditemukan');
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        found ? Icons.check_circle_outline : Icons.info_outline,
        size: 18,
        color: found ? context.palette.accent : context.palette.muted,
      ),
      title: Text(message, style: const TextStyle(fontSize: 13)),
    );
  }
}
