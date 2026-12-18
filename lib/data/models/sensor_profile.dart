import 'package:sensor_modbus/core/modbus/register_codec.dart';

/// Status verifikasi register profil terhadap datasheet Dani.
enum VerifyStatus { terverifikasi, sebagian, belum }

extension VerifyX on VerifyStatus {
  String get label => switch (this) {
    VerifyStatus.terverifikasi => 'Register terverifikasi datasheet',
    VerifyStatus.sebagian => 'Sebagian terverifikasi',
    VerifyStatus.belum => 'Belum ada datasheet — register perkiraan',
  };
}

class SensorParameter {
  final String name;
  final int address;
  final RegType type;
  final double scale;
  final double offset;
  final String unit;
  final int decimals;
  final bool wordSwap;
  final bool byteSwap;
  const SensorParameter(
    this.name,
    this.address,
    this.type, {
    this.scale = 1,
    this.offset = 0,
    this.unit = '',
    this.decimals = 2,
    this.wordSwap = false,
    this.byteSwap = false,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'address': address,
    'type': type.name,
    'scale': scale,
    'offset': offset,
    'unit': unit,
    'decimals': decimals,
    'wordSwap': wordSwap,
    'byteSwap': byteSwap,
  };
  factory SensorParameter.fromJson(Map<String, dynamic> j) => SensorParameter(
    j['name'] as String,
    j['address'] as int,
    RegType.values.firstWhere(
      (e) => e.name == j['type'],
      orElse: () => RegType.uint16,
    ),
    scale: (j['scale'] as num).toDouble(),
    offset: (j['offset'] as num).toDouble(),
    unit: j['unit'] as String? ?? '',
    decimals: j['decimals'] as int? ?? 2,
    wordSwap: j['wordSwap'] as bool? ?? false,
    byteSwap: j['byteSwap'] as bool? ?? false,
  );
}

/// Register konfigurasi komunikasi (bila diketahui dari datasheet).
/// Nilai null = belum terverifikasi, aplikasi memberi peringatan sebelum menulis.
class ConfigRegisters {
  final int? slaveAddress;
  final int? baudRate;
  final int? parity;
  final int? stopBits;
  const ConfigRegisters({
    this.slaveAddress,
    this.baudRate,
    this.parity,
    this.stopBits,
  });
}

class SensorProfile {
  final String id;
  final String name;
  final String sku;
  final String category;
  final int defaultSlave;
  final int defaultBaud;
  final String defaultParity; // N/E/O
  final int defaultStopBits;
  final int function; // 3 atau 4
  final List<SensorParameter> parameters;
  final ConfigRegisters config;
  final VerifyStatus verify;
  final String note;
  final bool custom;
  const SensorProfile({
    required this.id,
    required this.name,
    this.sku = '',
    this.category = 'Lainnya',
    this.defaultSlave = 1,
    this.defaultBaud = 9600,
    this.defaultParity = 'N',
    this.defaultStopBits = 1,
    this.function = 3,
    required this.parameters,
    this.config = const ConfigRegisters(),
    this.verify = VerifyStatus.belum,
    this.note = '',
    this.custom = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sku': sku,
    'category': category,
    'defaultSlave': defaultSlave,
    'defaultBaud': defaultBaud,
    'defaultParity': defaultParity,
    'defaultStopBits': defaultStopBits,
    'function': function,
    'parameters': parameters.map((p) => p.toJson()).toList(),
    'note': note,
  };
  factory SensorProfile.fromJson(Map<String, dynamic> j) => SensorProfile(
    id: j['id'] as String,
    name: j['name'] as String,
    sku: j['sku'] as String? ?? '',
    category: j['category'] as String? ?? 'Kustom',
    defaultSlave: j['defaultSlave'] as int? ?? 1,
    defaultBaud: j['defaultBaud'] as int? ?? 9600,
    defaultParity: j['defaultParity'] as String? ?? 'N',
    defaultStopBits: j['defaultStopBits'] as int? ?? 1,
    function: j['function'] as int? ?? 3,
    parameters: (j['parameters'] as List)
        .map((e) => SensorParameter.fromJson(e as Map<String, dynamic>))
        .toList(),
    config: j['config'] is Map
        ? ConfigRegisters(
            slaveAddress: (j['config'] as Map)['slaveAddress'] as int?,
            baudRate: (j['config'] as Map)['baudRate'] as int?,
            parity: (j['config'] as Map)['parity'] as int?,
            stopBits: (j['config'] as Map)['stopBits'] as int?,
          )
        : const ConfigRegisters(),
    verify: VerifyStatus.values.firstWhere(
      (e) => e.name == j['verify'],
      orElse: () => VerifyStatus.belum,
    ),
    note: j['note'] as String? ?? '',
    custom: j['custom'] as bool? ?? true,
  );
}

/// Profil awal dari master sensor prioritas Dani.
/// Register yang belum pasti ditandai jujur lewat [VerifyStatus].
