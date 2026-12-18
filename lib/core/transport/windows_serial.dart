import 'dart:async';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';

// Port COM Windows lewat Win32 (kernel32). Belum teruji hardware nyata.
typedef _CreateFileW = IntPtr Function(
  Pointer<Utf16>,
  Uint32,
  Uint32,
  Pointer,
  Uint32,
  Uint32,
  IntPtr,
);
typedef _CreateFileWDart = int Function(
  Pointer<Utf16>,
  int,
  int,
  Pointer,
  int,
  int,
  int,
);
typedef _CloseHandle = Int32 Function(IntPtr);
typedef _CloseHandleDart = int Function(int);
typedef _ReadWrite = Int32 Function(
  IntPtr,
  Pointer<Uint8>,
  Uint32,
  Pointer<Uint32>,
  Pointer,
);
typedef _ReadWriteDart = int Function(
  int,
  Pointer<Uint8>,
  int,
  Pointer<Uint32>,
  Pointer,
);
typedef _SetCommState = Int32 Function(IntPtr, Pointer<Uint8>);
typedef _SetCommStateDart = int Function(int, Pointer<Uint8>);
typedef _Purge = Int32 Function(IntPtr, Uint32);
typedef _PurgeDart = int Function(int, int);

class WindowsSerial {
  final int _handle;
  final DynamicLibrary _kernel32;
  WindowsSerial._(this._handle, this._kernel32);

  static DynamicLibrary get _kernel => DynamicLibrary.open('kernel32.dll');

  // QueryDosDevice menjawab port COM mana yang benar-benar ada.
  static List<String> listPorts() {
    try {
      final kernel32 = _kernel;
      final query = kernel32
          .lookupFunction<
            Uint32 Function(Pointer<Utf16>, Pointer<Utf16>, Uint32),
            int Function(Pointer<Utf16>, Pointer<Utf16>, int)
          >('QueryDosDeviceW');
      final ports = <String>[];
      final deviceBuffer = calloc<Uint16>(512);
      for (var i = 1; i <= 32; i++) {
        final name = 'COM$i'.toNativeUtf16();
        final found = query(name, deviceBuffer.cast<Utf16>(), 512);
        calloc.free(name);
        if (found > 0) ports.add('COM$i');
      }
      calloc.free(deviceBuffer);
      return ports;
    } catch (_) {
      return [for (var i = 1; i <= 10; i++) 'COM$i'];
    }
  }

  static WindowsSerial open(
    String port,
    int baud,
    String parity,
    int stopBits,
  ) {
    final kernel32 = _kernel;
    final createFile = kernel32.lookupFunction<_CreateFileW, _CreateFileWDart>(
      'CreateFileW',
    );
    final devicePath = '\\\\.\\$port'.toNativeUtf16();
    // GENERIC_READ | GENERIC_WRITE, OPEN_EXISTING
    final handle = createFile(
      devicePath,
      0x80000000 | 0x40000000,
      0,
      nullptr,
      3,
      0,
      0,
    );
    calloc.free(devicePath);
    if (handle == -1)
      throw StateError(
        'Tidak bisa membuka $port (mungkin dipakai aplikasi lain)',
      );

    // DCB 28 byte: DCBlength, BaudRate, flags, wReserved, XonLim, XoffLim,
    // ByteSize, Parity, StopBits, XonChar, XoffChar, ErrorChar, EofChar, EvtChar, wReserved1
    final dcb = calloc<Uint8>(28);
    final dcbFields = dcb.asTypedList(28).buffer.asByteData();
    dcbFields.setUint32(0, 28, Endian.little);
    dcbFields.setUint32(4, baud, Endian.little);
    dcbFields.setUint32(8, 0x00000001, Endian.little); // fBinary
    dcbFields.setUint16(12, 0, Endian.little);
    dcbFields.setUint16(14, 2048, Endian.little);
    dcbFields.setUint16(16, 512, Endian.little);
    dcbFields.setUint8(18, 8); // ByteSize
    dcbFields.setUint8(
      19,
      parity == 'E'
          ? 2
          : parity == 'O'
          ? 1
          : 0,
    );
    dcbFields.setUint8(20, stopBits == 2 ? 2 : 0);
    final setCommState = kernel32
        .lookupFunction<_SetCommState, _SetCommStateDart>('SetCommState');
    final configured = setCommState(handle, dcb);
    calloc.free(dcb);
    if (configured == 0) {
      kernel32.lookupFunction<_CloseHandle, _CloseHandleDart>('CloseHandle')(
        handle,
      );
      throw StateError('Gagal mengatur $port $baud 8$parity$stopBits');
    }
    // COMMTIMEOUTS: ReadInterval 50ms, total multiplier 10, constant 200
    final timeouts = calloc<Uint8>(20);
    final timeoutFields = timeouts.asTypedList(20).buffer.asByteData();
    timeoutFields.setUint32(0, 50, Endian.little);
    timeoutFields.setUint32(4, 10, Endian.little);
    timeoutFields.setUint32(8, 200, Endian.little);
    timeoutFields.setUint32(12, 10, Endian.little);
    timeoutFields.setUint32(16, 200, Endian.little);
    kernel32.lookupFunction<_SetCommState, _SetCommStateDart>(
      'SetCommTimeouts',
    )(handle, timeouts);
    calloc.free(timeouts);
    return WindowsSerial._(handle, kernel32);
  }

