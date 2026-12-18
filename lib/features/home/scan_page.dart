import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

// Layar scan manual. Scan yang sama juga jalan sendiri saat masuk
// layar Baca Sensor; halaman ini buat mengulang dengan sadar dan
// membaca hasil rincinya.
class ScanPage extends StatelessWidget {
  final String profileName;
  final String? simulationNote;
  final bool scanning;
  final String scanProgress;
  final List<String> scanMessages;
  final VoidCallback onStartScan;
  final Widget connectionCard;

  const ScanPage({
    super.key,
    required this.profileName,
    required this.simulationNote,
    required this.scanning,
    required this.scanProgress,
    required this.scanMessages,
    required this.onStartScan,
    required this.connectionCard,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Auto-scan sensor',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Memindai kombinasi baud rate, parity, stop bit, dan '
                  'slave ID 1-32 dengan profil $profileName'
                  '${simulationNote ?? ''}.',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: scanning ? null : onStartScan,
                  icon: const Icon(Icons.radar_outlined, size: 18),
                  label: Text(scanning ? 'Memindai…' : 'Mulai scan'),
                ),
                if (scanProgress.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    color: AppColors.accent,
                    backgroundColor: AppColors.indicator,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    scanProgress,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ...scanMessages.map(_scanMessageTile),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        connectionCard,
      ],
    );
  }

  Widget _scanMessageTile(String message) {
    final found = message.startsWith('Ditemukan');
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        found ? Icons.check_circle_outline : Icons.info_outline,
        size: 18,
        color: found ? AppColors.accent : AppColors.muted,
      ),
      title: Text(message, style: const TextStyle(fontSize: 13)),
    );
  }
}
