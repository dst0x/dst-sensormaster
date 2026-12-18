import 'dart:typed_data';

/// Konfigurasi komunikasi serial: baud rate, parity, dan stop bit.
class SerialConfig {
  final int baud;
  final String parity; // N/E/O
  final int stopBits;
  const SerialConfig(this.baud, this.parity, this.stopBits);
  String get label => '$baud 8$parity$stopBits';
  @override
  bool operator ==(Object other) =>
      other is SerialConfig &&
      baud == other.baud &&
      parity == other.parity &&
      stopBits == other.stopBits;
  @override
  int get hashCode => Object.hash(baud, parity, stopBits);
}

abstract class SerialTransport {
  String get name;
  bool get isOpen;
  Future<List<String>> listPorts();
  Future<void> open(String port, SerialConfig config);
  Future<void> close();

  /// Kirim frame, tunggu respons sampai timeout / frame Modbus lengkap.
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  });
}
