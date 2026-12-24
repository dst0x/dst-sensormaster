import 'package:flutter/material.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

class BaudRateField extends StatelessWidget {
  final int baudRate;
  final String label;
  final ValueChanged<int> onChanged;

  const BaudRateField({
    super.key,
    required this.baudRate,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: baudRate,
      // Label kosong: label sudah ditulis di atas field
      // (panel Connect menu bar, persis preview).
      decoration: InputDecoration(
        labelText: label.isEmpty ? null : label,
        isDense: label.isEmpty,
      ),
      isExpanded: true,
      items: baudRates
          .map((rate) => DropdownMenuItem(value: rate, child: Text('$rate')))
          .toList(),
      onChanged: (rate) {
        if (rate != null) onChanged(rate);
      },
    );
  }
}

class ParityField extends StatelessWidget {
  final String parity;
  final String label;
  final ValueChanged<String> onChanged;

  const ParityField({
    super.key,
    required this.parity,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: parity,
      // Label kosong: label sudah ditulis di atas field
      // (panel Connect menu bar, persis preview).
      decoration: InputDecoration(
        labelText: label.isEmpty ? null : label,
        isDense: label.isEmpty,
      ),
      isExpanded: true,
      items: const [
        DropdownMenuItem(value: 'N', child: Text('None')),
        DropdownMenuItem(value: 'E', child: Text('Even')),
        DropdownMenuItem(value: 'O', child: Text('Odd')),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}

class StopBitsField extends StatelessWidget {
  final int stopBits;
  final String label;
  final ValueChanged<int> onChanged;

  const StopBitsField({
    super.key,
    required this.stopBits,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: stopBits,
      // Label kosong: label sudah ditulis di atas field
      // (panel Connect menu bar, persis preview).
      decoration: InputDecoration(
        labelText: label.isEmpty ? null : label,
        isDense: label.isEmpty,
      ),
      isExpanded: true,
      items: const [
        DropdownMenuItem(value: 1, child: Text('1')),
        DropdownMenuItem(value: 2, child: Text('2')),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}
