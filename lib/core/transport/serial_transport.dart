import 'dart:typed_data';

// Baud yang muncul di formulir koneksi dan konfigurasi.
const baudRates = [2400, 4800, 9600, 19200, 38400, 57600, 115200];

class SerialSettings {
  final int baudRate;
  final String parity; // 'N', 'E', atau 'O'
  final int stopBits;

  const SerialSettings(this.baudRate, this.parity, this.stopBits);

  String get label => '$baudRate 8$parity$stopBits';

  @override
  bool operator ==(Object other) =>
      other is SerialSettings &&
      baudRate == other.baudRate &&
      parity == other.parity &&
      stopBits == other.stopBits;

  @override
  int get hashCode => Object.hash(baudRate, parity, stopBits);
}

// Satu port serial, apa pun medianya: USB Android, COM Windows,
// /dev/ttyUSB di Linux, atau sensor virtual.
abstract class SerialTransport {
  String get name;
  bool get isOpen;

  // Ringkasan setting efektif port untuk log debug, kosong bila
  // transport tidak punya info tambahan.
  String get diagnostics;

  // Jumlah byte respons terakhir yang ditandai driver sebagai
  // parity/framing error. Dipakai verifikasi ketat auto-scan:
  // setting yang salah parity menghasilkan error, setting asli
  // sensor bersih. Transport tanpa info ini mengembalikan 0.
  int get lastFrameErrors;
  Future<List<String>> listPorts();
  Future<void> open(String port, SerialSettings settings);
  Future<void> close();

  // Kirim satu frame RTU, tunggu jawabannya. Melempar TimeoutException
  // kalau sensor diam saja, itu normal saat auto-scan salah setting.
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  });
}
