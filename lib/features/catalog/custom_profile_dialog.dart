import 'package:flutter/material.dart';
import 'package:sensor_modbus/core/modbus/modbus.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

/// Dialog membuat profil sensor kustom dari entri katalog.
class CustomProfileDialog extends StatefulWidget {
  final String? prefillName;
  final String? prefillCategory;
  const CustomProfileDialog({
    super.key,
    this.prefillName,
    this.prefillCategory,
  });
  @override
  State<CustomProfileDialog> createState() => _CustomProfileDialogState();
}

class _CustomProfileDialogState extends State<CustomProfileDialog> {
  final _name = TextEditingController();
  final _params = <ParamRow>[ParamRow()];
  @override
  void initState() {
    super.initState();
    _name.text = widget.prefillName ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Profil sensor kustom'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama sensor'),
              ),
              const SizedBox(height: 12),
              for (final r in _params) r.build(context),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add_outlined, size: 18),
                  label: const Text('Tambah parameter'),
                  onPressed: () => setState(() => _params.add(ParamRow())),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            final params = _params
                .map((r) => r.toParameter())
                .whereType<SensorParameter>()
                .toList();
            if (_name.text.trim().isEmpty || params.isEmpty) return;
            Navigator.pop(
              context,
              SensorProfile(
                id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
                name: _name.text.trim(),
                category: widget.prefillCategory ?? 'Kustom',
                parameters: params,
                custom: true,
                note: 'Profil kustom dari pengguna.',
              ),
            );
          },
          child: const Text('Simpan profil'),
        ),
      ],
    );
  }
}

class ParamRow {
  final name = TextEditingController();
  final address = TextEditingController(text: '0');
  final scale = TextEditingController(text: '1');
  final unit = TextEditingController();
  RegType type = RegType.uint16;
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 150,
            child: TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Parameter'),
            ),
          ),
          SizedBox(
            width: 110,
            child: TextField(
              controller: address,
              decoration: const InputDecoration(labelText: 'Register (des/0x)'),
            ),
          ),
          SizedBox(
            width: 120,
            child: DropdownButtonFormField<RegType>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Tipe data'),
              items: RegType.values
                  .map((t) => DropdownMenuItem(value: t, child: Text(t.label)))
                  .toList(),
              onChanged: (v) => type = v!,
            ),
          ),
          SizedBox(
            width: 90,
            child: TextField(
              controller: scale,
              decoration: const InputDecoration(labelText: 'Skala'),
            ),
          ),
          SizedBox(
            width: 90,
            child: TextField(
              controller: unit,
              decoration: const InputDecoration(labelText: 'Satuan'),
            ),
          ),
        ],
      ),
    );
  }

  SensorParameter? toParameter() {
    if (name.text.trim().isEmpty) return null;
    final a = address.text.trim();
    final addr = a.toLowerCase().startsWith('0x')
        ? int.tryParse(a.substring(2), radix: 16)
        : int.tryParse(a);
    if (addr == null) return null;
    return SensorParameter(
      name.text.trim(),
      addr,
      type,
      scale: double.tryParse(scale.text.replaceAll(',', '.')) ?? 1,
      unit: unit.text.trim(),
      decimals: 2,
    );
  }
}
