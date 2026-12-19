import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';
import 'package:sensor_modbus/shared/widgets/chip_scroll_row.dart';

// Bar subdomain di bawah navigation bar: baris kategori, lalu
// baris tipe sensor di bawahnya, dengan breadcrumb kategori ›
// tipe. State-nya dipegang HomePage supaya Baca, Kalibrasi, dan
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
        borderRadius: BorderRadius.circular(14),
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
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: SensorIcon(
                    glyphForCategory(item),
                    size: 14,
                    color: palette.accent,
                  ),
                  label: Text(item, style: const TextStyle(fontSize: 12)),
                  selected: category == item,
                  selectedColor: palette.indicator,
                  side: BorderSide(color: palette.border),
                  onSelected: (_) => onCategoryChanged(item),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ChipScrollRow(
            children: [
              for (final item in typesOf(profiles, category))
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: SensorIcon(
                    glyphForType(item),
                    size: 14,
                    color: palette.accent,
                  ),
                  label: Text(item, style: const TextStyle(fontSize: 12)),
                  selected: type == item,
                  selectedColor: palette.indicator,
                  side: BorderSide(color: palette.border),
                  onSelected: (_) => onTypeChanged(item),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
