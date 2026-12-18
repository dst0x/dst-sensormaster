import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

// Serial port Linux (/dev/ttyUSB*, /dev/ttyACM*) lewat libc termios.
// Pengguna harus bisa mengakses device-nya, biasanya lewat grup dialout:
//   sudo usermod -aG dialout $USER   (lalu logout/login ulang)
// open() dan ioctl() variadic di C. Tanpa VarArgs, Dart FFI bisa
// salah menyusun register argumen dan crash native di sebagian
// mesin, jadi tanda tangannya ditulis persis seperti header libc.
typedef _Open = Int32 Function(Pointer<Utf8>, Int32, VarArgs<(Int32,)>);
typedef _OpenDart = int Function(Pointer<Utf8>, int, int);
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
typedef _Ioctl = Int32 Function(Int32, Uint64, VarArgs<(Pointer<Int32>,)>);
typedef _IoctlDart = int Function(int, int, Pointer<Int32>);
typedef _ErrnoLoc = Pointer<Int32> Function();
typedef _StrError = Pointer<Utf8> Function(Int32);
typedef _StrErrorDart = Pointer<Utf8> Function(int);

class LinuxSerial {
  final int _fileDescriptor;
  bool _closed = false;
  bool _descriptorClosed = false;
  int _activeTransactions = 0;
  LinuxSerial._(this._fileDescriptor);

  // libc dan fungsi-fungsinya dicache sekali. lookupFunction tiap
  // transaksi/polling membuang waktu dan memperbanyak permukaan
  // error native tanpa manfaat.
  static final DynamicLibrary _libc = DynamicLibrary.open('libc.so.6');
  static final _open = _libc.lookupFunction<_Open, _OpenDart>('open');
  static final _close = _libc.lookupFunction<_Close, _CloseDart>('close');
  static final _read = _libc.lookupFunction<_ReadWrite, _ReadWriteDart>('read');
  static final _write = _libc.lookupFunction<_ReadWrite, _ReadWriteDart>(
    'write',
  );
  static final _tcflush = _libc.lookupFunction<_TcFlush, _TcFlushDart>(
    'tcflush',
  );
  static final _errnoLocation = _libc.lookupFunction<_ErrnoLoc, _ErrnoLoc>(
    '__errno_location',
  );

  // Nilai konstanta dari header Linux, ditulis apa adanya.
  static const _oRdwr = 0x0002;
  static const _oNoctty = 0x0100; // 0400
  static const _oNonblock = 0x0800; // 04000
  static const _cs8 = 0x0030; // 060
  static const _cstopb = 0x0040; // 0100
  static const _cread = 0x0080; // 0200
  static const _parenb = 0x0100; // 0400
  static const _parodd = 0x0200; // 01000
  // CLOCAL 004000 oktal. Tanpa ini port menunggu carrier detect
  // (DCD) dan frame tidak benar-benar keluar ke adapter, walau
  // write() tampak berhasil. mbpoll/libmodbus memasang CLOCAL.
  static const _clocal = 0x0800;
  static const _tcsanow = 0;
  static const _tcioflush = 2;

  // termios tidak menerima angka baud langsung, melainkan kode Bxxxx.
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

  static int _errno() {
    try {
      return _errnoLocation().value;
    } catch (_) {
      return 0;
    }
  }

  static String _errnoText() {
    try {
      final errorNumber = _errno();
      final strerror = _libc.lookupFunction<_StrError, _StrErrorDart>(
        'strerror',
      );
      return '${strerror(errorNumber).toDartString()} (errno $errorNumber)';
    } catch (_) {
      return 'error tidak diketahui';
    }
  }

  // EAGAIN/EWOULDBLOCK dan EINTR bukan kegagalan, coba lagi sampai
  // deadline. Selain itu port-nya yang bermasalah: adapter dicabut
  // (EIO), fd sudah ditutup (EBADF), dan seterusnya.
  static bool _retryable(int errorNumber) =>
      errorNumber == 11 || errorNumber == 4;

  static List<String> listPorts() {
    final ports = <String>[];
    try {
      for (final device in Directory('/dev').listSync()) {
        final name = device.path.split('/').last;
        if (name.startsWith('ttyUSB') || name.startsWith('ttyACM')) {
          ports.add(device.path);
        }
      }
    } catch (_) {}
    ports.sort();
    return ports;
  }

