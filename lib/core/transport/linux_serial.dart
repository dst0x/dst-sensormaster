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
typedef _IoctlBuf = Int32 Function(Int32, Uint64, VarArgs<(Pointer<Uint8>,)>);
typedef _IoctlBufDart = int Function(int, int, Pointer<Uint8>);
typedef _ErrnoLoc = Pointer<Int32> Function();
typedef _StrError = Pointer<Utf8> Function(Int32);
typedef _StrErrorDart = Pointer<Utf8> Function(int);

class LinuxSerial {
  final int _fileDescriptor;
  final String diagnostics;
  int lastFrameErrors = 0;
  bool _closed = false;
  bool _descriptorClosed = false;
  int _activeTransactions = 0;
  LinuxSerial._(this._fileDescriptor, this.diagnostics);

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
  static const _parmrk = 0x0008; // 010
  static const _inpck = 0x0010; // 020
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
  static const _tciflush = 0;
  static const _tcioflush = 2;
  static const _hupcl = 0x0400; // 002000
  // BOTHER 0010000 oktal: baud ditulis numerik di c_ispeed/c_ospeed
  // struct termios2, bukan kode Bxxxx. Di CH340 jalur kode B9600
  // pernah terpasang sebagai speed 13 baud (stty di lapangan),
  // frame tidak pernah keluar pada baud yang benar. Numerik
  // menghindari terjemahan CBAUD sama sekali dan bisa diverifikasi
  // dengan membaca balik.
  static const _bother = 0x1000;
  static const _tcgets2 = 0x802C542A;
  static const _tcsets2 = 0x402C542B;
  static const _tiocmget = 0x5415;
  static const _tiocoutq = 0x5411;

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

