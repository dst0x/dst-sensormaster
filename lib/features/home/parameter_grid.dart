import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/shared/icons/sensor_icons.dart';

// Panel profil sensor gaya grid instrumen padat (desain 02):
// header ringkas, tile parameter rapat, lalu strip register.
// Nilai yang tampil sudah dikonversi; hex mentah ada di debug.
class ParameterGrid extends StatefulWidget {
  final SensorProfile profile;
  final ValueListenable<Map<String, double>> readings;
  final bool connected;
  final bool simulation;
  final int slaveId;
  final String settingsLabel;
  final VoidCallback? onConfigure;
  final bool showOptional;
  final VoidCallback? onToggleOptional;
  // Bila diisi, hanya parameter ini yang jadi tile (kolom tengah
  // desain 02 menampilkan parameter utama saja).
  final List<SensorParameter>? shownParameters;

  const ParameterGrid({
    super.key,
    required this.profile,
    required this.readings,
    this.connected = false,
    this.simulation = false,
    this.slaveId = 1,
    this.settingsLabel = '9600 8N1',
    this.onConfigure,
    this.showOptional = false,
    this.onToggleOptional,
    this.shownParameters,
  });

  @override
  State<ParameterGrid> createState() => _ParameterGridState();
}

class _ParameterGridState extends State<ParameterGrid> {
  // Riwayat pendek per parameter untuk sparkline. Cukup 24 titik:
  // polling 1 detik, jadi sekitar setengah menit terakhir.
  static const _historyLimit = 24;
  final Map<String, List<double>> _history = {};

  @override
  void initState() {
    super.initState();
    widget.readings.addListener(_recordReadings);
    _recordReadings();
  }

