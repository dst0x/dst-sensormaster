/// Konstanta aplikasi terpusat: komunikasi serial, auto-scan, dan polling.
abstract final class AppConstants {
  /// Baud rate bawaan kebanyakan sensor RS485.
  static const defaultBaud = 9600;

  /// Parity bawaan: N (none), E (even), O (odd).
  static const defaultParity = 'N';

  /// Stop bit bawaan.
  static const defaultStopBits = 1;

  /// Interval polling pembacaan parameter real-time.
  static const pollInterval = Duration(seconds: 1);

  /// Timeout satu transaksi saat auto-scan.
  static const scanTimeout = Duration(milliseconds: 180);

  /// Slave ID terkecil yang dipindai auto-scan.
  static const scanSlaveMin = 1;

  /// Slave ID terbesar yang dipindai auto-scan.
  static const scanSlaveMax = 32;

  /// Baud rate yang dicoba auto-scan, urut dari yang paling umum.
  static const scanBauds = [9600, 4800, 19200, 38400, 115200, 2400];

  /// Parity yang dicoba auto-scan.
  static const scanParities = ['N', 'E', 'O'];

  /// Stop bit yang dicoba auto-scan.
  static const scanStopBits = [1, 2];

  /// Pilihan baud rate pada formulir koneksi/konfigurasi.
  static const baudOptions = [2400, 4800, 9600, 19200, 38400, 57600, 115200];

  /// Jumlah maksimum baris log debug yang disimpan.
  static const maxDebugLines = 60;

  /// Lebar minimum untuk layout desktop (NavigationRail).
  static const wideLayoutBreakpoint = 900.0;
}