    // Jalur utama: termios2 + BOTHER, baud numerik, lalu baca balik
    // untuk membuktikan baud yang terpasang. DTR/RTS sengaja tidak
    // disentuh, sama seperti libmodbus/mbpoll yang terbukti bisa
    // membaca sensor ini: adapter CH340 RS485 umumnya arah
    // otomatis, dan memaksa RTS bisa mengunci arah bus.
    var diagnostics = '';
    try {
      diagnostics = _configureTermios2(
        fileDescriptor,
        port,
        baud,
        parity,
        stopBits,
      );
    } catch (_) {
      try {
        diagnostics = _configureTermios(
          fileDescriptor,
          port,
          baud,
          parity,
          stopBits,
        );
      } catch (_) {
        _close(fileDescriptor);
        rethrow;
      }
    }
    _tcflush(fileDescriptor, _tcioflush);
    return LinuxSerial._(fileDescriptor, diagnostics);
  }

  // struct termios2 kernel: c_iflag/c_oflag/c_cflag/c_lflag,
  // c_line, c_cc[19], c_ispeed, c_ospeed (total 44 byte).
  static String _configureTermios2(
    int fileDescriptor,
    String port,
    int baud,
    String parity,
    int stopBits,
  ) {
    final ioctl = _libc.lookupFunction<_IoctlBuf, _IoctlBufDart>('ioctl');
    final termios = calloc<Uint8>(44);
    try {
      if (ioctl(fileDescriptor, _tcgets2, termios) != 0) {
        throw StateError('TCGETS2 $port gagal: ${_errnoText()}');
      }
      final fields = termios.asTypedList(44).buffer.asByteData();
      // INPCK|PARMRK: byte parity/framing error ditandai
      // 0xFF 0x00 oleh driver, bukan dibuang diam-diam. Itu
      // yang membedakan setting asli sensor dari toleransi
      // penerima saat auto-scan.
      fields.setUint32(0, _inpck | _parmrk, Endian.little);
      fields.setUint32(4, 0, Endian.little); // c_oflag raw
      var controlFlags = _bother | _cs8 | _cread | _clocal | _hupcl;
      if (stopBits == 2) controlFlags |= _cstopb;
      if (parity == 'E') controlFlags |= _parenb;
      if (parity == 'O') controlFlags |= _parenb | _parodd;
      fields.setUint32(8, controlFlags, Endian.little); // c_cflag
      fields.setUint32(12, 0, Endian.little); // c_lflag raw
      // c_cc mulai offset 17; VTIME=5 (offset 22), VMIN=6 (offset 23).
      fields.setUint8(22, 1);
      fields.setUint8(23, 0);
      fields.setUint32(36, baud, Endian.little); // c_ispeed numerik
      fields.setUint32(40, baud, Endian.little); // c_ospeed numerik
      if (ioctl(fileDescriptor, _tcsets2, termios) != 0) {
        throw StateError('TCSETS2 $port gagal: ${_errnoText()}');
      }
      // Baca balik: baud efektif harus sama dengan yang diminta.
      // Kalau driver mengembalikan angka lain (mis. 13), itu
      // kelihatan di log debug, bukan timeout diam-diam.
      if (ioctl(fileDescriptor, _tcgets2, termios) != 0) {
        throw StateError('TCGETS2 ulang $port gagal: ${_errnoText()}');
      }
      final effectiveIn = fields.getUint32(36, Endian.little);
      final effectiveOut = fields.getUint32(40, Endian.little);
      final effectiveFlags = fields.getUint32(8, Endian.little);
      return 'Port $port baud efektif masuk $effectiveIn keluar '
          '$effectiveOut (diminta $baud 8$parity$stopBits), '
          'c_cflag 0x${effectiveFlags.toRadixString(16)}, '
          '${_modemLines(fileDescriptor)}.';
    } finally {
      calloc.free(termios);
    }
  }

  // Cadangan untuk kernel/driver tanpa termios2: jalur glibc lama.
  static String _configureTermios(
    int fileDescriptor,
    String port,
    int baud,
    String parity,
    int stopBits,
  ) {
    final termios = calloc<Uint8>(128);
    try {
      final tcgetattr = _libc.lookupFunction<_TcAttr, _TcAttrDart>('tcgetattr');
      if (tcgetattr(fileDescriptor, termios) != 0) {
        throw StateError('tcgetattr $port gagal: ${_errnoText()}');
      }
      final fields = termios.asTypedList(128).buffer.asByteData();
      fields.setUint32(0, _inpck | _parmrk, Endian.little);
      fields.setUint32(4, 0, Endian.little);
      var controlFlags = _cs8 | _cread | _clocal | _hupcl;
      if (stopBits == 2) controlFlags |= _cstopb;
      if (parity == 'E') controlFlags |= _parenb;
      if (parity == 'O') controlFlags |= _parenb | _parodd;
      fields.setUint32(8, controlFlags, Endian.little);
      fields.setUint32(12, 0, Endian.little);
      fields.setUint8(22, 1);
      fields.setUint8(23, 0);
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
      return 'Port $port baud $baud 8$parity$stopBits (jalur termios '
          'glibc, termios2 tidak tersedia), '
          '${_modemLines(fileDescriptor)}.';
    } finally {
      calloc.free(termios);
    }
  }

  static String _modemLines(int fileDescriptor) {
    final ioctl = _libc.lookupFunction<_Ioctl, _IoctlDart>('ioctl');
    final status = calloc<Int32>();
    try {
      if (ioctl(fileDescriptor, _tiocmget, status) != 0) {
        return 'status DTR/RTS tidak terbaca';
      }
      final dtr = status.value & 0x002 != 0;
      final rts = status.value & 0x004 != 0;
      return 'DTR ${dtr ? 'tinggi' : 'rendah'}, '
          'RTS ${rts ? 'tinggi' : 'rendah'} (tidak dipaksa, '
          'mengikuti default adapter seperti mbpoll)';
    } catch (_) {
      return 'status DTR/RTS tidak terbaca';
    } finally {
      calloc.free(status);
    }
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
    // Buang sisa byte lama di buffer masuk saja. TCIOFLUSH juga
    // membuang antrean keluar, tidak perlu di sini.
    _tcflush(_fileDescriptor, _tciflush);
    // Jeda sepi RTU 3,5 karakter sebelum frame, supaya sensor dan
    // adapter arah-otomatis sempat berbalik arah.
    await Future<void>.delayed(const Duration(milliseconds: 5));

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
    // Tunggu antrean keluar benar-benar terkirim (pengganti
    // tcdrain yang memblokir). Di CH340 write() kembali saat byte
    // masih di antrean USB; membaca terlalu dini tidak masalah,
    // tapi memastikan frame keluar membantu diagnosis dan arah
    // RS485. Batas 150 ms, lewat itu lanjut membaca saja.
    final ioctl = _libc.lookupFunction<_Ioctl, _IoctlDart>('ioctl');
    final queued = calloc<Int32>();
    try {
      final drainDeadline = DateTime.now().add(
        const Duration(milliseconds: 150),
      );
      while (DateTime.now().isBefore(drainDeadline)) {
        if (ioctl(_fileDescriptor, _tiocoutq, queued) != 0) break;
        if (queued.value <= 0) break;
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    } catch (_) {
    } finally {
      calloc.free(queued);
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
          if (_frameComplete(_stripErrorMarks(received.toBytes()).$1, frame)) {
            break;
          }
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
          final strippedSoFar = _stripErrorMarks(received.toBytes()).$1;
          final onlyEcho =
              strippedSoFar.length <= frame.length &&
              _startsWith(
                strippedSoFar,
                frame.sublist(0, strippedSoFar.length),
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
    final stripped = _stripErrorMarks(received.toBytes());
    lastFrameErrors = stripped.$2;
    var response = stripped.$1;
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

  // Lepas penanda PARMRK: 0xFF 0x00 xx berarti byte xx datang
  // dengan parity/framing error, 0xFF 0xFF berarti byte 0xFF asli.
  static (Uint8List, int) _stripErrorMarks(List<int> raw) {
    final bytes = <int>[];
    var errors = 0;
    var i = 0;
    while (i < raw.length) {
      if (raw[i] == 0xFF && i + 1 < raw.length && raw[i + 1] == 0x00) {
        errors++;
        if (i + 2 < raw.length) bytes.add(raw[i + 2]);
        i += 3;
      } else if (raw[i] == 0xFF && i + 1 < raw.length && raw[i + 1] == 0xFF) {
        bytes.add(0xFF);
        i += 2;
      } else {
        bytes.add(raw[i]);
        i++;
      }
    }
    return (Uint8List.fromList(bytes), errors);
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
  @override
  String get diagnostics => _port?.diagnostics ?? '';

  @override
  int get lastFrameErrors => _port?.lastFrameErrors ?? 0;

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