  Future<Uint8List> transact(Uint8List frame, Duration timeout) async {
    final purge = _kernel32.lookupFunction<_Purge, _PurgeDart>('PurgeComm');
    purge(_handle, 0x0008 | 0x0004); // RXCLEAR|TXCLEAR
    final writeFile = _kernel32.lookupFunction<_ReadWrite, _ReadWriteDart>(
      'WriteFile',
    );
    final readFile = _kernel32.lookupFunction<_ReadWrite, _ReadWriteDart>(
      'ReadFile',
    );
    final writeBuffer = calloc<Uint8>(frame.length);
    writeBuffer.asTypedList(frame.length).setAll(0, frame);
    final bytesWritten = calloc<Uint32>();
    final writeOk = writeFile(
      _handle,
      writeBuffer,
      frame.length,
      bytesWritten,
      nullptr,
    );
    calloc.free(writeBuffer);
    calloc.free(bytesWritten);
    if (writeOk == 0) throw StateError('Gagal menulis ke port serial');

    final received = BytesBuilder();
    final deadline = DateTime.now().add(timeout);
    final readBuffer = calloc<Uint8>(256);
    final bytesRead = calloc<Uint32>();
    try {
      while (DateTime.now().isBefore(deadline)) {
        final readOk = readFile(_handle, readBuffer, 256, bytesRead, nullptr);
        if (readOk != 0 && bytesRead.value > 0) {
          received.add(readBuffer.asTypedList(bytesRead.value).toList());
          // Frame Modbus RTU: jeda antar-byte menandai akhir; cukup tunggu singkat.
          await Future<void>.delayed(const Duration(milliseconds: 30));
          final secondReadOk = readFile(
            _handle,
            readBuffer,
            256,
            bytesRead,
            nullptr,
          );
          if (secondReadOk == 0 || bytesRead.value == 0) break;
          received.add(readBuffer.asTypedList(bytesRead.value).toList());
        } else {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      }
    } finally {
      calloc.free(readBuffer);
      calloc.free(bytesRead);
    }
    if (received.isEmpty) {
      throw TimeoutException('Tidak ada respons dari sensor');
    }
    return received.toBytes();
  }

  void close() => _kernel32.lookupFunction<_CloseHandle, _CloseHandleDart>(
    'CloseHandle',
  )(_handle);
}

class WindowsSerialTransport implements SerialTransport {
  WindowsSerial? _port;

  @override
  String get name => 'Serial COM (Windows)';

  @override
  String get diagnostics => 'COM Windows, setting dari formulir koneksi.';

  @override
  int get lastFrameErrors => 0;

  @override
  bool get isOpen => _port != null;

  @override
  Future<List<String>> listPorts() async => WindowsSerial.listPorts();

  @override
  Future<void> open(String port, SerialSettings settings) async {
    _port = WindowsSerial.open(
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
