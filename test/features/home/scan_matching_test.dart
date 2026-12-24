import 'package:flutter_test/flutter_test.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';

SensorProfile profile(String id, int slave, List<SensorParameter> parameters) =>
    SensorProfile(
      id: id,
      name: id,
      defaultSlave: slave,
      verify: VerifyStatus.terverifikasi,
      parameters: parameters,
    );

void main() {
  // Blok register W87XM khas: suhu 30,0C, RH 70%, iluminasi,
  // tekanan 1013 hPa, radiasi, hujan, angin 2,5 m/s, arah 180.
  final w87Block = [
    300,
    700,
    500,
    0,
    0,
    0,
    10130,
    400,
    100,
    0,
    0,
    250,
    180,
    180,
    180,
    0,
  ];
  final w87 = profile('bgt-w87xm1', 1, [
    const SensorParameter(
      'Temperature',
      0,
      RegisterType.int16,
      scale: 0.1,
      unit: '°C',
    ),
    const SensorParameter(
      'Humidity',
      1,
      RegisterType.int16,
      scale: 0.1,
      unit: '%RH',
    ),
    const SensorParameter(
      'Pressure',
      6,
      RegisterType.int16,
      scale: 0.1,
      unit: 'hPa',
    ),
    const SensorParameter(
      'Wind speed',
      11,
      RegisterType.uint16,
      scale: 0.01,
      unit: 'm/s',
    ),
    const SensorParameter(
      'Actual wind direction',
      12,
      RegisterType.uint16,
      unit: '°',
    ),
    const SensorParameter('Compass', 14, RegisterType.uint16, unit: '°'),
    const SensorParameter(
      'Illumination',
      2,
      RegisterType.int16,
      scale: 10,
      unit: 'lux',
    ),
    const SensorParameter('Radiation', 7, RegisterType.int16, unit: 'W/m²'),
    const SensorParameter(
      'Rainfall intensity',
      9,
      RegisterType.int16,
      scale: 0.01,
      unit: 'mm/min',
    ),
    const SensorParameter(
      'Accumulated rainfall',
      10,
      RegisterType.int16,
      scale: 0.1,
      unit: 'mm',
    ),
    const SensorParameter(
      'Ultrasonic wind direction',
      13,
      RegisterType.uint16,
      unit: '°',
    ),
  ]);
  final rk50007 = profile('rika-rk500-07', 8, [
    const SensorParameter('Turbidity', 0, RegisterType.float32, unit: 'NTU'),
  ]);

  test('W87XM di slave 7 tidak cocok MEC10', () {
    final matches = scoreProfiles(
      [w87, ...builtinProfiles],
      w87Block,
      slaveId: 7,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(confidentMatch(matches)?.id, 'bgt-w87xm1');
  });

  test('W87XM di slave 8 tidak cocok RK500-07', () {
    final matches = scoreProfiles(
      [w87, rk50007],
      w87Block,
      slaveId: 8,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(confidentMatch(matches)?.id, 'bgt-w87xm1');
    // Float dari dua register integer W87XM adalah denormal.
    expect(matches.where((m) => m.profile.id == 'rika-rk500-07'), isEmpty);
  });

  test('MEC10 slave 7 cocok, tidak kalah profil cuaca/gas', () {
    // Blok MEC10 lapangan: 29,96 °C, VWC 35%, EC 500, salinitas
    // 250, TDS 350, epsilon 15, register 6-15 nol. Dulu profil
    // cuaca/gas belasan parameter menang skor karena nol terbaca
    // hujan/angin/radiasi 0 dan satuan generik lolos semua.
    final mecBlock = [
      2996,
      3500,
      500,
      250,
      350,
      1500,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ];
    final gas = profile('gas', 1, [
      const SensorParameter(
        'Noise',
        1,
        RegisterType.uint16,
        scale: 0.1,
        unit: 'dB',
      ),
      const SensorParameter('H2S', 2, RegisterType.uint16, unit: 'ppb'),
      const SensorParameter('SO2', 3, RegisterType.uint16, unit: 'ppb'),
      const SensorParameter('NO2', 4, RegisterType.uint16, unit: 'ppb'),
      const SensorParameter('CO', 5, RegisterType.uint16, unit: 'ppb'),
      const SensorParameter('O3', 6, RegisterType.uint16, unit: 'ppb'),
      const SensorParameter('PM2.5', 7, RegisterType.uint16, unit: 'µg/m³'),
      const SensorParameter(
        'Pressure',
        11,
        RegisterType.uint16,
        scale: 0.1,
        unit: 'hPa',
      ),
      const SensorParameter(
        'Wind speed',
        12,
        RegisterType.uint16,
        scale: 0.01,
        unit: 'm/s',
      ),
      const SensorParameter(
        'Rainfall',
        14,
        RegisterType.uint16,
        scale: 0.1,
        unit: 'mm',
      ),
    ]);
    final matches = scoreProfiles(
      [w87, gas, ...builtinProfiles],
      mecBlock,
      slaveId: 7,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(matches.first.profile.id, 'soil-mec10');
    expect(confidentMatch(matches)?.id, 'soil-mec10');
  });

  test('MEC10 tanah kering epsilon nol tetap cocok', () {
    // Varian lapangan lain: VWC rendah, EC/salinitas/TDS kecil,
    // epsilon 0 (opsional), ekor reg 6-15 nol.
    final dry = [2850, 1200, 80, 40, 60, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    final matches = scoreProfiles(
      [w87, ...builtinProfiles],
      dry,
      slaveId: 7,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(confidentMatch(matches)?.id, 'soil-mec10');
  });

  test('MEC10 blok asli 24 Des slave 7 cocok', () {
    // Diagnostik Dani 14:03: reg 0-6 2911,0,0,0,91,0,523,
    // kandidat lama ABS25/XF500 3,8 di atas MEC10. Blok 8
    // (sensor menolak blok 16), reg 7 nol.
    final real = [2911, 0, 0, 0, 91, 0, 523, 0];
    final matches = scoreProfiles(
      [w87, ...builtinProfiles],
      real,
      slaveId: 7,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(matches.first.profile.id, 'soil-mec10');
    expect(confidentMatch(matches)?.id, 'soil-mec10');
  });

  test('blok ambigu tidak ditebak namanya', () {
    final a = profile('a', 1, [
      const SensorParameter(
        'Temperature',
        0,
        RegisterType.int16,
        scale: 0.1,
        unit: '°C',
      ),
      const SensorParameter(
        'Humidity',
        1,
        RegisterType.int16,
        scale: 0.1,
        unit: '%RH',
      ),
      const SensorParameter(
        'Pressure',
        6,
        RegisterType.int16,
        scale: 0.1,
        unit: 'hPa',
      ),
    ]);
    final b = profile('b', 2, [
      const SensorParameter(
        'Temperature',
        0,
        RegisterType.int16,
        scale: 0.1,
        unit: '°C',
      ),
      const SensorParameter(
        'Humidity',
        1,
        RegisterType.int16,
        scale: 0.1,
        unit: '%RH',
      ),
      const SensorParameter(
        'Pressure',
        6,
        RegisterType.int16,
        scale: 0.1,
        unit: 'hPa',
      ),
    ]);
    final matches = scoreProfiles(
      [a, b],
      w87Block,
      slaveId: 7,
      baudRate: 9600,
      parity: 'N',
      stopBits: 1,
      function: 3,
    );
    expect(confidentMatch(matches), isNull);
  });

  test('sidik jari W87XM dari register config datasheet', () {
    expect(
      isW87Fingerprint(
        baudCode: 2,
        protocol: 1,
        addressRegister: 7,
        slaveId: 7,
        baudRate: 9600,
      ),
      isTrue,
    );
    expect(
      isW87Fingerprint(
        baudCode: 2,
        protocol: 1,
        addressRegister: 1,
        slaveId: 7,
        baudRate: 9600,
      ),
      isFalse,
    );
  });

  test('timeout dan jeda antar frame memenuhi syarat W87XM', () {
    expect(probeTimeout(9600).inMilliseconds, greaterThanOrEqualTo(600));
    expect(probeTimeout(115200).inMilliseconds, greaterThanOrEqualTo(500));
    expect(interFrameGap.inMilliseconds, greaterThanOrEqualTo(500));
  });

  test('jeda sepi dihitung dari aktivitas bus terakhir', () {
    final t0 = DateTime(2026, 12, 24, 13, 27);
    expect(quietDelayNeeded(null, t0), Duration.zero);
    // Frame slave 7 baru selesai: probe slave 8 harus menunggu
    // hampir penuh, bukan langsung dikirim (W87XM diam).
    expect(
      quietDelayNeeded(t0, t0.add(const Duration(milliseconds: 10))),
      const Duration(milliseconds: 540),
    );
    expect(
      quietDelayNeeded(t0, t0.add(const Duration(milliseconds: 600))),
      Duration.zero,
    );
  });
  profileScanTests();
}

void profileScanTests() {
  group('scan profil terpilih', () {
    final mec10 = profile('soil-mec10', 7, [
      const SensorParameter(
        'Suhu tanah',
        0,
        RegisterType.int16,
        scale: 0.01,
        unit: '°C',
      ),
      const SensorParameter(
        'VWC',
        1,
        RegisterType.uint16,
        scale: 0.01,
        unit: '%',
      ),
      const SensorParameter('EC', 2, RegisterType.uint16, unit: 'µS/cm'),
      const SensorParameter('Salinitas', 3, RegisterType.uint16),
      const SensorParameter('TDS', 4, RegisterType.uint16),
      const SensorParameter('Epsilon', 5, RegisterType.uint16, scale: 0.01),
    ]);
    test('blok tanah kering asli masuk akal sebagai MEC10', () {
      expect(
        profileBlockPlausible(mec10, [
          2911,
          0,
          0,
          0,
          91,
          0,
          523,
          0,
        ], slaveId: 7),
        isTrue,
      );
    });
    test('blok cuaca tidak dilabeli MEC10', () {
      // Tekanan 10130 di reg 6, ekor ramai: bukan pola tanah.
      expect(
        profileBlockPlausible(mec10, [
          300,
          700,
          500,
          0,
          0,
          0,
          10130,
          400,
          100,
          0,
          0,
          250,
          180,
          180,
          180,
          0,
        ], slaveId: 8),
        isFalse,
      );
    });
    test('jawaban valid diterima walau nilai tidak wajar', () {
      // Blok asli W87XM slave 8 (24 Des 14:39): 28,9 C,
      // 58,5 %RH, 3276, ... ditolak kewajaran padahal
      // pembacaan normal. User memilih profilnya: diterima.
      expect(profileScanAccepts([289, 585, 3276, 0, 0, 0]), isTrue);
      expect(profileScanAccepts([0, 0, 0, 0]), isTrue);
      expect(profileScanAccepts([]), isFalse);
    });
    test('identitas W87 terkonfirmasi hanya dari sidik jari config', () {
      final w87 = profile('bgt-w87xm1', 1, [
        const SensorParameter(
          'Temperature',
          0,
          RegisterType.int16,
          scale: 0.1,
          unit: '°C',
        ),
      ]);
      // Slave 8 asli: blok 289,585,3276 + config baud code 2
      // (2x4800=9600), protokol 1, alamat 8.
      expect(
        profileIdentityStatus(
          w87,
          [289, 585, 3276, 0, 0, 0],
          slaveId: 8,
          w87Config: [2, 1, 8],
        ),
        IdentityStatus.terkonfirmasi,
      );
      // Slave 7 soil MEC10 menjawab profil W87: config tidak
      // cocok / tidak terbaca = belum tentu, bukan nama polos.
      expect(
        profileIdentityStatus(
          w87,
          [2911, 0, 0, 0, 91, 0, 523, 0],
          slaveId: 7,
          w87Config: [0, 0, 0],
        ),
        IdentityStatus.belumTentu,
      );
      expect(
        profileIdentityStatus(w87, [289, 585, 3276], slaveId: 8),
        IdentityStatus.belumTentu,
      );
    });
    test('identitas MEC10 dari pola tanah kering asli', () {
      expect(
        profileIdentityStatus(mec10, [
          2911,
          0,
          0,
          0,
          91,
          0,
          523,
          0,
        ], slaveId: 7),
        IdentityStatus.terkonfirmasi,
      );
      // Blok cuaca bukan MEC10.
      expect(
        profileIdentityStatus(mec10, [
          300,
          700,
          500,
          0,
          0,
          0,
          10130,
          400,
        ], slaveId: 8),
        IdentityStatus.belumTentu,
      );
    });
    test('rentang probe mengikuti parameter profil', () {
      expect(profileProbeRange(mec10).address, 0);
      expect(profileProbeRange(mec10).count, 8);
      final far = profile('far', 1, [
        const SensorParameter('X', 0x0100, RegisterType.float32),
      ]);
      expect(profileProbeRange(far).address, 0x0100);
      expect(profileProbeRange(far).count, 2);
    });
  });
}
