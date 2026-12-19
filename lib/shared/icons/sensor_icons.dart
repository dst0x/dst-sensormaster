import 'package:flutter/material.dart';

// Ikon garis tipis digambar sendiri, gaya konsisten seperti
// Flaticon/UIcons: stroke 1.6 pada grid 24, ujung membulat,
// tanpa isi. Satu glyph per kategori/tipe/parameter/tab.
enum SensorGlyph {
  weather,
  soil,
  water,
  level,
  gas,
  flow,
  chip,
  target,
  thermo,
  drop,
  gauge,
  wind,
  rain,
  compass,
  sliders,
  radar,
  plug,
  leaf,
  molecule,
  sun,
  catalog,
  search,
  check,
  chevronDown,
}

SensorGlyph glyphForCategory(String category) => switch (category) {
  'Cuaca' => SensorGlyph.weather,
  'Tanah' => SensorGlyph.soil,
  'Kualitas Air' => SensorGlyph.water,
  'Level Air' => SensorGlyph.level,
  'Gas/Udara' => SensorGlyph.gas,
  'Flow' => SensorGlyph.flow,
  _ => SensorGlyph.chip,
};

SensorGlyph glyphForType(String type) {
  final t = type.toLowerCase();
  if (t.contains('rain')) return SensorGlyph.rain;
  if (t.contains('angin')) return SensorGlyph.wind;
  if (t.contains('radiasi')) return SensorGlyph.sun;
  if (t.contains('soil') || t.contains('npk') || t.contains('tanah')) {
    return SensorGlyph.soil;
  }
  if (t.contains('ph') || t.contains('do') || t.contains('orp')) {
    return SensorGlyph.drop;
  }
  if (t.contains('radar') || t.contains('ultrasonik')) {
    return SensorGlyph.radar;
  }
  if (t.contains('flow')) return SensorGlyph.flow;
  if (t.contains('gas') || t.contains('co2') || t.contains('voc')) {
    return SensorGlyph.molecule;
  }
  if (t.contains('suhu')) return SensorGlyph.thermo;
  if (t.contains('klorofil')) return SensorGlyph.leaf;
  return SensorGlyph.gauge;
}

SensorGlyph glyphForParameter(String name, String unit) {
  final n = name.toLowerCase();
  if (n.contains('temp') || n.contains('suhu') || unit == '°C') {
    return SensorGlyph.thermo;
  }
  if (n.contains('wind') || n.contains('angin')) return SensorGlyph.wind;
  if (n.contains('rain') || n.contains('hujan')) return SensorGlyph.rain;
  if (n.contains('direction') || n.contains('arah')) {
    return SensorGlyph.compass;
  }
  if (n.contains('ph') || n.contains('moisture') || n.contains('vwc')) {
    return SensorGlyph.drop;
  }
  if (n.contains('level') || n.contains('depth')) return SensorGlyph.level;
  if (n.contains('flow') || n.contains('debit')) return SensorGlyph.flow;
  if (n.contains('epsilon') || n.contains('ec') || n.contains('tds')) {
    return SensorGlyph.gauge;
  }
  return SensorGlyph.gauge;
}

