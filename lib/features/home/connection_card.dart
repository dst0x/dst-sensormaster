import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/shared/widgets/serial_setting_fields.dart';

// Pilihan profil, port, dan setting serial sebelum menghubungkan.
// State-nya dipegang HomePage; kartu ini hanya menampilkan dan
// meneruskan perubahan.
class ConnectionCard extends StatelessWidget {
  final List<SensorProfile> profiles;
  final SensorProfile profile;
  final void Function(SensorProfile) onProfileChanged;
  final bool simulation;
  final void Function(bool)? onSimulationChanged;
  final List<String> ports;
  final String? selectedPort;
  final void Function(String?) onPortChanged;
  final int slaveId;
  final void Function(int) onSlaveIdChanged;
  final SerialSettings settings;
  final void Function(SerialSettings) onSettingsChanged;
  final bool connected;
  final VoidCallback onConnectToggle;
  final VoidCallback onRefreshPorts;
  final String statusText;
  final DateTime? lastReadAt;

  const ConnectionCard({
    super.key,
    required this.profiles,
    required this.profile,
    required this.onProfileChanged,
    required this.simulation,
    required this.onSimulationChanged,
    required this.ports,
    required this.selectedPort,
    required this.onPortChanged,
    required this.slaveId,
    required this.onSlaveIdChanged,
    required this.settings,
    required this.onSettingsChanged,
    required this.connected,
    required this.onConnectToggle,
    required this.onRefreshPorts,
    required this.statusText,
    required this.lastReadAt,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cable_outlined,
                  size: 18,
                  color: context.palette.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  'Koneksi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.palette.ink,
                  ),
                ),
                const Spacer(),
                const Text('Simulasi', style: const TextStyle(fontSize: 13)),
                Switch(
                  value: simulation,
                  activeThumbColor: context.palette.accent,
                  onChanged: onSimulationChanged,
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<SensorProfile>(
              initialValue: profile,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Profil sensor'),
              items: profiles
                  .map(
                    (candidate) => DropdownMenuItem(
                      value: candidate,
                      child: Text(
                        candidate.sku.isEmpty
                            ? candidate.name
                            : '${candidate.name} · ${candidate.sku}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (selected) {
                if (selected != null) onProfileChanged(selected);
              },
            ),
            const SizedBox(height: 6),
            Text(
              profile.verify.label,
              style: TextStyle(
                fontSize: 12,
                color: profile.verify == VerifyStatus.belum
                    ? context.palette.accent
                    : context.palette.muted,
              ),
            ),
            if (profile.note.isNotEmpty)
              Text(
                profile.note,
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    initialValue: selectedPort,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: simulation ? 'Port' : 'Port serial / USB',
                    ),
                    items: ports
                        .map(
                          (port) =>
                              DropdownMenuItem(value: port, child: Text(port)),
                        )
                        .toList(),
                    onChanged: onPortChanged,
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    key: ValueKey('slave-$slaveId'),
                    initialValue: '$slaveId',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Slave ID'),
                    onChanged: (text) {
                      final parsed = int.tryParse(text);
                      if (parsed != null) onSlaveIdChanged(parsed);
                    },
                  ),
                ),
                SizedBox(
                  width: 130,
                  child: BaudRateField(
                    baudRate: settings.baudRate,
                    label: 'Baud rate',
                    onChanged: (rate) => onSettingsChanged(
                      SerialSettings(rate, settings.parity, settings.stopBits),
                    ),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: ParityField(
                    parity: settings.parity,
                    label: 'Parity',
                    onChanged: (parity) => onSettingsChanged(
                      SerialSettings(
                        settings.baudRate,
                        parity,
                        settings.stopBits,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: StopBitsField(
                    stopBits: settings.stopBits,
                    label: 'Stop bit',
                    onChanged: (stopBits) => onSettingsChanged(
                      SerialSettings(
                        settings.baudRate,
                        settings.parity,
                        stopBits,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: onConnectToggle,
                  icon: Icon(
                    connected ? Icons.link_off_outlined : Icons.link_outlined,
                    size: 18,
                  ),
                  label: Text(connected ? 'Putuskan' : 'Hubungkan'),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: onRefreshPorts,
                  icon: const Icon(Icons.refresh_outlined, size: 18),
                  label: const Text('Muat ulang port'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              statusText,
              style: TextStyle(fontSize: 13, color: context.palette.muted),
            ),
            if (lastReadAt != null)
              Text(
                'Terakhir dibaca '
                '${lastReadAt.toString().substring(11, 19)}',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
          ],
        ),
      ),
    );
  }
}
