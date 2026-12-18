import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';
import 'package:sensor_modbus/shared/widgets/chip_scroll_row.dart';
import 'package:sensor_modbus/shared/widgets/serial_setting_fields.dart';

// Pilihan profil, port, dan setting serial sebelum menghubungkan.
// State-nya dipegang HomePage; kartu ini hanya menampilkan dan
// meneruskan perubahan.
class ConnectionCard extends StatefulWidget {
  final List<SensorProfile> profiles;
  final SensorProfile profile;
  final void Function(SensorProfile) onProfileChanged;
  final bool simulation;
  final void Function(bool)? onSimulationChanged;
  final List<String> ports;
  final String? selectedPort;
  final void Function(String?) onPortChanged;
  final int slaveId;
  final void Function(int) onSlaveIdChanged;
  final SerialSettings settings;
  final void Function(SerialSettings) onSettingsChanged;
  final bool connected;
  final VoidCallback? onConnectToggle;
  final VoidCallback onRefreshPorts;
  final String statusText;
  final ValueListenable<DateTime?> lastReadAt;

  const ConnectionCard({
    super.key,
    required this.profiles,
    required this.profile,
    required this.onProfileChanged,
    required this.simulation,
    required this.onSimulationChanged,
    required this.ports,
    required this.selectedPort,
    required this.onPortChanged,
    required this.slaveId,
    required this.onSlaveIdChanged,
    required this.settings,
    required this.onSettingsChanged,
    required this.connected,
    required this.onConnectToggle,
    required this.onRefreshPorts,
    required this.statusText,
    required this.lastReadAt,
  });

  @override
  State<ConnectionCard> createState() => _ConnectionCardState();
}

class _ConnectionCardState extends State<ConnectionCard> {
  // Item dropdown 173 profil dibangun sekali, bukan tiap rebuild.
  String? _slaveIdError;
  bool _noteExpanded = false;
  String? _category;
  String? _type;
  List<DropdownMenuItem<SensorProfile>>? _profileItems;
  List<SensorProfile>? _profileItemsSource;

  String get _activeCategory => _category ?? widget.profile.category;
  String get _activeType =>
      _type ?? sensorTypeOf(widget.profile.name, widget.profile.category);
  List<SensorProfile> get _filteredProfiles =>
      profilesIn(widget.profiles, _activeCategory, _activeType);