class SensorIcon extends StatelessWidget {
  final SensorGlyph glyph;
  final double size;
  final Color? color;
  const SensorIcon(this.glyph, {super.key, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GlyphPainter(
        glyph,
        color ?? IconTheme.of(context).color ?? Colors.black,
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  final SensorGlyph glyph;
  final Color color;
  _GlyphPainter(this.glyph, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.scale(s);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    void circle(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, paint);
    void path(List<Offset> points, {bool close = false}) {
      final p = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        p.lineTo(point.dx, point.dy);
      }
      if (close) p.close();
      canvas.drawPath(p, paint);
    }

    switch (glyph) {
      case SensorGlyph.weather:
        line(12, 21, 12, 9);
        circle(12, 6, 3);
        line(5, 21, 19, 21);
        line(12, 13, 7, 10);
        line(12, 16, 17, 13);
      case SensorGlyph.soil:
        line(12, 3, 12, 13);
        path([const Offset(8, 9), const Offset(12, 13), const Offset(16, 9)]);
        path([
          const Offset(4, 17),
          const Offset(9, 15),
          const Offset(14, 17),
          const Offset(20, 15),
        ]);
        line(4, 21, 20, 21);
      case SensorGlyph.water:
      case SensorGlyph.drop:
        path([
          const Offset(12, 3),
          const Offset(17, 11),
          const Offset(17, 15),
          const Offset(12, 20),
          const Offset(7, 15),
          const Offset(7, 11),
        ], close: true);
        path([
          const Offset(9.5, 15),
          const Offset(12, 13.5),
          const Offset(14.5, 15),
        ]);
      case SensorGlyph.level:
        path([
          const Offset(5, 4),
          const Offset(5, 20),
          const Offset(19, 20),
          const Offset(19, 4),
        ]);
        path([
          const Offset(5, 13),
          const Offset(10, 11),
          const Offset(14, 13),
          const Offset(19, 11),
        ]);
        line(12, 4, 12, 9);
      case SensorGlyph.gas:
      case SensorGlyph.molecule:
        circle(7, 8, 3);
        circle(17, 7, 2.4);
        circle(13, 17, 3.4);
        line(9.5, 9.5, 14.5, 8);
        line(8.5, 10.5, 11, 14.5);
        line(16, 9.5, 14.5, 14);
      case SensorGlyph.flow:
        circle(12, 12, 8);
        path([
          const Offset(8, 12),
          const Offset(12, 9),
          const Offset(16, 12),
          const Offset(12, 15),
        ], close: true);
        circle(12, 12, 1.2);
      case SensorGlyph.chip:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(7, 7, 10, 10),
            const Radius.circular(2),
          ),
          paint,
        );
        for (final x in [9.5, 12.0, 14.5]) {
          line(x, 3, x, 7);
          line(x, 17, x, 21);
          line(3, x, 7, x);
          line(17, x, 21, x);
        }
        circle(12, 12, 2);
      case SensorGlyph.target:
        circle(12, 12, 8);
        circle(12, 12, 4.5);
        circle(12, 12, 1.2);
      case SensorGlyph.thermo:
        line(10, 4, 14, 4);
        path([
          const Offset(10, 4),
          const Offset(10, 15),
          const Offset(14, 15),
          const Offset(14, 4),
        ]);
        circle(12, 17.5, 3.5);
      case SensorGlyph.gauge:
        path([
          const Offset(4, 17),
          const Offset(6, 9),
          const Offset(12, 6),
          const Offset(18, 9),
          const Offset(20, 17),
        ]);
        line(12, 15, 16, 10);
        circle(12, 15, 1.4);
      case SensorGlyph.wind:
        path([
          const Offset(3, 9),
          const Offset(14, 9),
          const Offset(17, 6.5),
          const Offset(17, 11),
        ]);
        path([
          const Offset(3, 14),
          const Offset(17, 14),
          const Offset(20, 11.5),
          const Offset(20, 16),
        ]);
        line(3, 19, 10, 19);
      case SensorGlyph.rain:
        path([
          const Offset(7, 15),
          const Offset(6, 10),
          const Offset(10, 7),
          const Offset(14, 7),
          const Offset(18, 10),
          const Offset(17, 15),
        ], close: true);
        line(8, 18, 7, 21);
        line(12, 18, 11, 21);
        line(16, 18, 15, 21);
      case SensorGlyph.compass:
        circle(12, 12, 8.5);
        path([
          const Offset(15.5, 8.5),
          const Offset(13, 13),
          const Offset(8.5, 15.5),
          const Offset(11, 11),
        ], close: true);
      case SensorGlyph.sliders:
        line(5, 7, 19, 7);
        circle(9, 7, 2.2);
        line(5, 12, 19, 12);
        circle(15, 12, 2.2);
        line(5, 17, 19, 17);
        circle(8, 17, 2.2);
      case SensorGlyph.radar:
        circle(12, 12, 2);
        path([const Offset(7, 17), const Offset(5, 12), const Offset(7, 7)]);
        path([const Offset(17, 7), const Offset(19, 12), const Offset(17, 17)]);
        path([
          const Offset(4.5, 19.5),
          const Offset(2.5, 12),
          const Offset(4.5, 4.5),
        ]);
        path([
          const Offset(19.5, 4.5),
          const Offset(21.5, 12),
          const Offset(19.5, 19.5),
        ]);
      case SensorGlyph.plug:
        line(9, 3, 9, 8);
        line(15, 3, 15, 8);
        path([
          const Offset(6, 8),
          const Offset(18, 8),
          const Offset(18, 13),
          const Offset(12, 17),
          const Offset(6, 13),
        ], close: true);
        line(12, 17, 12, 21);
      case SensorGlyph.leaf:
        path([
          const Offset(5, 19),
          const Offset(5, 10),
          const Offset(10, 5),
          const Offset(19, 5),
          const Offset(19, 14),
          const Offset(14, 19),
        ], close: true);
        path([const Offset(5, 19), const Offset(12, 12), const Offset(16, 8)]);
      case SensorGlyph.sun:
        circle(12, 12, 4);
        for (final d in [
          (12.0, 2.0, 12.0, 5.0),
          (12.0, 19.0, 12.0, 22.0),
          (2.0, 12.0, 5.0, 12.0),
          (19.0, 12.0, 22.0, 12.0),
          (5.0, 5.0, 7.0, 7.0),
          (17.0, 17.0, 19.0, 19.0),
          (19.0, 5.0, 17.0, 7.0),
          (7.0, 17.0, 5.0, 19.0),
        ]) {
          line(d.$1, d.$2, d.$3, d.$4);
        }
      case SensorGlyph.search:
        circle(11, 11, 7);
        line(20, 20, 16.5, 16.5);
      case SensorGlyph.check:
        path([
          const Offset(4.5, 12.5),
          const Offset(9.5, 17.5),
          const Offset(19.5, 6.5),
        ]);
      case SensorGlyph.chevronDown:
        path([const Offset(6, 9), const Offset(12, 15), const Offset(18, 9)]);
      case SensorGlyph.catalog:
        path([
          const Offset(5, 4),
          const Offset(19, 4),
          const Offset(19, 20),
          const Offset(5, 20),
        ], close: true);
        line(9, 4, 9, 20);
        line(12, 8, 16, 8);
        line(12, 12, 16, 12);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}
