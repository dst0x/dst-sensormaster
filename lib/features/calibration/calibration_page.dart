import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/calibration.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_hierarchy.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';

// Tab Kalibrasi: hierarki Kategori -> Tipe -> Profil, field
// kalibrasi register (hanya yang terverifikasi boleh ditulis),
// kalkulator kurva tanah MEC10 dan dua titik kualitas air lokal.
class CalibrationPage extends StatefulWidget {
  final List<SensorProfile> profiles;
  final SensorProfile profile;
  final void Function(SensorProfile) onProfileChanged;
  final bool connected;
  final Future<List<int>> Function(CalibrationField) onReadField;
  final Future<void> Function(CalibrationField, List<int>) onWriteField;

  const CalibrationPage({
    super.key,
    required this.profiles,
    required this.profile,
    required this.onProfileChanged,
    required this.connected,
    required this.onReadField,
    required this.onWriteField,
  });

  @override
  State<CalibrationPage> createState() => _CalibrationPageState();
}

class _CalibrationPageState extends State<CalibrationPage> {
  String _category = 'Tanah';
  String? _type;
  final Map<String, List<int>> _currentValues = {};
  final Map<String, TextEditingController> _writeInputs = {};
  String _channel = 'PH';
  final _ad1 = TextEditingController(text: '0');
  final _cal1 = TextEditingController(text: '4');
  final _ad2 = TextEditingController(text: '1000');
  final _cal2 = TextEditingController(text: '7');
  final _adNow = TextEditingController(text: '500');
  final _epsilon = TextEditingController(text: '30');
  String _soilType = 'MINERAL';
  String _message = '';

  @override
  void initState() {
    super.initState();
    _category = widget.profile.category;
    _type = sensorTypeOf(widget.profile.name, widget.profile.category);
  }

  @override
  void dispose() {
    for (final controller in _writeInputs.values) {
      controller.dispose();
    }
    for (final controller in [_ad1, _cal1, _ad2, _cal2, _adNow, _epsilon]) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _inputFor(CalibrationField field) =>
      _writeInputs.putIfAbsent(field.name, TextEditingController.new);

  void _pickCategory(String category) {
    final types = typesOf(widget.profiles, category);
    setState(() {
      _category = category;
      _type = types.isEmpty ? null : types.first;
    });
    final profiles = _type == null
        ? const <SensorProfile>[]
        : profilesIn(widget.profiles, category, _type!);
    if (profiles.isNotEmpty) widget.onProfileChanged(profiles.first);
  }

  void _pickType(String type) {
    setState(() => _type = type);
    final profiles = profilesIn(widget.profiles, _category, type);
    if (profiles.isNotEmpty) widget.onProfileChanged(profiles.first);
  }

  Future<void> _read(CalibrationField field) async {
    try {
      final values = await widget.onReadField(field);
      setState(() {
        _currentValues[field.name] = values;
        _message = '${field.name}: ${values.join(', ')}';
      });
    } catch (error) {
      setState(() => _message = 'Baca ${field.name} gagal: $error');
    }
  }

  Future<void> _write(CalibrationField field) async {
    final raw = _inputFor(field).text.trim();
    final values = raw
        .split(RegExp(r'[,\s]+'))
        .where((part) => part.isNotEmpty)
        .map(
          (part) => int.tryParse(part, radix: part.startsWith('0x') ? 16 : 10),
        )
        .toList();
    if (values.isEmpty || values.any((v) => v == null || v < 0 || v > 65535)) {
      setState(() => _message = 'Nilai tulis harus angka register 0-65535.');
      return;
    }
    final newValues = values.cast<int>();
    final oldValues = _currentValues[field.name];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tulis kalibrasi?'),
        content: Text(
          '${field.name} (${field.addressLabel})\n'
          'Nilai lama: ${oldValues?.join(', ') ?? 'belum dibaca'}\n'
          'Nilai baru: ${newValues.join(', ')}\n\n'
          'Penulisan memakai ${newValues.length == 1 ? 'FC06' : 'FC16'} '
          'dan tercatat di debug frame.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Tulis'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.onWriteField(field, newValues);
      setState(() {
        _currentValues[field.name] = newValues;
        _message = '${field.name} tertulis: ${newValues.join(', ')}';
      });
    } catch (error) {
      setState(() => _message = 'Tulis ${field.name} gagal: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1150) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _hierarchyCard()),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: _fieldsCard()),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: _calculatorCard()),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
          children: [
            _hierarchyCard(),
            const SizedBox(height: 12),
            _fieldsCard(),
            const SizedBox(height: 12),
            _calculatorCard(),
          ],
        );
      },
    );
  }

