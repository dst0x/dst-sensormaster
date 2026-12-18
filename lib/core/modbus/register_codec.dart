import 'dart:typed_data';

enum RegisterType { uint16, int16, uint32, int32, float32 }

extension RegisterTypeInfo on RegisterType {
  int get registerCount =>
      (this == RegisterType.uint16 || this == RegisterType.int16) ? 1 : 2;

  String get label => name;
}

// Register mentah ke nilai teknik. Sensor biasanya mengirim integer
// yang harus dikali skala, misal 423 x 0,1 = 42,3 %RH.
double decodeRegister(
  List<int> registers,
  RegisterType type,
  double scale,
  double offset, {
  bool wordSwap = false,
  bool byteSwap = false,
}) {
  if (byteSwap) {
    registers = registers
        .map((word) => ((word & 0xFF) << 8) | (word >> 8))
        .toList();
  }
  final double rawValue;
  switch (type) {
    case RegisterType.uint16:
      rawValue = registers[0].toDouble();
    case RegisterType.int16:
      rawValue = (registers[0] > 0x7FFF ? registers[0] - 0x10000 : registers[0])
          .toDouble();
    case RegisterType.uint32:
    case RegisterType.int32:
      var combined = wordSwap
          ? (registers[1] << 16) | registers[0]
          : (registers[0] << 16) | registers[1];
      if (type == RegisterType.int32 && combined > 0x7FFFFFFF) {
        combined -= 0x100000000;
      }
      rawValue = combined.toDouble();
    case RegisterType.float32:
      final bytes = ByteData(4);
      bytes.setUint16(0, wordSwap ? registers[1] : registers[0]);
      bytes.setUint16(2, wordSwap ? registers[0] : registers[1]);
      rawValue = bytes.getFloat32(0);
  }
  return rawValue * scale + offset;
}

// Kebalikan decodeRegister. Dipakai sensor virtual supaya jawabannya
// melewati jalur parsing yang sama dengan sensor asli.
List<int> encodeRegister(
  double engineeringValue,
  RegisterType type,
  double scale,
  double offset, {
  bool wordSwap = false,
  bool byteSwap = false,
}) {
  final rawValue = (engineeringValue - offset) / scale;
  switch (type) {
    case RegisterType.uint16:
    case RegisterType.int16:
      return [rawValue.round() & 0xFFFF];
    case RegisterType.uint32:
    case RegisterType.int32:
      final combined = rawValue.round() & 0xFFFFFFFF;
      final words = wordSwap
          ? [combined & 0xFFFF, combined >> 16]
          : [combined >> 16, combined & 0xFFFF];
      return byteSwap ? _swapBytes(words) : words;
    case RegisterType.float32:
      final bytes = ByteData(4)..setFloat32(0, rawValue);
      final highWord = bytes.getUint16(0);
      final lowWord = bytes.getUint16(2);
      final words = wordSwap ? [lowWord, highWord] : [highWord, lowWord];
      return byteSwap ? _swapBytes(words) : words;
  }
}

List<int> _swapBytes(List<int> words) =>
    words.map((word) => ((word & 0xFF) << 8) | (word >> 8)).toList();