  static LinuxSerial open(String port, int baud, String parity, int stopBits) {
    if (port.isEmpty) {
      throw StateError(
        'Port belum dipilih. Colok adapter USB-RS485, tekan refresh '
        'port, lalu pilih /dev/ttyUSB0 atau /dev/ttyACM0.',
      );
    }
    final nativePath = port.toNativeUtf8();
    final fileDescriptor = _open(nativePath, _oRdwr | _oNoctty | _oNonblock, 0);
    calloc.free(nativePath);
    if (fileDescriptor < 0) {
      throw StateError(
        'Tidak bisa membuka $port: ${_errnoText()}. '
        'Pastikan adapter terhubung dan '
        'pengguna masuk grup dialout (sudo usermod -aG dialout \$USER, '
        'lalu login ulang).',
      );
    }

    // struct termios glibc: c_iflag/c_oflag/c_cflag/c_lflag (4x uint32),
    // c_line (uint8), c_cc[32], padding, c_ispeed/c_ospeed (uint32).
    final termios = calloc<Uint8>(128);
    try {
      final tcgetattr = _libc.lookupFunction<_TcAttr, _TcAttrDart>('tcgetattr');
      if (tcgetattr(fileDescriptor, termios) != 0) {
        throw StateError('tcgetattr $port gagal: ${_errnoText()}');
      }
      final fields = termios.asTypedList(128).buffer.asByteData();
      // Mode raw: byte Modbus harus lewat apa adanya, tanpa echo,
      // tanpa ditafsirkan terminal.
      fields.setUint32(0, 0, Endian.little); // c_iflag
      fields.setUint32(4, 0, Endian.little); // c_oflag
      var controlFlags = _cs8 | _cread | _clocal;
      if (stopBits == 2) controlFlags |= _cstopb;
      if (parity == 'E') controlFlags |= _parenb;
      if (parity == 'O') controlFlags |= _parenb | _parodd;
      fields.setUint32(8, controlFlags, Endian.little); // c_cflag
      fields.setUint32(12, 0, Endian.little); // c_lflag
      // c_cc mulai offset 17; VTIME=5 (offset 22), VMIN=6 (offset 23).
      fields.setUint8(22, 1); // VTIME: tunggu maks 0,1 detik
      fields.setUint8(23, 0); // VMIN 0: read langsung kembali
      final baudCode = _baudCode(baud);
      final cfsetispeed = _libc.lookupFunction<_CfSpeed, _CfSpeedDart>(
        'cfsetispeed',
      );
      final cfsetospeed = _libc.lookupFunction<_CfSpeed, _CfSpeedDart>(
        'cfsetospeed',
      );
      if (cfsetispeed(termios, baudCode) != 0 ||
          cfsetospeed(termios, baudCode) != 0) {
        throw StateError('Gagal mengatur baud $baud di $port');
      }
      final tcsetattr = _libc.lookupFunction<_TcSetAttr, _TcSetAttrDart>(
        'tcsetattr',
      );
      if (tcsetattr(fileDescriptor, _tcsanow, termios) != 0) {
        throw StateError(
          'Gagal mengatur $port $baud 8$parity$stopBits: ${_errnoText()}',
        );
      }
      // DTR tinggi, RTS rendah. Pada adapter RS485 yang arahnya
      // dikendalikan RTS, RTS tinggi terus-menerus mengunci mode
      // kirim dan respons sensor tidak pernah diterima.
      final ioctl = _libc.lookupFunction<_Ioctl, _IoctlDart>('ioctl');
      final dtr = calloc<Int32>()..value = 0x002; // TIOCM_DTR
      final rts = calloc<Int32>()..value = 0x004; // TIOCM_RTS
      try {
        ioctl(fileDescriptor, 0x5416, dtr); // TIOCMBIS
        ioctl(fileDescriptor, 0x5417, rts); // TIOCMBIC
      } catch (_) {
      } finally {
        calloc.free(dtr);
        calloc.free(rts);
      }
      _libc.lookupFunction<_TcFlush, _TcFlushDart>('tcflush')(
        fileDescriptor,
        _tcioflush,
      );
    } catch (_) {
      _close(fileDescriptor);
      rethrow;
    } finally {
      calloc.free(termios);
    }
    return LinuxSerial._(fileDescriptor);
  }

  Future<Uint8List> transact(Uint8List frame, Duration timeout) async {
    if (_closed) throw StateError('Port serial sudah ditutup');
    if (_activeTransactions > 0) {
      throw StateError('Port serial sedang dipakai transaksi lain');
    }
    if (frame.isEmpty || frame.length > 512) {
      throw StateError('Frame Modbus tidak valid (${frame.length} byte)');
    }
    _activeTransactions++;
    try {
      return await _transact(frame, timeout);
    } finally {
      _activeTransactions--;
      _closeDescriptorIfIdle();
    }
  }

