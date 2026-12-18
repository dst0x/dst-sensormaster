import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';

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
  bool _sensorsOnly = true;

  List<CatalogEntry> get _visibleEntries {
    final query = _searchText.toLowerCase();
    return widget.entries.where((entry) {
      if (_sensorsOnly && !entry.isSensor) return false;
      if (_selectedCategory != 'Semua' && entry.category != _selectedCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      final haystack =
          '${entry.name} ${entry.brand} ${entry.model} ${entry.fileName}'
              .toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleEntries;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _readyProfilesCard(),
        const SizedBox(height: 16),
        _catalogSearchCard(visible.length),
        const SizedBox(height: 12),
        // Katalognya 427 entri; render 200 pertama saja biar scroll
        // tidak berat, sisanya lewat pencarian.
        ...visible.take(200).map(_entryTile),
        if (visible.length > 200)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Menampilkan 200 pertama, persempit pencarian untuk '
              'melihat sisanya.',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ),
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.profiles
                  .map(
                    (profile) => ActionChip(
                      label: Text(
                        profile.name,
                        style: const TextStyle(fontSize: 12),
                      ),
                      backgroundColor: context.palette.indicator,
                      side: BorderSide(color: context.palette.border),
                      onPressed: () => widget.onUseProfile(profile),
                    ),
                  )
                  .toList(),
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
    final categories = [
      'Semua',
      ...{for (final entry in widget.entries) entry.category},
    ];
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
              onChanged: (text) => setState(() => _searchText = text),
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
                    onSelected: (_) =>
                        setState(() => _selectedCategory = category),
                  ),
                FilterChip(
                  label: const Text(
                    'Hanya sensor',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: _sensorsOnly,
                  selectedColor: context.palette.indicator,
                  side: BorderSide(color: context.palette.border),
                  onSelected: (value) => setState(() => _sensorsOnly = value),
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