  List<DropdownMenuItem<SensorProfile>> get _items {
    final filtered = _filteredProfiles;
    if (!identical(_profileItemsSource, filtered)) {
      _profileItemsSource = filtered;
      _profileItems = [
        for (final candidate in filtered)
          DropdownMenuItem(
            value: candidate,
            child: Text(
              candidate.sku.isEmpty
                  ? candidate.name
                  : '${candidate.name} · ${candidate.sku}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ];
    }
    return _profileItems!;
  }

  @override
  void didUpdateWidget(ConnectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) _noteExpanded = false;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cable_outlined,
                  size: 18,
                  color: context.palette.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  'Koneksi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.palette.ink,
                  ),
                ),
                const Spacer(),
                const Text('Simulasi', style: const TextStyle(fontSize: 13)),
                Switch(
                  value: widget.simulation,
                  activeThumbColor: context.palette.accent,
                  onChanged: widget.onSimulationChanged,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ChipScrollRow(
              children: [
                for (final category in categoriesOf(widget.profiles))
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: SensorIcon(
                      glyphForCategory(category),
                      size: 14,
                      color: context.palette.accent,
                    ),
                    label: Text(category, style: const TextStyle(fontSize: 11)),
                    selected: _activeCategory == category,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) {
                      final types = typesOf(widget.profiles, category);
                      setState(() {
                        _category = category;
                        _type = types.isEmpty ? null : types.first;
                        _profileItemsSource = null;
                      });
                      final first = _filteredProfiles;
                      if (first.isNotEmpty) {
                        widget.onProfileChanged(first.first);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ChipScrollRow(
              children: [
                for (final type in typesOf(widget.profiles, _activeCategory))
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: SensorIcon(
                      glyphForType(type),
                      size: 14,
                      color: context.palette.accent,
                    ),
                    label: Text(type, style: const TextStyle(fontSize: 11)),
                    selected: _activeType == type,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) {
                      setState(() {
                        _type = type;
                        _profileItemsSource = null;
                      });
                      final first = _filteredProfiles;
                      if (first.isNotEmpty) {
                        widget.onProfileChanged(first.first);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<SensorProfile>(
              key: ValueKey(
                'profile-$_activeCategory-$_activeType-${widget.profile.id}',
              ),
              initialValue: _filteredProfiles.contains(widget.profile)
                  ? widget.profile
                  : (_filteredProfiles.isEmpty
                        ? null
                        : _filteredProfiles.first),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Profil sensor'),
              items: _items,
              onChanged: (selected) {
                if (selected != null) widget.onProfileChanged(selected);
              },
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.profile.verify.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: widget.profile.verify == VerifyStatus.belum
                          ? context.palette.accent
                          : context.palette.muted,
                    ),
                  ),
                ),
                if (widget.profile.note.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        setState(() => _noteExpanded = !_noteExpanded),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _noteExpanded ? 'Sembunyikan' : 'Detail sumber',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
            if (widget.profile.note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                widget.profile.note,
                maxLines: _noteExpanded ? null : 1,
                overflow: _noteExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: context.palette.muted),
              ),
            ],
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                // Kolom kiri desktop sempit: field menyesuaikan
                // lebar kartu, tidak meluber keluar.
                final narrow = constraints.maxWidth < 520;
                final half = (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: narrow ? constraints.maxWidth : 210,
                      child: DropdownButtonFormField<String>(
                        initialValue: widget.selectedPort,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: widget.simulation
                              ? 'Port'
                              : 'Port serial / USB',
                        ),
                        items: widget.ports
                            .map(
                              (port) => DropdownMenuItem(
                                value: port,
                                child: Text(port),
                              ),
                            )
                            .toList(),
                        onChanged: widget.onPortChanged,
                      ),
                    ),
                    SizedBox(
                      width: narrow ? half : 110,
                      child: TextFormField(
                        key: ValueKey('slave-${widget.slaveId}'),
                        initialValue: '${widget.slaveId}',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Slave ID (0-255)',
                          errorText: _slaveIdError,
                        ),
                        onChanged: (text) {
                          final parsed = int.tryParse(text);
                          final valid =
                              parsed != null && parsed >= 0 && parsed <= 255;
                          setState(
                            () => _slaveIdError = valid ? null : 'Harus 0-255',
                          );
                          if (valid) widget.onSlaveIdChanged(parsed);
                        },
                      ),
                    ),
                    SizedBox(
                      width: narrow ? half : 130,
                      child: BaudRateField(
                        baudRate: widget.settings.baudRate,
                        label: 'Baud rate',
                        onChanged: (rate) => widget.onSettingsChanged(
                          SerialSettings(
                            rate,
                            widget.settings.parity,
                            widget.settings.stopBits,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: narrow ? half : 110,
                      child: ParityField(
                        parity: widget.settings.parity,
                        label: 'Parity',
                        onChanged: (parity) => widget.onSettingsChanged(
                          SerialSettings(
                            widget.settings.baudRate,
                            parity,
                            widget.settings.stopBits,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: narrow ? half : 110,
                      child: StopBitsField(
                        stopBits: widget.settings.stopBits,
                        label: 'Stop bit',
                        onChanged: (stopBits) => widget.onSettingsChanged(
                          SerialSettings(
                            widget.settings.baudRate,
                            widget.settings.parity,
                            stopBits,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: widget.onConnectToggle,
                    icon: Icon(
                      widget.connected
                          ? Icons.link_off_outlined
                          : Icons.link_outlined,
                      size: 18,
                    ),
                    label: Text(widget.connected ? 'Putuskan' : 'Hubungkan'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onRefreshPorts,
                    icon: const Icon(Icons.refresh_outlined, size: 18),
                    label: const Text(
                      'Muat ulang port',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              widget.statusText,
              style: TextStyle(fontSize: 13, color: context.palette.muted),
            ),
            ValueListenableBuilder<DateTime?>(
              valueListenable: widget.lastReadAt,
              builder: (context, lastRead, _) => lastRead == null
                  ? const SizedBox.shrink()
                  : Text(
                      'Terakhir dibaca '
                      '${lastRead.toString().substring(11, 19)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