  Future<Uint8List> _transact(Uint8List frame, Duration timeout) async {
    final write = _write;
    final read = _read;
    _tcflush(_fileDescriptor, _tcioflush);

    // Satu deadline untuk tulis+baca. Dulu loop tulis mengulang
    // selamanya saat write gagal (adapter dicabut, fd tertutup),
    // jadi future-nya tidak pernah selesai dan aplikasi terasa stuck.
    final deadline = DateTime.now().add(timeout);
    final writeBuffer = calloc<Uint8>(frame.length);
    writeBuffer.asTypedList(frame.length).setAll(0, frame);
    var bytesSent = 0;
    try {
      while (bytesSent < frame.length) {
        if (_closed) throw StateError('Port serial ditutup saat menulis');
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('Menulis ke port serial kehabisan waktu');
        }
        final written = write(
          _fileDescriptor,
          writeBuffer + bytesSent,
          frame.length - bytesSent,
        );
        if (written > 0) {
          bytesSent += written;
        } else if (written < 0 && _retryable(_errno())) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        } else if (written < 0) {
          throw StateError(
            'Gagal menulis ke port serial: ${_errnoText()}. '
            'Adapter mungkin tercabut atau port dipakai aplikasi lain.',
          );
        } else {
          throw StateError('Gagal menulis ke port serial');
        }
      }
    } finally {
      calloc.free(writeBuffer);
    }

    final received = BytesBuilder();
    final readBuffer = calloc<Uint8>(256);
    try {
      var lastDataAt = DateTime.now();
      while (DateTime.now().isBefore(deadline)) {
        if (_closed) throw StateError('Port serial ditutup saat membaca');
        final bytesRead = read(_fileDescriptor, readBuffer, 256);
        if (bytesRead > 0) {
          received.add(readBuffer.asTypedList(bytesRead).toList());
          lastDataAt = DateTime.now();
          if (_frameComplete(received.toBytes(), frame)) break;
          if (received.length > 512) break;
          // Beri UI kesempatan bernapas kalau bus ramai noise.
          await Future<void>.delayed(const Duration(milliseconds: 2));
        } else if (bytesRead < 0 && !_retryable(_errno())) {
          throw StateError(
            'Gagal membaca port serial: ${_errnoText()}. '
            'Adapter mungkin tercabut.',
          );
        } else {
          // Frame RTU berakhir saat jeda antar-byte. Jeda 60 ms:
          // cukup untuk sensor lambat yang mengirim byte parsial,
          // dan echo TX saja tidak dihitung frame selesai.
          final onlyEcho =
              received.length <= frame.length &&
              _startsWith(
                received.toBytes(),
                frame.sublist(0, received.length),
              );
          if (received.isNotEmpty &&
              !onlyEcho &&
              DateTime.now().difference(lastDataAt).inMilliseconds >= 60) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
    } finally {
      calloc.free(readBuffer);
    }
    var response = received.toBytes();
    if (_startsWith(response, frame) && response.length > frame.length) {
      response = response.sublist(frame.length);
    }
    if (response.isEmpty) {
      throw TimeoutException(
        'Tidak ada respons dari sensor. Periksa kabel A/B, power, '
        'slave ID, dan setting baud/parity/stop bit.',
      );
    }
    return response;
  }

  // Respons baca register lengkap begitu byteCount terpenuhi;
  // exception 5 byte, echo tulis 8 byte. Keluar lebih awal bikin
  // polling dan scan tidak menunggu jeda sepi tiap frame.
  static bool _frameComplete(List<int> frame, List<int> request) {
    // Adapter yang menggemakan TX: echo saja belum respons, tunggu
    // frame berikutnya.
    if (frame.length <= request.length &&
        _startsWith(frame, request.sublist(0, frame.length))) {
      return false;
    }
    final body = _startsWith(frame, request)
        ? frame.sublist(request.length)
        : frame;
    if (body.length < 5) return false;
    frame = body;
    if (frame[1] & 0x80 != 0) return frame.length >= 5;
    if (frame[1] == 3 || frame[1] == 4) {
      return frame.length >= 3 + frame[2] + 2;
    }
    return frame.length >= 8;
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _closeDescriptorIfIdle();
  }

  // Descriptor baru benar-benar ditutup setelah transaksi berjalan
  // selesai. Menutup fd di tengah transaksi berbahaya: nomor fd
  // bisa dipakai ulang port berikutnya, lalu transaksi lama membaca
  // dari port yang salah atau menutup port baru.
  void _closeDescriptorIfIdle() {
    if (!_closed || _descriptorClosed || _activeTransactions > 0) return;
    _descriptorClosed = true;
    _close(_fileDescriptor);
  }
}

class LinuxSerialTransport implements SerialTransport {
  LinuxSerial? _port;

  @override
  String get name => 'Serial USB (Linux)';

  @override
  bool get isOpen => _port != null;

  @override
  Future<List<String>> listPorts() async => LinuxSerial.listPorts();

  @override
  Future<void> open(String port, SerialSettings settings) async {
    _port?.close();
    _port = LinuxSerial.open(
      port,
      settings.baudRate,
      settings.parity,
      settings.stopBits,
    );
  }

  @override
  Future<void> close() async {
    _port?.close();
    _port = null;
  }

  @override
  Future<Uint8List> transact(
    Uint8List frame, {
    Duration timeout = const Duration(milliseconds: 800),
  }) {
    final port = _port;
    if (port == null) throw StateError('Port belum dibuka');
    return port.transact(frame, timeout);
  }
}
