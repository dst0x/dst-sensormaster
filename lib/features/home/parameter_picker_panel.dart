import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Panel kanan desain 02: parameter yang ditampilkan bisa disetting
// lewat centang, termasuk yang opsional. Nilai parameter terpilih
// tampil di barisnya; urutan mengikuti profil.
class ParameterPickerPanel extends StatelessWidget {
  final SensorProfile profile;
  final ValueListenable<Map<String, double>> readings;
  final Set<String> selected;
  final void Function(String name, bool shown) onToggle;

  const ParameterPickerPanel({
    super.key,
    required this.profile,
    required this.readings,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_outlined, size: 17, color: palette.accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Parameter ditampilkan',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                  ),
                ),
              ),
              Text(
                '${selected.length}/${profile.parameters.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: palette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            'Centang untuk menampilkan. Pilihan tersimpan.',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: palette.muted),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<Map<String, double>>(
            valueListenable: readings,
            builder: (context, values, _) => ConstrainedBox(
              // Daftar panjang digeser di dalam panel, panel kanan
              // tidak memanjang melewati kolom lain.
              constraints: const BoxConstraints(maxHeight: 384),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final parameter in profile.parameters)
                      _row(context, parameter, values[parameter.name]),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    SensorParameter parameter,
    double? reading,
  ) {
    final palette = context.palette;
    final shown = selected.contains(parameter.name);
    return InkWell(
      onTap: () => onToggle(parameter.name, !shown),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Checkbox(
              value: shown,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeColor: palette.accent,
              onChanged: (value) => onToggle(parameter.name, value ?? false),
            ),
            Expanded(
              child: Text(
                parameter.optional
                    ? '${parameter.name} · opsional'
                    : parameter.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: shown ? FontWeight.w600 : FontWeight.w400,
                  color: shown ? palette.ink : palette.muted,
                ),
              ),
            ),
            if (shown)
              Text(
                reading == null
                    ? '—'
                    : '${reading.toStringAsFixed(parameter.decimals)}'
                          '${parameter.unit.isEmpty ? '' : ' ${parameter.unit}'}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                  color: palette.accent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
