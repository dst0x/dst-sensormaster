import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';

/// Daftar katalog sensor dengan pencarian dan filter kategori.
class CatalogView extends StatefulWidget {
  final List<CatalogEntry> entries;
  final int totalFiles;
  final List<SensorProfile> profiles;
  final void Function(SensorProfile) onUseProfile;
  final void Function(SensorProfile) onAddCustom;
  final void Function(CatalogEntry) onCompleteEntry;
  const CatalogView({
    super.key,
    required this.entries,
    required this.totalFiles,
    required this.profiles,
    required this.onUseProfile,
    required this.onAddCustom,
    required this.onCompleteEntry,
  });
  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<CatalogView> {
  String _q = '';
  String _cat = 'Semua';
  bool _onlySensor = true;

  @override
  Widget build(BuildContext context) {
    final cats = [
      'Semua',
      ...{for (final e in widget.entries) e.category},
    ];
    final filtered = widget.entries.where((e) {
      if (_onlySensor && !e.sensor) return false;
      if (_cat != 'Semua' && e.category != _cat) return false;
      final q = _q.toLowerCase();
      return q.isEmpty ||
          '${e.name} ${e.brand} ${e.model} ${e.fileName}'
              .toLowerCase()
              .contains(q);
    }).toList();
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
                  'Profil siap baca (register terekstrak datasheet)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.profiles
                      .map(
                        (p) => ActionChip(
                          label: Text(
                            p.name,
                            style: const TextStyle(fontSize: 12),
                          ),
                          backgroundColor: AppColors.indicator,
                          side: const BorderSide(color: AppColors.border),
                          onPressed: () => widget.onUseProfile(p),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.add_outlined, size: 18),
                  label: const Text('Tambah profil kustom'),
                  onPressed: () async {
                    final p = await showDialog<SensorProfile>(
                      context: context,
                      builder: (_) => const CustomProfileDialog(),
                    );
                    if (p != null) widget.onAddCustom(p);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Katalog sensor dari Google Drive (${widget.totalFiles} file, '
                  '${widget.entries.length} entri setelah duplikat digabung)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Semua sensor dari folder Drive ada di sini. Yang registernya belum '
                  'diekstrak ditandai apa adanya — lengkapi lewat tombol Lengkapi register, '
                  'tanpa mengarang register.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Cari sensor, merek, model, atau nama file',
                    filled: true,
                    fillColor: const Color(0xFF1C1C1C),
                    prefixIcon: const Icon(Icons.search_outlined, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                  onChanged: (v) => setState(() => _q = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in cats)
                      ChoiceChip(
                        label: Text(c, style: const TextStyle(fontSize: 12)),
                        selected: _cat == c,
                        selectedColor: AppColors.indicator,
                        side: const BorderSide(color: AppColors.border),
                        onSelected: (_) => setState(() => _cat = c),
                      ),
                    FilterChip(
                      label: const Text(
                        'Hanya sensor',
                        style: TextStyle(fontSize: 12),
                      ),
                      selected: _onlySensor,
                      selectedColor: AppColors.indicator,
                      side: const BorderSide(color: AppColors.border),
                      onSelected: (v) => setState(() => _onlySensor = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${filtered.length} entri tampil',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...filtered
            .take(200)
            .map(
              (e) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    e.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    [
                      e.category,
                      if (e.brand.isNotEmpty) e.brand,
                      if (e.model.isNotEmpty) e.model,
                      if (e.iface.isNotEmpty) e.iface,
                      e.sensor ? 'register belum diekstrak' : 'non-sensor',
                      if (e.note.isNotEmpty) e.note,
                      if (e.files.length > 1)
                        '${e.files.length} file (duplikat digabung)',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: e.sensor
                      ? TextButton(
                          onPressed: () => widget.onCompleteEntry(e),
                          child: const Text('Lengkapi register'),
                        )
                      : null,
                ),
              ),
            ),
        if (filtered.length > 200)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Menampilkan 200 pertama — persempit pencarian untuk melihat sisanya.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
      ],
    );
  }
}
