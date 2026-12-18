import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';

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
  String _searchText = '';
  String _selectedCategory = 'Semua';
  String _selectedType = 'Semua tipe';
  bool _sensorsOnly = true;
  Timer? _searchDebounce;
  List<CatalogEntry>? _visibleCache;
  List<String>? _categoriesCache;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  // Hasil filter dan daftar kategori dicache; dihitung ulang hanya
  // saat pencarian, kategori, atau data katalog berubah.
  List<CatalogEntry> get _visibleEntries {
    final cached = _visibleCache;
    if (cached != null) return cached;
    final query = _searchText.toLowerCase();
    final visible = widget.entries
        .where((entry) {
          if (_sensorsOnly && !entry.isSensor) return false;
          if (_selectedCategory != 'Semua' &&
              entry.category != _selectedCategory) {
            return false;
          }
          if (_selectedType != 'Semua tipe' &&
              sensorTypeOf(entry.name, entry.category) != _selectedType) {
            return false;
          }
          return query.isEmpty || entry.searchText.contains(query);
        })
        .toList(growable: false);
    return _visibleCache = visible;
  }

  List<String> get _categories => _categoriesCache ??= [
    'Semua',
    ...{for (final entry in widget.entries) entry.category},
  ];

  void _refilter(VoidCallback change) {
    setState(() {
      change();
      _visibleCache = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleEntries;
    // SliverList.builder: tile katalog yang dibangun hanya yang
    // terlihat di layar, bukan 427 sekaligus.
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: _readyProfilesCard()),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          sliver: SliverToBoxAdapter(child: _catalogSearchCard(visible.length)),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (context, index) => _entryTile(visible[index]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }

  Widget _readyProfilesCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profil siap baca (register terekstrak datasheet)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: context.palette.ink,
              ),
            ),
            const SizedBox(height: 10),
            // Chip profil digeser horizontal dan dibangun lazy,
            // tidak 173 chip sekaligus dalam Wrap.
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.profiles.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final profile = widget.profiles[index];
                  return ActionChip(
                    label: Text(
                      profile.name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    backgroundColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onPressed: () => widget.onUseProfile(profile),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_outlined, size: 18),
              label: const Text('Tambah profil kustom'),
              onPressed: () async {
                final profile = await showDialog<SensorProfile>(
                  context: context,
                  builder: (_) => const CustomProfileDialog(),
                );
                if (profile != null) widget.onAddCustom(profile);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _catalogSearchCard(int visibleCount) {
    final categories = _categories;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Katalog sensor dari Google Drive (${widget.totalFiles} file, '
              '${widget.entries.length} entri setelah duplikat digabung)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: context.palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Semua sensor dari folder Drive ada di sini. Yang registernya '
              'belum diekstrak ditandai apa adanya, lengkapi lewat tombol '
              'Lengkapi register.',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: 'Cari sensor, merek, model, atau nama file',
                filled: true,
                fillColor: context.palette.surfaceMuted,
                prefixIcon: const Icon(Icons.search_outlined, size: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: context.palette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: context.palette.border),
                ),
              ),
              onChanged: (text) {
                // Tunggu ketikan berhenti sebentar sebelum
                // memfilter 427 entri.
                _searchDebounce?.cancel();
                _searchDebounce = Timer(
                  const Duration(milliseconds: 200),
                  () => _refilter(() => _searchText = text),
                );
              },
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in categories)
                  ChoiceChip(
                    label: Text(category, style: const TextStyle(fontSize: 12)),
                    selected: _selectedCategory == category,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) => _refilter(() {
                      _selectedCategory = category;
                      _selectedType = 'Semua tipe';
                    }),
                  ),
                FilterChip(
                  label: const Text(
                    'Hanya sensor',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: _sensorsOnly,
                  selectedColor: context.palette.indicator,
                  side: BorderSide(color: context.palette.border),
                  onSelected: (value) => _refilter(() => _sensorsOnly = value),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in [
                  'Semua tipe',
                  ...{
                    for (final entry in widget.entries)
                      if (_selectedCategory == 'Semua' ||
                          entry.category == _selectedCategory)
                        sensorTypeOf(entry.name, entry.category),
                  }.toList()..sort(),
                ])
                  ChoiceChip(
                    avatar: type == 'Semua tipe'
                        ? null
                        : SensorIcon(
                            glyphForType(type),
                            size: 15,
                            color: context.palette.accent,
                          ),
                    label: Text(type, style: const TextStyle(fontSize: 12)),
                    selected: _selectedType == type,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) => _refilter(() => _selectedType = type),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '$visibleCount entri tampil',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entryTile(CatalogEntry entry) {
    final details = [
      entry.category,
      sensorTypeOf(entry.name, entry.category),
      if (entry.brand.isNotEmpty) entry.brand,
      if (entry.model.isNotEmpty) entry.model,
      if (entry.busInterface.isNotEmpty) entry.busInterface,
      entry.isSensor ? 'register belum diekstrak' : 'non-sensor',
      if (entry.note.isNotEmpty) entry.note,
      if (entry.files.length > 1)
        '${entry.files.length} file (duplikat digabung)',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: SensorIcon(
          glyphForType(sensorTypeOf(entry.name, entry.category)),
          size: 20,
          color: context.palette.accent,
        ),
        title: Text(
          entry.name,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(details, style: const TextStyle(fontSize: 12)),
        trailing: entry.isSensor
            ? TextButton(
                onPressed: () => widget.onCompleteEntry(entry),
                child: const Text('Lengkapi register'),
              )
            : null,
      ),
    );
  }
}
