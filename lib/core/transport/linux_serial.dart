import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Serial port Linux (/dev/ttyUSB*, /dev/ttyACM*) lewat libc termios
/// dengan dart:ffi. Hanya dipanggil saat Platform.isLinux.
///
/// Pengguna harus punya izin akses device, biasanya grup `dialout`:
///   sudo usermod -aG dialout $USER   (lalu logout/login ulang)
typedef _Open = Int32 Function(Pointer<Utf8>, Int32);
typedef _OpenDart = int Function(Pointer<Utf8>, int);
typedef _Close = Int32 Function(Int32);
typedef _CloseDart = int Function(int);
typedef _ReadWrite = IntPtr Function(Int32, Pointer<Uint8>, IntPtr);
typedef _ReadWriteDart = int Function(int, Pointer<Uint8>, int);
typedef _TcAttr = Int32 Function(Int32, Pointer<Uint8>);
typedef _TcAttrDart = int Function(int, Pointer<Uint8>);
typedef _TcSetAttr = Int32 Function(Int32, Int32, Pointer<Uint8>);
typedef _TcSetAttrDart = int Function(int, int, Pointer<Uint8>);
typedef _CfSpeed = Int32 Function(Pointer<Uint8>, Uint32);
typedef _CfSpeedDart = int Function(Pointer<Uint8>, int);
typedef _TcFlush = Int32 Function(Int32, Int32);
typedef _TcFlushDart = int Function(int, int);
typedef _ErrnoLoc = Pointer<Int32> Function();
typedef _StrError = Pointer<Utf8> Function(Int32);
typedef _StrErrorDart = Pointer<Utf8> Function(int);

class LinuxSerial {
  final int _fd;
  final DynamicLibrary _libc;
  LinuxSerial._(this._fd, this._libc);

  static DynamicLibrary get _lib => DynamicLibrary.open('libc.so.6');

  // Konstanta Linux (asm-generic / glibc).
  static const _oRdwr = 0x0002;
  static const _oNoctty = 0x0100; // 0400
  static const _oNonblock = 0x0800; // 04000
  static const _cs8 = 0x0030; // 060
  static const _cstopb = 0x0040; // 0100
  static const _cread = 0x0080; // 0200
  static const _parenb = 0x0100; // 0400
  static const _parodd = 0x0200; // 01000
  static const _clocal = 0x1000; // 010000
  static const _tcsanow = 0;
  static const _tcioflush = 2;

  /// Kode kecepatan termios (Bxxxx) untuk baud yang didukung aplikasi.
  static int _baudCode(int baud) => switch (baud) {
    1200 => 9, // B1200
    2400 => 11, // B2400
    4800 => 12, // B4800
    9600 => 13, // B9600
    19200 => 14, // B19200
    38400 => 15, // B38400
    57600 => 4097, // B57600
    115200 => 4098, // B115200
    _ => throw StateError('Baud $baud tidak didukung di Linux'),
  };

  static String _errnoText(DynamicLibrary libc) {
    try {
      final loc = libc.lookupFunction<_ErrnoLoc, _ErrnoLoc>('__errno_location');
      final err = loc().value;
      final strerror = libc.lookupFunction<_StrError, _StrErrorDart>(
        'strerror',
      );
      return '${strerror(err).toDartString()} (errno $err)';
    } catch (_) {
      return 'error tidak diketahui';
    }
  }

  /// Daftar port serial USB/ACM yang terhubung.
  static List<String> listPorts() {
    final ports = <String>[];
    try {
      for (final e in Directory('/dev').listSync()) {
        final name = e.path.split('/').last;
        if (name.startsWith('ttyUSB') || name.startsWith('ttyACM')) {
          ports.add(e.path);
        }
      }
    } catch (_) {}
    ports.sort();
    return ports;
  }

