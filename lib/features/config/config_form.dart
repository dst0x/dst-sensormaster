import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/shared/widgets/serial_setting_fields.dart';

// Ubah slave/baud/parity/stop bit sensor lewat FC06. Nilai parity yang
// ditulis berupa kode (0/1/2); pemetaannya beda-beda per merek, jadi
// teks di bawah formulir mengingatkan buat cek datasheet.
//
// Kartunya dipakai dua tempat: halaman Konfigurasi penuh (HP) dan
// panel di bawah profil pada layout desktop tiga kolom, mengisi
// ruang kosong kolom kiri.
class ConfigCard extends StatefulWidget {
  final SensorProfile profile;
  final int slaveId;
  final SerialSettings currentSettings;
  final void Function(String label, int registerValue) onWrite;
  // Panel sempit di kolom desktop: keterangan dipersingkat, isinya sama.
  final bool compact;

  const ConfigCard({
    super.key,
    required this.profile,
    required this.slaveId,
    required this.currentSettings,
    required this.onWrite,
    this.compact = false,
  });

  @override
  State<ConfigCard> createState() => _ConfigCardState();
}

class _ConfigCardState extends State<ConfigCard> {
  late int _newSlaveId;
  late int _newBaudRate;
  late String _newParity;
  late int _newStopBits;
  late final TextEditingController _slaveController;
  String? _slaveError;

  @override
  void initState() {
    super.initState();
    _resetFromWidget();
    _slaveController = TextEditingController(text: '$_newSlaveId');
  }

  void _resetFromWidget() {
    _newSlaveId = widget.slaveId;
    _newBaudRate = widget.currentSettings.baudRate;
    _newParity = widget.currentSettings.parity;
    _newStopBits = widget.currentSettings.stopBits;
  }

  @override
  void didUpdateWidget(ConfigCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Profil/slave/setting berganti (mis. sensor terdeteksi dipilih):
    // nilai awal formulir mengikuti, bukan sisa profil sebelumnya.
    if (oldWidget.profile.id != widget.profile.id ||
        oldWidget.slaveId != widget.slaveId ||
        oldWidget.currentSettings != widget.currentSettings) {
      _resetFromWidget();
      _slaveController.text = '$_newSlaveId';
      _slaveError = null;
    }
  }

  @override
  void dispose() {
    _slaveController.dispose();
    super.dispose();
  }

  int get _parityCode => switch (_newParity) {
    'E' => 1,
    'O' => 2,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune_outlined, size: 18, color: palette.accent),
                const SizedBox(width: 8),
                Text(
                  'Konfigurasi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              widget.compact
                  ? 'Ubah slave/baud/parity/stop bit ${widget.profile.name} '
                        'via FC06. Register belum terverifikasi meminta '
                        'konfirmasi dulu.'
                  : 'Profil ${widget.profile.name}. '
                        '${widget.profile.verify.label}. '
                        'Perubahan ditulis via Modbus FC06 ke register '
                        'konfigurasi profil; bila register belum '
                        'terverifikasi, aplikasi meminta konfirmasi dulu.',
              style: TextStyle(fontSize: 13, color: palette.muted),
            ),
            const SizedBox(height: 14),
            // Dua kolom mengikuti lebar panel; di kolom desktop yang
            // sempit formulir tidak jadi satu deret panjang.
            LayoutBuilder(
              builder: (context, constraints) {
                final fieldWidth = constraints.maxWidth >= 300
                    ? (constraints.maxWidth - 12) / 2
                    : constraints.maxWidth;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: fieldWidth,
                          child: TextFormField(
                            controller: _slaveController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            decoration: InputDecoration(
                              labelText: 'Slave Address baru (0-255)',
                              errorText: _slaveError,
                            ),
                            onChanged: (text) {
                              final parsed = int.tryParse(text);
                              final valid =
                                  parsed != null &&
                                  parsed >= 0 &&
                                  parsed <= 255;
                              setState(
                                () =>
                                    _slaveError = valid ? null : 'Harus 0-255',
                              );
                              if (valid) _newSlaveId = parsed;
                            },
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: BaudRateField(
                            baudRate: _newBaudRate,
                            label: 'Baud Rate baru',
                            onChanged: (rate) =>
                                setState(() => _newBaudRate = rate),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: ParityField(
                            parity: _newParity,
                            label: 'Parity baru',
                            onChanged: (parity) =>
                                setState(() => _newParity = parity),
                          ),
                        ),
                        SizedBox(
                          width: fieldWidth,
                          child: StopBitsField(
                            stopBits: _newStopBits,
                            label: 'Stop Bit baru',
                            onChanged: (stopBits) =>
                                setState(() => _newStopBits = stopBits),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final (label, value) in [
                          ('Slave Address', _newSlaveId),
                          ('Baud Rate', _newBaudRate),
                          ('Parity', _parityCode),
                          ('Stop Bit', _newStopBits),
                        ])
                          SizedBox(
                            width: fieldWidth,
                            child: FilledButton(
                              onPressed:
                                  label == 'Slave Address' &&
                                      _slaveError != null
                                  ? null
                                  : () => widget.onWrite(label, value),
                              child: Text(
                                'Tulis $label',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              widget.compact
                  ? 'Sambung ulang lalu Auto-Scan setelah mengubah setting. '
                        'Kode parity (0/1/2) bisa beda per merek, cek '
                        'datasheet.'
                  : 'Setelah mengubah slave/baud/parity, sambung ulang '
                        'dengan setting baru lalu jalankan Auto-Scan untuk '
                        'memastikan sensor menjawab di setting tersebut. '
                        'Kode nilai parity (0=None, 1=Even, 2=Odd) '
                        'mengikuti pola umum dan bisa berbeda per merek, '
                        'cek datasheet.',
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

// Halaman Konfigurasi penuh untuk HP dan tab desktop.
class ConfigForm extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        ConfigCard(
          profile: profile,
          slaveId: slaveId,
          currentSettings: currentSettings,
          onWrite: onWrite,
        ),
      ],
    );
  }
}
