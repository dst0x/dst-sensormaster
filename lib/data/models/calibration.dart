import 'package:sensor_modbus/data/models/sensor_profile.dart';

// Satu field kalibrasi. Alamat null berarti registernya belum
// terverifikasi dari datasheet: field tampil dengan badge dan
// baca/tulis nonaktif, tidak ada alamat tebakan.
class CalibrationField {
  final String name;
  final int? address;
  final int registerCount;
  final bool writable;
  final bool verified;
  final String note;
  const CalibrationField(
    this.name, {
    this.address,
    this.registerCount = 1,
    this.writable = false,
    this.verified = false,
    this.note = '',
  });
  bool get readable => address != null;
  String get addressLabel => address == null
      ? 'register belum terverifikasi'
      : '0x${address!.toRadixString(16).padLeft(4, '0').toUpperCase()}';
}

// Definisi dari analisis register kalibrasi 19 Des 2026. Hanya
// RIKA RK500-07 dan Water Surface Evaporation yang alamat tulisnya
// terverifikasi manual; Desun sebagian (baca awal blok saja);
// MEC10 dan kanal Daruifuno/MCC200 belum terverifikasi.
List<CalibrationField> calibrationFieldsFor(SensorProfile profile) {
  switch (profile.id) {
    case 'rika-rk500-07':
      return const [
        CalibrationField(
          'Kalibrasi one-click turbidity',
          address: 0x0050,
          writable: true,
          verified: true,
          note: 'Nilai tulis mengikuti datasheet unit.',
        ),
      ];
    case 'water-surface-evaporation-sensor':
      return const [
        CalibrationField(
          'Peel-to-zero evaporasi',
          address: 0x0202,
          writable: true,
          verified: true,
          note: 'Manual bab 7; nilai tulis mengikuti datasheet unit.',
        ),
      ];
    case 'desun-orp':
      return const [
        CalibrationField(
          'Blok kalibrasi K/B ORP',
          address: 0x3400,
          registerCount: 4,
          note:
              'Sebagian: urutan K/B dan byte order float DCBA belum '
              'terverifikasi, tulis dinonaktifkan.',
        ),
      ];
    case 'desun-do-modbus':
      return const [
        CalibrationField(
          'Blok kalibrasi K/B DO',
          address: 0x2200,
          registerCount: 4,
          note:
              'Sebagian: urutan K/B dan byte order float DCBA belum '
              'terverifikasi, tulis dinonaktifkan.',
        ),
      ];
    case 'desun-ph-modbus8':
      return const [
        CalibrationField(
          'Blok kalibrasi pengguna pH',
          address: 0x0900,
          registerCount: 4,
          note:
              'Sebagian: isi blok dan byte order belum terverifikasi, '
              'tulis dinonaktifkan.',
        ),
      ];
    case 'soil-mec10':
      return const [
        CalibrationField('Soil Type', note: 'Datasheet MEC10 belum ada.'),
        CalibrationField('EC Temp. Coeff', note: 'Rentang vendor 0-10%.'),
        CalibrationField('Salinity Coeff', note: 'Rentang vendor 0-1.'),
        CalibrationField('TDS Coeff', note: 'Rentang vendor 0-1.'),
        CalibrationField(
          'Kurva tanah segmen 0-4',
          note: 'Koefisien A0-A3 per segmen, kalkulator lokal di bawah.',
        ),
      ];
  }
  final name = profile.name.toLowerCase();
  if (name.contains('daruifuno') || name.contains('mcc200')) {
    return const [
      CalibrationField(
        'Kalibrasi kanal MCC200',
        note:
            'Register kalibrasi per kanal belum terverifikasi; '
            'pakai kalkulator dua titik lokal.',
      ),
    ];
  }
  return const [];
}

// Kurva tanah pengguna MEC10: VWC = A0 + A1*E + A2*E^2 + A3*E^3
// per segmen epsilon. Kalkulator lokal, tidak menulis ke sensor.
class SoilCurveSegment {
  final double epsilonMin;
  final double epsilonMax;
  final List<double> coefficients; // A0..A3
  const SoilCurveSegment(this.epsilonMin, this.epsilonMax, this.coefficients);
  double vwc(double epsilon) =>
      coefficients[0] +
      coefficients[1] * epsilon +
      coefficients[2] * epsilon * epsilon +
      coefficients[3] * epsilon * epsilon * epsilon;
}

const defaultSoilSegments = <SoilCurveSegment>[
  SoilCurveSegment(0.88, 10, [0, 1.2, 0, 0]),
  SoilCurveSegment(10, 20, [0, 1.5, 0, 0]),
  SoilCurveSegment(20, 35, [0, 1.503, 0, 0]),
  SoilCurveSegment(35, 55, [0, 1.1, 0, 0]),
  SoilCurveSegment(55, 81.88, [0, 0.9, 0, 0]),
];

({int segment, double vwc}) soilVwc(
  double epsilon, [
  List<SoilCurveSegment> segments = defaultSoilSegments,
]) {
  for (var i = 0; i < segments.length; i++) {
    if (epsilon <= segments[i].epsilonMax || i == segments.length - 1) {
      return (segment: i, vwc: segments[i].vwc(epsilon).clamp(0, 100));
    }
  }
  return (segment: 0, vwc: 0);
}

// Kalibrasi dua titik ala software vendor: Factor dan Deviation
// dari AD1/CAL1 dan AD2/CAL2. Lokal, tidak ditulis ke sensor.
class TwoPointCalibration {
  final double ad1, cal1, ad2, cal2;
  const TwoPointCalibration(this.ad1, this.cal1, this.ad2, this.cal2);
  double? get factor => ad2 == ad1 ? null : (cal2 - cal1) / (ad2 - ad1);
  double? get deviation {
    final f = factor;
    return f == null ? null : cal1 - f * ad1;
  }

  double? corrected(double ad) {
    final f = factor;
    final d = deviation;
    return (f == null || d == null) ? null : f * ad + d;
  }
}

const waterQualityChannels = [
  'Temp',
  'PH',
  'Cond',
  'DO',
  'Depth',
  'Turbidity',
  'Chlorophyll',
  'BGA',
  'Electrode',
  'Quadrupole EC',
];
