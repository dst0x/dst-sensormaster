import 'package:sensor_modbus/core/modbus/register_codec.dart';

// Seberapa jauh register profil ini bisa dipercaya. Yang belum ada
// datasheet-nya jangan dipakai di lapangan sebelum dicek manual.
enum VerifyStatus { terverifikasi, sebagian, belum }

extension VerifyStatusLabel on VerifyStatus {
  String get label => switch (this) {
    VerifyStatus.terverifikasi => 'Register terverifikasi datasheet',
    VerifyStatus.sebagian => 'Sebagian terverifikasi',
    VerifyStatus.belum => 'Belum ada datasheet — register perkiraan',
  };
}

class SensorParameter {
  final String name;
  final int address;
  final RegisterType type;
  final double scale;
  final double offset;
  final String unit;
  final int decimals;
  final bool wordSwap;
  final bool byteSwap;
  // Parameter opsional boleh tidak ada di unit; kegagalan bacanya
  // tidak menggagalkan parameter utama.
  final bool optional;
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
    this.optional = false,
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
    'optional': optional,
  };
  factory SensorParameter.fromJson(Map<String, dynamic> json) =>
      SensorParameter(
        json['name'] as String,
        json['address'] as int,
        RegisterType.values.firstWhere(
          (type) => type.name == json['type'],
          orElse: () => RegisterType.uint16,
        ),
        scale: (json['scale'] as num).toDouble(),
        offset: (json['offset'] as num).toDouble(),
        unit: json['unit'] as String? ?? '',
        decimals: json['decimals'] as int? ?? 2,
        wordSwap: json['wordSwap'] as bool? ?? false,
        byteSwap: json['byteSwap'] as bool? ?? false,
        optional: json['optional'] as bool? ?? false,
      );
}

// Alamat register buat mengubah slave/baud/parity/stop bit.
// Null berarti datasheet-nya tidak menyebut; aplikasi wajib
// memperingatkan sebelum menulis ke alamat tebakan.
class CommunicationRegisters {
  final int? slaveAddress;
  final int? baudRate;
  final int? parity;
  final int? stopBits;
  const CommunicationRegisters({
    this.slaveAddress,
    this.baudRate,
    this.parity,
    this.stopBits,
  });
}

// Nama tampilan profil cukup tipe/model singkatnya saja, mis.
// MEC10 dan RK330-01, bukan nama panjang datasheet. Nama penuh
// tetap tersimpan di [SensorProfile.name] untuk detail katalog.
String shortSensorName(String name, {String sku = ''}) {
  if (sku.toUpperCase().contains('MEC10')) return 'MEC10';
  const generic = {
    'RS485',
    'RS232',
    'PM2.5',
    'PM10',
    'CO2',
    '6-IN-1',
    '5/6-IN-1',
  };
  for (final raw in name.split(RegExp(r'[\s/]+'))) {
    final token = raw.replaceAll(RegExp(r'\([^)]*\)'), '').trim();
    if (token.isEmpty) continue;
    final upper = token.toUpperCase();
    if (generic.contains(upper)) continue;
    final hasDigit = upper.contains(RegExp(r'\d'));
    final hasLetter = upper.contains(RegExp(r'[A-Z]'));
    // Kode model: campuran huruf+angka (RK330-01, BGT-W87XM1,
    // WS-601) atau kode berstrip huruf semua (CWT-SWD-A).
    if (hasLetter &&
        (hasDigit || RegExp(r'^[A-Z]+(-[A-Z]+)+$').hasMatch(upper)) &&
        RegExp(r'^[A-Z0-9][A-Z0-9.\-]*$').hasMatch(upper) &&
        upper.length >= 3) {
      return upper;
    }
  }
  // Tanpa kode model (mis. seri Desun): ambil kata bermakna
  // pertama setelah merek, cukup dua kata.
  const drop = {'sensor', 'online', 'digital', 'instruction', 'protokol'};
  final words = name
      .replaceAll(RegExp(r'\([^)]*\)'), '')
      .split(RegExp(r'[\s/]+'))
      .where((w) => w.isNotEmpty && !drop.contains(w.toLowerCase()))
      .toList();
  return words.take(2).join(' ');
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
  final CommunicationRegisters communicationRegisters;
  final VerifyStatus verify;
  final String note;
  final bool custom;

  String get displayName => shortSensorName(name, sku: sku);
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
    this.communicationRegisters = const CommunicationRegisters(),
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
  factory SensorProfile.fromJson(Map<String, dynamic> json) => SensorProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    sku: json['sku'] as String? ?? '',
    category: json['category'] as String? ?? 'Kustom',
    defaultSlave: json['defaultSlave'] as int? ?? 1,
    defaultBaud: json['defaultBaud'] as int? ?? 9600,
    defaultParity: json['defaultParity'] as String? ?? 'N',
    defaultStopBits: json['defaultStopBits'] as int? ?? 1,
    function: json['function'] as int? ?? 3,
    parameters: (json['parameters'] as List)
        .map(
          (parameter) =>
              SensorParameter.fromJson(parameter as Map<String, dynamic>),
        )
        .toList(),
    communicationRegisters: json['config'] is Map
        ? CommunicationRegisters(
            slaveAddress: (json['config'] as Map)['slaveAddress'] as int?,
            baudRate: (json['config'] as Map)['baudRate'] as int?,
            parity: (json['config'] as Map)['parity'] as int?,
            stopBits: (json['config'] as Map)['stopBits'] as int?,
          )
        : const CommunicationRegisters(),
    verify: VerifyStatus.values.firstWhere(
      (status) => status.name == json['verify'],
      orElse: () => VerifyStatus.belum,
    ),
    note: json['note'] as String? ?? '',
    custom: json['custom'] as bool? ?? true,
  );
}
