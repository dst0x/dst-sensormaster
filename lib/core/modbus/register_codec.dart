import 'dart:typed_data';

/// Tipe data register Modbus dan konversinya ke nilai teknik.
enum RegType { uint16, int16, uint32, int32, float32 }

extension RegTypeX on RegType {
  int get registerCount =>
      (this == RegType.uint16 || this == RegType.int16) ? 1 : 2;
  String get label => switch (this) {
    RegType.uint16 => 'uint16',
    RegType.int16 => 'int16',
    RegType.uint32 => 'uint32',
    RegType.int32 => 'int32',
    RegType.float32 => 'float32',
  };
}

/// Konversi register mentah -> nilai teknik (skala + offset).
double decodeValue(
  List<int> regs,
  RegType type,
  double scale,
  double offset, {
  bool wordSwap = false,
  bool byteSwap = false,
}) {
  if (byteSwap) regs = regs.map((r) => ((r & 0xFF) << 8) | (r >> 8)).toList();
  double raw;
  switch (type) {
    case RegType.uint16:
      raw = regs[0].toDouble();
    case RegType.int16:
      raw = (regs[0] > 0x7FFF ? regs[0] - 0x10000 : regs[0]).toDouble();
    case RegType.uint32:
    case RegType.int32:
      var v = wordSwap ? (regs[1] << 16) | regs[0] : (regs[0] << 16) | regs[1];
      if (type == RegType.int32 && v > 0x7FFFFFFF) v -= 0x100000000;
      raw = v.toDouble();
    case RegType.float32:
      final bd = ByteData(4);
      final hi = wordSwap ? regs[1] : regs[0];
      final lo = wordSwap ? regs[0] : regs[1];
      bd.setUint16(0, hi);
      bd.setUint16(2, lo);
      raw = bd.getFloat32(0);
  }
  return raw * scale + offset;
}

/// Kebalikan decodeValue untuk sensor virtual (simulasi) & tulis nilai.
List<int> encodeValue(
  double value,
  RegType type,
  double scale,
  double offset, {
  bool wordSwap = false,
  bool byteSwap = false,
}) {
  final raw = (value - offset) / scale;
  switch (type) {
    case RegType.uint16:
    case RegType.int16:
      return [raw.round() & 0xFFFF];
    case RegType.uint32:
    case RegType.int32:
      final v = raw.round() & 0xFFFFFFFF;
      final r = wordSwap ? [v & 0xFFFF, v >> 16] : [v >> 16, v & 0xFFFF];
      return byteSwap ? r.map((x) => ((x & 0xFF) << 8) | (x >> 8)).toList() : r;
    case RegType.float32:
      final bd = ByteData(4)..setFloat32(0, raw);
      final hi = bd.getUint16(0), lo = bd.getUint16(2);
      final r = wordSwap ? [lo, hi] : [hi, lo];
      return byteSwap ? r.map((x) => ((x & 0xFF) << 8) | (x >> 8)).toList() : r;
  }
}
