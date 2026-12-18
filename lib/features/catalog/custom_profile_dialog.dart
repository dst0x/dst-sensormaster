import 'package:flutter/material.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Isi register manual untuk sensor katalog yang datasheet-nya belum
// diekstrak. Alamat boleh desimal atau 0x.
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
  final _nameController = TextEditingController();
  final _parameterRows = <_ParameterRow>[_ParameterRow()];

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.prefillName ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final row in _parameterRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _save() {
    final parameters = _parameterRows
        .map((row) => row.toParameter())
        .whereType<SensorParameter>()
        .toList();
    if (_nameController.text.trim().isEmpty || parameters.isEmpty) return;
    Navigator.pop(
      context,
      SensorProfile(
        id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
        name: _nameController.text.trim(),
        category: widget.prefillCategory ?? 'Kustom',
        parameters: parameters,
        custom: true,
        note: 'Profil kustom dari pengguna.',
      ),
    );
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
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nama sensor'),
              ),
              const SizedBox(height: 12),
              for (final row in _parameterRows) row.buildFields(),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add_outlined, size: 18),
                  label: const Text('Tambah parameter'),
                  onPressed: () =>
                      setState(() => _parameterRows.add(_ParameterRow())),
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
        FilledButton(onPressed: _save, child: const Text('Simpan profil')),
      ],
    );
  }
}

class _ParameterRow {
  final nameController = TextEditingController();
  final addressController = TextEditingController(text: '0');
  final scaleController = TextEditingController(text: '1');
  final unitController = TextEditingController();
  RegisterType registerType = RegisterType.uint16;

  void dispose() {
    nameController.dispose();
    addressController.dispose();
    scaleController.dispose();
    unitController.dispose();
  }

  Widget buildFields() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 150,
            child: TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Parameter'),
            ),
          ),
          SizedBox(
            width: 110,
            child: TextField(
              controller: addressController,
              decoration: const InputDecoration(labelText: 'Register (des/0x)'),
            ),
          ),
          SizedBox(
            width: 120,
            child: DropdownButtonFormField<RegisterType>(
              initialValue: registerType,
              decoration: const InputDecoration(labelText: 'Tipe data'),
              items: RegisterType.values
                  .map(
                    (type) =>
                        DropdownMenuItem(value: type, child: Text(type.label)),
                  )
                  .toList(),
              onChanged: (type) {
                if (type != null) registerType = type;
              },
            ),
          ),
          SizedBox(
            width: 90,
            child: TextField(
              controller: scaleController,
              decoration: const InputDecoration(labelText: 'Skala'),
            ),
          ),
          SizedBox(
            width: 90,
            child: TextField(
              controller: unitController,
              decoration: const InputDecoration(labelText: 'Satuan'),
            ),
          ),
        ],
      ),
    );
  }

  SensorParameter? toParameter() {
    if (nameController.text.trim().isEmpty) return null;
    final addressText = addressController.text.trim();
    final address = addressText.toLowerCase().startsWith('0x')
        ? int.tryParse(addressText.substring(2), radix: 16)
        : int.tryParse(addressText);
    if (address == null) return null;
    return SensorParameter(
      nameController.text.trim(),
      address,
      registerType,
      scale: double.tryParse(scaleController.text.replaceAll(',', '.')) ?? 1,
      unit: unitController.text.trim(),
      decimals: 2,
    );
  }
}
