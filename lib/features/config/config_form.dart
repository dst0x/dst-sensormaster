import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/shared/widgets/serial_setting_fields.dart';

// Ubah slave/baud/parity/stop bit sensor lewat FC06. Nilai parity yang
// ditulis berupa kode (0/1/2); pemetaannya beda-beda per merek, jadi
// teks di bawah formulir mengingatkan buat cek datasheet.
class ConfigForm extends StatefulWidget {
  final SensorProfile profile;
  final int slaveId;
  final SerialSettings currentSettings;
  final void Function(String label, int registerValue) onWrite;

  const ConfigForm({
    super.key,
    required this.profile,
    required this.slaveId,
    required this.currentSettings,
    required this.onWrite,
  });

  @override
  State<ConfigForm> createState() => _ConfigFormState();
}

class _ConfigFormState extends State<ConfigForm> {
  late int _newSlaveId;
  late int _newBaudRate;
  late String _newParity;
  late int _newStopBits;

  @override
  void initState() {
    super.initState();
    _newSlaveId = widget.slaveId;
    _newBaudRate = widget.currentSettings.baudRate;
    _newParity = widget.currentSettings.parity;
    _newStopBits = widget.currentSettings.stopBits;
  }

  int get _parityCode => switch (_newParity) {
    'E' => 1,
    'O' => 2,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Konfigurasi komunikasi sensor',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Profil ${widget.profile.name}. '
                  '${widget.profile.verify.label}. '
                  'Perubahan ditulis via Modbus FC06 ke register '
                  'konfigurasi profil; bila register belum terverifikasi, '
                  'aplikasi meminta konfirmasi dulu.',
                  style: TextStyle(fontSize: 13, color: context.palette.muted),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 170,
                      child: TextFormField(
                        initialValue: '$_newSlaveId',
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Slave Address baru (1-247)',
                        ),
                        onChanged: (text) =>
                            _newSlaveId = int.tryParse(text) ?? _newSlaveId,
                      ),
                    ),
                    SizedBox(
                      width: 160,
                      child: BaudRateField(
                        baudRate: _newBaudRate,
                        label: 'Baud Rate baru',
                        onChanged: (rate) =>
                            setState(() => _newBaudRate = rate),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: ParityField(
                        parity: _newParity,
                        label: 'Parity baru',
                        onChanged: (parity) =>
                            setState(() => _newParity = parity),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: StopBitsField(
                        stopBits: _newStopBits,
                        label: 'Stop Bit baru',
                        onChanged: (stopBits) =>
                            setState(() => _newStopBits = stopBits),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton(
                      onPressed: () =>
                          widget.onWrite('Slave Address', _newSlaveId),
                      child: const Text('Tulis Slave Address'),
                    ),
                    FilledButton(
                      onPressed: () =>
                          widget.onWrite('Baud Rate', _newBaudRate),
                      child: const Text('Tulis Baud Rate'),
                    ),
                    FilledButton(
                      onPressed: () => widget.onWrite('Parity', _parityCode),
                      child: const Text('Tulis Parity'),
                    ),
                    FilledButton(
                      onPressed: () => widget.onWrite('Stop Bit', _newStopBits),
                      child: const Text('Tulis Stop Bit'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Setelah mengubah slave/baud/parity, sambung ulang dengan '
                  'setting baru lalu jalankan Auto-Scan untuk memastikan '
                  'sensor menjawab di setting tersebut. Kode nilai parity '
                  '(0=None, 1=Even, 2=Odd) mengikuti pola umum dan bisa '
                  'berbeda per merek, cek datasheet.',
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
