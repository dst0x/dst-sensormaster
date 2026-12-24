import 'package:flutter/material.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';

// Pilih profil untuk satu perangkat hasil scan.
class ProfilePickerDialog extends StatefulWidget {
  final List<SensorProfile> profiles;
  final String title;

  const ProfilePickerDialog({
    super.key,
    required this.profiles,
    required this.title,
  });

  @override
  State<ProfilePickerDialog> createState() => _ProfilePickerDialogState();
}

class _ProfilePickerDialogState extends State<ProfilePickerDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final profile in widget.profiles)
        if (profileMatchesQuery(profile, _query)) profile,
    ];
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Cari sensor'),
              onChanged: (query) => setState(() => _query = query),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: found.length,
                itemBuilder: (context, index) {
                  final profile = found[index];
                  return ListTile(
                    dense: true,
                    title: Text(profile.displayName),
                    subtitle: Text(
                      '${profile.category} · ${profile.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => Navigator.pop(context, profile),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
      ],
    );
  }
}