  @override
  void didUpdateWidget(ParameterGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.readings != widget.readings) {
      oldWidget.readings.removeListener(_recordReadings);
      widget.readings.addListener(_recordReadings);
    }
    if (oldWidget.profile.id != widget.profile.id) _history.clear();
  }

  @override
  void dispose() {
    widget.readings.removeListener(_recordReadings);
    super.dispose();
  }

  // Listener ini terdaftar sebelum ValueListenableBuilder di build,
  // jadi sparkline sudah ikut nilai terbaru saat grid rebuild.
  void _recordReadings() {
    for (final entry in widget.readings.value.entries) {
      final points = _history.putIfAbsent(entry.key, () => []);
      points.add(entry.value);
      if (points.length > _historyLimit) points.removeAt(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Hanya panel ini yang rebuild saat nilai polling berubah,
    // bukan seluruh halaman.
    return ValueListenableBuilder<Map<String, double>>(
      valueListenable: widget.readings,
      builder: (context, values, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          if (widget.profile.parameters.any((p) => p.optional)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Parameter opsional'),
                selected: widget.showOptional,
                onSelected: widget.onToggleOptional == null
                    ? null
                    : (_) => widget.onToggleOptional!(),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _grid(context, values),
          const SizedBox(height: 9),
          _registerStrip(context),
          if (widget.onConfigure != null) ...[
            const SizedBox(height: 9),
            _configStrip(context),
          ],
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final palette = context.palette;
    final status = widget.connected
        ? (widget.simulation ? 'Simulasi' : 'Terhubung')
        : 'Terputus';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: palette.indicator,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: palette.border),
          ),
          child: Center(
            child: SensorIcon(
              glyphForCategory(widget.profile.category),
              size: 19,
              color: palette.accent,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.profile.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${widget.profile.category} · '
                'FC${widget.profile.function.toString().padLeft(2, '0')} · '
                'Slave ${widget.slaveId} · ${widget.settingsLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: palette.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.connected
                      ? const Color(0xFFA6E22E)
                      : palette.muted,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                status,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _grid(BuildContext context, Map<String, double> values) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 900
            ? 4
            : constraints.maxWidth > 560
            ? 3
            : 2;
        final visibleParameters =
            widget.shownParameters ??
            widget.profile.parameters
                .where(
                  (parameter) => widget.showOptional || !parameter.optional,
                )
                .toList();
        final tiles = <Widget>[
          for (var i = 0; i < visibleParameters.length; i++)
            _parameterTile(
              context,
              visibleParameters[i],
              values,
              primary: i == 0,
            ),
          _metaTile(
            context,
            label: 'Status',
            value: widget.connected ? 'Terhubung' : 'Terputus',
            sub: widget.connected ? 'POLLING AKTIF' : 'POLLING BERHENTI',
            accentValue: widget.connected,
          ),
          _metaTile(
            context,
            label: 'Slave ID',
            value: '${widget.slaveId}',
            sub: 'ALAMAT UNIT',
          ),
          _metaTile(
            context,
            label: 'Baudrate',
            value: widget.settingsLabel.split(' ').first,
            sub: widget.settingsLabel.split(' ').last,
          ),
        ];
        // Wrap terukur, bukan GridView di dalam ListView: tinggi
        // tile pasti dan tidak ada celah kosong di bawah grid.
        final tileWidth = (constraints.maxWidth - (columns - 1) * 9) / columns;
        // Di desktop tile dibatasi tingginya; mengikuti lebar
        // kolom membuatnya besar dan kosong.
        final tileHeight = columns == 2
            ? tileWidth / 1.42
            : math.min(tileWidth / 1.65, 116.0);
        return Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            for (final tile in tiles)
              SizedBox(width: tileWidth, height: tileHeight, child: tile),
          ],
        );
      },
    );
  }

  BoxDecoration _tileDecoration(BuildContext context, {bool primary = false}) {
    final palette = context.palette;
    return BoxDecoration(
      color: primary ? palette.indicator : palette.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: primary
            ? palette.accent.withValues(alpha: 0.45)
            : palette.border,
      ),
    );
  }

  Widget _tileLabel(BuildContext context, String label) {
    return Text(
      label.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: context.palette.muted,
      ),
    );
  }

  Widget _parameterTile(
    BuildContext context,
    SensorParameter parameter,
    Map<String, double> values, {
    required bool primary,
  }) {
    final palette = context.palette;
    final reading = values[parameter.name];
    final registerHex = parameter.address
        .toRadixString(16)
        .padLeft(4, '0')
        .toUpperCase();
    return Container(
      decoration: _tileDecoration(context, primary: primary),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SensorIcon(
                glyphForParameter(parameter.name, parameter.unit),
                size: 14,
                color: palette.accent,
              ),
              const SizedBox(width: 5),
              Expanded(child: _tileLabel(context, parameter.name)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  reading == null
                      ? '—'
                      : reading.toStringAsFixed(parameter.decimals),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace',
                    letterSpacing: -0.5,
                    color: primary ? palette.accent : palette.ink,
                  ),
                ),
              ),
              if (parameter.unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  parameter.unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.accent,
                  ),
                ),
              ],
            ],
          ),
          const Spacer(),
          _Sparkline(
            points: _history[parameter.name] ?? const [],
            color: primary ? palette.accent : palette.muted,
            baselineColor: palette.border,
          ),
          const SizedBox(height: 5),
          Text(
            parameter.scale != 1
                ? 'REG 0x$registerHex · ×${parameter.scale}'
                : 'REG 0x$registerHex · ${parameter.type.label}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaTile(
    BuildContext context, {
    required String label,
    required String value,
    required String sub,
    bool accentValue = false,
  }) {
    final palette = context.palette;
    return Container(
      decoration: _tileDecoration(context),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _tileLabel(context, label),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: accentValue ? 17 : 22,
              fontWeight: FontWeight.w600,
              fontFamily: accentValue ? null : 'monospace',
              letterSpacing: -0.5,
              color: accentValue ? palette.accent : palette.ink,
            ),
          ),
          const Spacer(),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              color: palette.muted,
            ),
          ),
        ],
      ),
    );
  }

  String get _registerRange {
    final parameters = widget.profile.parameters;
    if (parameters.isEmpty) return '—';
    final start = parameters.map((p) => p.address).reduce(math.min);
    final end = parameters
        .map((p) => p.address + p.type.registerCount - 1)
        .reduce(math.max);
    String hex(int address) =>
        '0x${address.toRadixString(16).padLeft(4, '0').toUpperCase()}';
    return start == end ? hex(start) : '${hex(start)}–${hex(end)}';
  }

  Widget _strip(
    BuildContext context, {
    required String label,
    required String sub,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    final palette = context.palette;
    final content = Container(
      decoration: _tileDecoration(context),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _tileLabel(context, label),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: palette.muted,
                  ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: content,
    );
  }

  Widget _registerStrip(BuildContext context) {
    return _strip(
      context,
      label: 'Rentang Register',
      sub: widget.profile.function == 4 ? 'INPUT REGISTER' : 'HOLDING REGISTER',
      trailing: Text(
        _registerRange,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
          color: context.palette.ink,
        ),
      ),
    );
  }

  Widget _configStrip(BuildContext context) {
    return _strip(
      context,
      label: 'Konfigurasi',
      sub: 'SLAVE · BAUD · PARITY · STOP BIT',
      onTap: widget.onConfigure,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Ubah',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.palette.accent,
            ),
          ),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right, size: 18, color: context.palette.accent),
        ],
      ),
    );
  }
}

// Garis tren mini tanpa sumbu; tujuannya cuma melihat nilai
// bergerak naik atau turun sekilas.
class _Sparkline extends StatelessWidget {
  final List<double> points;
  final Color color;
  final Color baselineColor;

  const _Sparkline({
    required this.points,
    required this.color,
    required this.baselineColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(points, color, baselineColor),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;
  final Color baselineColor;

  const _SparklinePainter(this.points, this.color, this.baselineColor);

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      baseline,
    );
    if (points.length < 2) return;
    final minValue = points.reduce(math.min);
    final maxValue = points.reduce(math.max);
    final span = maxValue - minValue;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      // Nilai datar digambar di tengah, bukan menempel garis bawah.
      final normalized = span == 0 ? 0.5 : (points[i] - minValue) / span;
      final y = 2 + (size.height - 5) * (1 - normalized);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.85)
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
