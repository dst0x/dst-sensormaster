import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

/// Formulir ubah konfigurasi komunikasi sensor.
class ConfigForm extends StatefulWidget {
  final SensorProfile profile;
  final int slave;
  final SerialConfig serial;
  final void Function(String label, int value) onWrite;
  const ConfigForm({
    super.key,
    required this.profile,
    required this.slave,
    required this.serial,
    required this.onWrite,
  });
  @override
  State<ConfigForm> createState() => _ConfigFormState();
}

class _ConfigFormState extends State<ConfigForm> {
  late int _newSlave, _newBaud, _newStop;
  late String _newParity;
  @override
  void initState() {
    super.initState();
    _newSlave = widget.slave;
    _newBaud = widget.serial.baud;
    _newParity = widget.serial.parity;
    _newStop = widget.serial.stopBits;
  }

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
                  'Konfigurasi komunikasi sensor',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Profil ${widget.profile.name}. ${widget.profile.verify.label}. '
                  'Perubahan ditulis via Modbus FC06 ke register konfigurasi profil; '
                  'bila register belum terverifikasi, aplikasi meminta konfirmasi dulu.',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 170,
                      child: TextFormField(
                        initialValue: '$_newSlave',
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Slave Address baru (1–247)',
                        ),
                        onChanged: (v) =>
                            _newSlave = int.tryParse(v) ?? _newSlave,
                      ),
                    ),
                    SizedBox(
                      width: 160,
                      child: DropdownButtonFormField<int>(
                        initialValue: _newBaud,
                        decoration: const InputDecoration(
                          labelText: 'Baud Rate baru',
                        ),
                        items: [2400, 4800, 9600, 19200, 38400, 57600, 115200]
                            .map(
                              (b) =>
                                  DropdownMenuItem(value: b, child: Text('$b')),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _newBaud = v!),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: DropdownButtonFormField<String>(
                        initialValue: _newParity,
                        decoration: const InputDecoration(
                          labelText: 'Parity baru',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'N', child: Text('None')),
                          DropdownMenuItem(value: 'E', child: Text('Even')),
                          DropdownMenuItem(value: 'O', child: Text('Odd')),
                        ],
                        onChanged: (v) => setState(() => _newParity = v!),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: DropdownButtonFormField<int>(
                        initialValue: _newStop,
                        decoration: const InputDecoration(
                          labelText: 'Stop Bit baru',
                        ),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('1')),
                          DropdownMenuItem(value: 2, child: Text('2')),
                        ],
                        onChanged: (v) => setState(() => _newStop = v!),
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
                          widget.onWrite('Slave Address', _newSlave),
                      child: const Text('Tulis Slave Address'),
                    ),
                    FilledButton(
                      onPressed: () => widget.onWrite('Baud Rate', _newBaud),
                      child: const Text('Tulis Baud Rate'),
                    ),
                    FilledButton(
                      onPressed: () => widget.onWrite(
                        'Parity',
                        _newParity == 'E'
                            ? 1
                            : _newParity == 'O'
                            ? 2
                            : 0,
                      ),
                      child: const Text('Tulis Parity'),
                    ),
                    FilledButton(
                      onPressed: () => widget.onWrite('Stop Bit', _newStop),
                      child: const Text('Tulis Stop Bit'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Setelah mengubah slave/baud/parity, sambung ulang dengan setting baru '
                  'lalu jalankan Auto-Scan untuk memastikan sensor menjawab di setting tersebut. '
                  'Kode nilai parity (0=None, 1=Even, 2=Odd) mengikuti pola umum dan bisa '
                  'berbeda per merek — cek datasheet.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