  Widget _cardTitle(SensorGlyph glyph, String title) {
    return Row(
      children: [
        SensorIcon(glyph, size: 18, color: context.palette.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: context.palette.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _hierarchyCard() {
    final categories = categoriesOf(widget.profiles);
    final types = typesOf(widget.profiles, _category);
    final profiles = _type == null
        ? const <SensorProfile>[]
        : profilesIn(widget.profiles, _category, _type!);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle(SensorGlyph.catalog, 'Kategori sensor'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in categories)
                  ChoiceChip(
                    avatar: SensorIcon(
                      glyphForCategory(category),
                      size: 15,
                      color: context.palette.accent,
                    ),
                    label: Text(category, style: const TextStyle(fontSize: 12)),
                    selected: _category == category,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) => _pickCategory(category),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _cardTitle(SensorGlyph.gauge, 'Tipe sensor'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in types)
                  ChoiceChip(
                    avatar: SensorIcon(
                      glyphForType(type),
                      size: 15,
                      color: context.palette.accent,
                    ),
                    label: Text(type, style: const TextStyle(fontSize: 12)),
                    selected: _type == type,
                    selectedColor: context.palette.indicator,
                    side: BorderSide(color: context.palette.border),
                    onSelected: (_) => _pickType(type),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<SensorProfile>(
              key: ValueKey('calib-${widget.profile.id}-$_category-$_type'),
              initialValue: profiles.contains(widget.profile)
                  ? widget.profile
                  : (profiles.isEmpty ? null : profiles.first),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Profil'),
              items: [
                for (final profile in profiles)
                  DropdownMenuItem(
                    value: profile,
                    child: Text(
                      profile.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
              ],
              onChanged: (selected) {
                if (selected != null) widget.onProfileChanged(selected);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, bool ok) {
    return Chip(
      visualDensity: VisualDensity.compact,
      backgroundColor: ok
          ? context.palette.indicator
          : context.palette.surfaceMuted,
      side: BorderSide(color: context.palette.border),
      label: Text(text, style: const TextStyle(fontSize: 11)),
    );
  }

  Widget _fieldsCard() {
    final fields = calibrationFieldsFor(widget.profile);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle(SensorGlyph.target, 'Kalibrasi ${widget.profile.name}'),
            const SizedBox(height: 6),
            Text(
              widget.connected
                  ? 'Terhubung. Baca dulu, lalu tulis dengan konfirmasi.'
                  : 'Belum terhubung: hubungkan sensor di tab Baca Sensor. '
                        'Kalkulator lokal tetap bisa dipakai.',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
            const SizedBox(height: 12),
            if (fields.isEmpty)
              Text(
                'Profil ini belum punya definisi register kalibrasi '
                'terverifikasi. Tidak ada alamat tebakan yang ditawarkan.',
                style: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            for (final field in fields) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: context.palette.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            field.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        _badge(
                          field.verified
                              ? 'Terverifikasi'
                              : 'Belum terverifikasi',
                          field.verified,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${field.addressLabel} · ${field.registerCount} register'
                      '${field.note.isEmpty ? '' : ' · ${field.note}'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                    if (_currentValues[field.name] != null)
                      Text(
                        'Nilai sekarang: '
                        '${_currentValues[field.name]!.join(', ')}',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.palette.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _inputFor(field),
                            enabled: field.writable,
                            decoration: InputDecoration(
                              labelText: field.writable
                                  ? 'Nilai baru (desimal/0x)'
                                  : 'Tulis nonaktif',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: field.readable && widget.connected
                              ? () => _read(field)
                              : null,
                          child: const Text('Baca'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: field.writable && widget.connected
                              ? () => _write(field)
                              : null,
                          child: const Text('Tulis'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_message.isNotEmpty)
              Text(
                _message,
                style: TextStyle(fontSize: 13, color: context.palette.ink),
              ),
          ],
        ),
      ),
    );
  }

  Widget _numberField(
    String label,
    TextEditingController controller, {
    bool enabled = true,
  }) {
    return SizedBox(
      width: 118,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  double _num(TextEditingController controller) =>
      double.tryParse(controller.text.replaceAll(',', '.')) ?? 0;

  Widget _calculatorCard() {
    final isSoil =
        widget.profile.id == 'soil-mec10' || widget.profile.category == 'Tanah';
    final epsilon = _num(_epsilon);
    final soil = soilVwc(epsilon);
    final twoPoint = TwoPointCalibration(
      _num(_ad1),
      _num(_cal1),
      _num(_ad2),
      _num(_cal2),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cardTitle(
              isSoil ? SensorGlyph.soil : SensorGlyph.sliders,
              isSoil
                  ? 'Kurva tanah MEC10 (lokal)'
                  : 'Dua titik kualitas air (lokal)',
            ),
            const SizedBox(height: 6),
            Text(
              'Hasil lokal saja, tidak ditulis ke sensor dan tidak '
              'mengubah pembacaan tampil.',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
            const SizedBox(height: 12),
            if (isSoil) ...[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 150,
                    child: DropdownButtonFormField<String>(
                      initialValue: _soilType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Soil Type',
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'MINERAL',
                          child: Text('MINERAL'),
                        ),
                        DropdownMenuItem(
                          value: 'ORGANIK',
                          child: Text('ORGANIK'),
                        ),
                        DropdownMenuItem(
                          value: 'KUSTOM',
                          child: Text('KUSTOM'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _soilType = value ?? 'MINERAL'),
                    ),
                  ),
                  _numberField('Epsilon', _epsilon),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Segmen ${soil.segment} · VWC '
                '${soil.vwc.toStringAsFixed(1).replaceAll('.', ',')}%',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: context.palette.accent,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < defaultSoilSegments.length; i++)
                Text(
                  'Segmen $i: epsilon '
                  '${defaultSoilSegments[i].epsilonMin}-'
                  '${defaultSoilSegments[i].epsilonMax}, '
                  'A0-A3 ${defaultSoilSegments[i].coefficients.join(', ')}',
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
              const SizedBox(height: 8),
              _badge('Belum terverifikasi', false),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final channel in waterQualityChannels)
                    ChoiceChip(
                      label: Text(
                        channel,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _channel == channel,
                      selectedColor: context.palette.indicator,
                      side: BorderSide(color: context.palette.border),
                      onSelected: (_) => setState(() => _channel = channel),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _numberField('AD1', _ad1),
                  _numberField('CAL1', _cal1),
                  _numberField('AD2', _ad2),
                  _numberField('CAL2', _cal2),
                  _numberField('AD sekarang', _adNow),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                twoPoint.factor == null
                    ? 'AD1 dan AD2 tidak boleh sama.'
                    : 'Kanal $_channel · Factor '
                          '${twoPoint.factor!.toStringAsFixed(5)} · '
                          'Deviation '
                          '${twoPoint.deviation!.toStringAsFixed(3)} · '
                          'Terkoreksi '
                          '${twoPoint.corrected(_num(_adNow))!.toStringAsFixed(3)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.palette.accent,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
