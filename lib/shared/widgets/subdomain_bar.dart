import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';
import 'package:sensor_modbus/shared/widgets/chip_scroll_row.dart';

// Bar subdomain di bawah navigation bar: kategori dan tipe
// sensor dalam satu card dan satu baris, dipisahkan garis
// vertikal, dengan breadcrumb kategori › tipe di atasnya.
// State-nya dipegang HomePage supaya Baca, Kalibrasi, dan
// Katalog selalu menunjuk kategori/tipe yang sama.
class SubdomainBar extends StatelessWidget {
  final List<SensorProfile> profiles;
  final String category;
  final String type;
  final void Function(String) onCategoryChanged;
  final void Function(String) onTypeChanged;

  const SubdomainBar({
    super.key,
    required this.profiles,
    required this.category,
    required this.type,
    required this.onCategoryChanged,
    required this.onTypeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SensorIcon(
                glyphForCategory(category),
                size: 15,
                color: palette.accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$category › $type',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ChipScrollRow(
            children: [
              for (final item in categoriesOf(profiles))
                _chip(
                  context,
                  label: item,
                  glyph: glyphForCategory(item),
                  selected: category == item,
                  onSelected: () => onCategoryChanged(item),
                ),
              Container(
                key: const ValueKey('subdomain-divider'),
                width: 1,
                height: 26,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                color: palette.border,
              ),
              for (final item in typesOf(profiles, category))
                _chip(
                  context,
                  label: item,
                  glyph: glyphForType(item),
                  selected: type == item,
                  onSelected: () => onTypeChanged(item),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required SensorGlyph glyph,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final palette = context.palette;
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: SensorIcon(glyph, size: 14, color: palette.accent),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      selectedColor: palette.indicator,
      side: BorderSide(color: palette.border),
      onSelected: (_) => onSelected(),
    );
  }
}
