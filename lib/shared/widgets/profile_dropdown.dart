import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';

// Dropdown profil kombinasi Cari Langsung + Berkelompok: kolomnya
// sekaligus pencarian, daftarnya terkelompok per seri (Seri RK,
// Seri CWT, Lainnya) dengan jumlah profil per kelompok. Mengetik
// menyaring daftar dan kelompok yang kosong ikut hilang. Nama yang
// tampil cukup tipe sensornya (MEC10, RK330-01); kategori dan tipe
// jadi keterangan kecil di bawahnya supaya profil bernama sama
// tetap bisa dibedakan.
class ProfileDropdown extends StatefulWidget {
  final List<SensorProfile> profiles;
  final SensorProfile selected;
  final String label;
  final void Function(SensorProfile) onChanged;

  const ProfileDropdown({
    super.key,
    required this.profiles,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  @override
  State<ProfileDropdown> createState() => _ProfileDropdownState();
}

class _ProfileDropdownState extends State<ProfileDropdown> {
  static const _headerHeight = 34.0;
  static const _itemHeight = 50.0;

  late final TextEditingController _controller;
  late final FocusNode _focus;
  final ScrollController _scroll = ScrollController();
  bool _open = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.selected.displayName);
    _focus = FocusNode(onKeyEvent: _onKey);
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(ProfileDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Profil berubah dari luar (bar kategori/tipe, hasil scan):
    // kolom mengikuti, pencarian dibersihkan.
    if (oldWidget.selected.id != widget.selected.id) {
      _controller.text = widget.selected.displayName;
      _query = '';
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<ProfileSeriesGroup> get _groups => groupProfilesBySeries([
    for (final profile in widget.profiles)
      if (profileMatchesQuery(profile, _query)) profile,
  ]);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _open) {
      _close();
      _focus.unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) return;
    // Fokus ke kolom: buka daftar dan tandai nama aktif, jadi
    // ketikan pertama langsung menggantikannya sebagai pencarian.
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
    if (!_open) _openPanel();
  }

  void _openPanel() {
    setState(() => _open = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_offsetOfSelected());
    });
  }

  // Posisi gulir supaya profil terpilih terlihat saat daftar dibuka,
  // dengan sedikit konteks kelompok di atasnya.
  double _offsetOfSelected() {
    var offset = 0.0;
    for (final group in _groups) {
      offset += _headerHeight;
      for (final profile in group.profiles) {
        if (profile.id == widget.selected.id) {
          final target = offset - _headerHeight - _itemHeight;
          return target.clamp(0, _scroll.position.maxScrollExtent);
        }
        offset += _itemHeight;
      }
    }
    return 0;
  }

  void _close() {
    setState(() {
      _open = false;
      _query = '';
      _controller.text = widget.selected.displayName;
    });
  }

  void _choose(SensorProfile profile) {
    setState(() {
      _open = false;
      _query = '';
      _controller.text = profile.displayName;
    });
    _focus.unfocus();
    widget.onChanged(profile);
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _open = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _submitFirst() {
    final groups = _groups;
    if (groups.isNotEmpty && groups.first.profiles.isNotEmpty) {
      _choose(groups.first.profiles.first);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return TapRegion(
      onTapOutside: (_) {
        if (_open) {
          _close();
          _focus.unfocus();
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
          ),
          Container(
            height: 52,
            decoration: BoxDecoration(
              color: palette.surface,
              border: Border.all(
                color: _open ? palette.accent : palette.border,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const SizedBox(width: 12),
                SensorIcon(SensorGlyph.search, size: 16, color: palette.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    onChanged: _onQueryChanged,
                    onSubmitted: (_) => _submitFirst(),
                    textInputAction: TextInputAction.search,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      hintText: 'Ketik untuk mencari profil…',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: palette.muted,
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _open ? _close() : _openPanel(),
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 44,
                    height: 52,
                    child: Center(
                      child: AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: SensorIcon(
                          SensorGlyph.chevronDown,
                          size: 16,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_open) _panel(context),
        ],
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final palette = context.palette;
    final groups = _groups;
    // Baris datar: judul kelompok diselingi profilnya.
    final rows = <Widget>[];
    for (final group in groups) {
      rows.add(_groupHeader(context, group));
      for (final profile in group.profiles) {
        rows.add(_item(context, profile));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
              child: Center(
                child: Text(
                  'Profil tidak ditemukan. Coba kata kunci lain.',
                  style: TextStyle(fontSize: 13, color: palette.muted),
                ),
              ),
            )
          : ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(6),
                itemCount: rows.length,
                itemBuilder: (context, index) => rows[index],
              ),
            ),
    );
  }

  Widget _groupHeader(BuildContext context, ProfileSeriesGroup group) {
    final palette = context.palette;
    return SizedBox(
      height: _headerHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                group.title.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: palette.muted,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: palette.border),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${group.profiles.length} profil',
                style: TextStyle(fontSize: 10.5, color: palette.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, SensorProfile profile) {
    final palette = context.palette;
    final selected = profile.id == widget.selected.id;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _choose(profile),
        borderRadius: BorderRadius.circular(10),
        hoverColor: palette.surface,
        child: Container(
          height: _itemHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? palette.indicator : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? palette.accent : palette.ink,
                      ),
                    ),
                    Text(
                      '${profile.category} · '
                      '${sensorTypeOf(profile.name, profile.category)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: palette.muted),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFA6E22E),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Terpilih',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: palette.onAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SensorIcon(SensorGlyph.check, size: 15, color: palette.accent),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
