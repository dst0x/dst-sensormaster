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
  // Kategori/tipe dari bar subdomain di bawah navigation bar;
  // katalog tersaring mengikuti pilihan itu.
  final String category;
  final String type;
  final void Function(SensorProfile) onUseProfile;
  final void Function(SensorProfile) onAddCustom;
  final void Function(CatalogEntry) onCompleteEntry;

  const CatalogView({
    super.key,
    required this.entries,
    required this.totalFiles,
    required this.profiles,
    required this.category,
    required this.type,
    required this.onUseProfile,
    required this.onAddCustom,
    required this.onCompleteEntry,
  });

  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<CatalogView> {
  String _searchText = '';
  bool _sensorsOnly = true;
  Timer? _searchDebounce;
  List<CatalogEntry>? _visibleCache;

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
          if (!_entryInCategory(entry)) return false;
          if (sensorTypeOf(entry.name, entry.category) != widget.type) {
            return false;
          }
          return query.isEmpty || entry.searchText.contains(query);
        })
        .toList(growable: false);
    return _visibleCache = visible;
  }

  // Nama kategori katalog Drive lebih panjang dari kategori
  // profil (mis. 'Cuaca / AWS'); petakan ke kategori profil.
  bool _entryInCategory(CatalogEntry entry) {
    const prefixes = {
      'Cuaca': 'Cuaca',
      'Tanah': 'Tanah',
      'Kualitas Air': 'Kualitas Air',
      'Level Air': 'Level Air',
      'Gas/Udara': 'Gas',
      'Flow': 'Flow',
    };
    final prefix = prefixes[widget.category] ?? widget.category;
    return entry.category.startsWith(prefix);
  }

  @override
  void didUpdateWidget(CatalogView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category ||
        oldWidget.type != widget.type ||
        oldWidget.entries != widget.entries) {
      _visibleCache = null;
    }
  }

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
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 0),
          sliver: SliverToBoxAdapter(child: _readyProfilesCard()),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
          sliver: SliverToBoxAdapter(child: _catalogSearchCard(visible.length)),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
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
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profil siap baca (register terekstrak datasheet)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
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
                      profile.displayName,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Katalog sensor dari Google Drive (${widget.totalFiles} file, '
              '${widget.entries.length} entri setelah duplikat digabung)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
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
            Row(
              children: [
                FilterChip(
                  label: const Text(
                    'Hanya sensor',
                    style: TextStyle(fontSize: 12),
                  ),
                  selected: _sensorsOnly,
                  selectedColor: context.palette.indicator,
                  side: BorderSide(color: context.palette.border),
                  onSelected: (value) => _refilter(() => _sensorsOnly = value),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${widget.category} › ${widget.type}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.muted,
                    ),
                  ),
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
    final subtitle = shortSensorName(entry.name) == entry.name
        ? details
        : '${entry.name} · $details';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: SensorIcon(
          glyphForType(sensorTypeOf(entry.name, entry.category)),
          size: 20,
          color: context.palette.accent,
        ),
        title: Text(
          shortSensorName(entry.name),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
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