  static LinuxSerial open(String port, int baud, String parity, int stopBits) {
    final libc = _lib;
    final openFn = libc.lookupFunction<_Open, _OpenDart>('open');
    final path = port.toNativeUtf8();
    final fd = openFn(path, _oRdwr | _oNoctty | _oNonblock);
    calloc.free(path);
    if (fd < 0) {
      final why = _errnoText(libc);
      throw StateError(
        'Tidak bisa membuka $port: $why. Pastikan adapter terhubung dan '
        'pengguna masuk grup dialout (sudo usermod -aG dialout \$USER, '
        'lalu login ulang).',
      );
    }

    // struct termios glibc: c_iflag/c_oflag/c_cflag/c_lflag (4x uint32),
    // c_line (uint8), c_cc[32], padding, c_ispeed/c_ospeed (uint32).
    final tio = calloc<Uint8>(128);
    try {
      final tcgetattr = libc.lookupFunction<_TcAttr, _TcAttrDart>('tcgetattr');
      if (tcgetattr(fd, tio) != 0) {
        throw StateError('tcgetattr $port gagal: ${_errnoText(libc)}');
      }
      final bd = tio.asTypedList(128).buffer.asByteData();
      bd.setUint32(0, 0, Endian.little); // c_iflag: raw input
      bd.setUint32(4, 0, Endian.little); // c_oflag: raw output
      var cflag = _cs8 | _cread | _clocal;
      if (stopBits == 2) cflag |= _cstopb;
      if (parity == 'E') cflag |= _parenb;
      if (parity == 'O') cflag |= _parenb | _parodd;
      bd.setUint32(8, cflag, Endian.little); // c_cflag
      bd.setUint32(12, 0, Endian.little); // c_lflag: non-canonical, no echo
      // c_cc mulai offset 17; VTIME=5 (offset 22), VMIN=6 (offset 23).
      bd.setUint8(22, 1); // VTIME 0,1 detik
      bd.setUint8(23, 0); // VMIN 0: read tidak memblokir lama
      final code = _baudCode(baud);
      final cfsetispeed = libc.lookupFunction<_CfSpeed, _CfSpeedDart>(
        'cfsetispeed',
      );
      final cfsetospeed = libc.lookupFunction<_CfSpeed, _CfSpeedDart>(
        'cfsetospeed',
      );
      if (cfsetispeed(tio, code) != 0 || cfsetospeed(tio, code) != 0) {
        throw StateError('Gagal mengatur baud $baud di $port');
      }
      final tcsetattr = libc.lookupFunction<_TcSetAttr, _TcSetAttrDart>(
        'tcsetattr',
      );
      if (tcsetattr(fd, _tcsanow, tio) != 0) {
        throw StateError(
          'Gagal mengatur $port $baud 8$parity$stopBits: ${_errnoText(libc)}',
        );
      }
      libc.lookupFunction<_TcFlush, _TcFlushDart>('tcflush')(fd, _tcioflush);
    } catch (_) {
      libc.lookupFunction<_Close, _CloseDart>('close')(fd);
      rethrow;
    } finally {
      calloc.free(tio);
    }
    return LinuxSerial._(fd, libc);
  }

  Future<Uint8List> transact(Uint8List frame, Duration timeout) async {
    final write = _libc.lookupFunction<_ReadWrite, _ReadWriteDart>('write');
    final read = _libc.lookupFunction<_ReadWrite, _ReadWriteDart>('read');
    _libc.lookupFunction<_TcFlush, _TcFlushDart>('tcflush')(_fd, _tcioflush);

    final wbuf = calloc<Uint8>(frame.length);
    wbuf.asTypedList(frame.length).setAll(0, frame);
    var sent = 0;
    try {
      while (sent < frame.length) {
        final n = write(_fd, wbuf + sent, frame.length - sent);
        if (n > 0) {
          sent += n;
        } else if (n < 0) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        } else {
          throw StateError('Gagal menulis ke port serial');
        }
      }
    } finally {
      calloc.free(wbuf);
    }

    final out = BytesBuilder();
    final deadline = DateTime.now().add(timeout);
    final rbuf = calloc<Uint8>(256);
    try {
      var quietRounds = 0;
      while (DateTime.now().isBefore(deadline)) {
        final n = read(_fd, rbuf, 256);
        if (n > 0) {
          out.add(rbuf.asTypedList(n).toList());
          quietRounds = 0;
        } else {
          // Frame RTU berakhir saat jeda antar-byte; dua putaran sepi
          // (~30 ms) setelah ada data dianggap frame lengkap.
          if (out.isNotEmpty && ++quietRounds >= 2) break;
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      }
    } finally {
      calloc.free(rbuf);
    }
    if (out.isEmpty) throw TimeoutException('Tidak ada respons dari sensor');
    return out.toBytes();
  }

  void close() => _libc.lookupFunction<_Close, _CloseDart>('close')(_fd);
}
