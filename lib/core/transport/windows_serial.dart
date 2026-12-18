import 'dart:async';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Serial port Windows lewat Win32 API (kernel32) dengan dart:ffi.
/// Hanya dipanggil saat Platform.isWindows.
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
  final DynamicLibrary _k;
  WindowsSerial._(this._handle, this._k);

  static DynamicLibrary get _kernel => DynamicLibrary.open('kernel32.dll');

  /// Daftar COM yang ada: QueryDosDevice untuk COM1..COM32.
  static List<String> listPorts() {
    try {
      final k = _kernel;
      final query = k
          .lookupFunction<
            Uint32 Function(Pointer<Utf16>, Pointer<Utf16>, Uint32),
            int Function(Pointer<Utf16>, Pointer<Utf16>, int)
          >('QueryDosDeviceW');
      final ports = <String>[];
      final buf = calloc<Uint16>(512);
      for (var i = 1; i <= 32; i++) {
        final name = 'COM$i'.toNativeUtf16();
        final r = query(name, buf.cast<Utf16>(), 512);
        calloc.free(name);
        if (r > 0) ports.add('COM$i');
      }
      calloc.free(buf);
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
    final k = _kernel;
    final createFile = k.lookupFunction<_CreateFileW, _CreateFileWDart>(
      'CreateFileW',
    );
    final path = '\\\\.\\$port'.toNativeUtf16();
    // GENERIC_READ|WRITE, OPEN_EXISTING
    final h = createFile(path, 0x80000000 | 0x40000000, 0, nullptr, 3, 0, 0);
    calloc.free(path);
    if (h == -1)
      throw StateError(
        'Tidak bisa membuka $port (mungkin dipakai aplikasi lain)',
      );

    // DCB 28 byte: DCBlength, BaudRate, flags, wReserved, XonLim, XoffLim,
    // ByteSize, Parity, StopBits, XonChar, XoffChar, ErrorChar, EofChar, EvtChar, wReserved1
    final dcb = calloc<Uint8>(28);
    final bd = dcb.asTypedList(28).buffer.asByteData();
    bd.setUint32(0, 28, Endian.little);
    bd.setUint32(4, baud, Endian.little);
    bd.setUint32(8, 0x00000001, Endian.little); // fBinary
    bd.setUint16(12, 0, Endian.little);
    bd.setUint16(14, 2048, Endian.little);
    bd.setUint16(16, 512, Endian.little);
    bd.setUint8(18, 8); // ByteSize
    bd.setUint8(
      19,
      parity == 'E'
          ? 2
          : parity == 'O'
          ? 1
          : 0,
    );
    bd.setUint8(20, stopBits == 2 ? 2 : 0);
    final setState = k.lookupFunction<_SetCommState, _SetCommStateDart>(
      'SetCommState',
    );
    final ok = setState(h, dcb);
    calloc.free(dcb);
    if (ok == 0) {
      k.lookupFunction<_CloseHandle, _CloseHandleDart>('CloseHandle')(h);
      throw StateError('Gagal mengatur $port $baud 8$parity$stopBits');
    }
    // COMMTIMEOUTS: ReadInterval 50ms, total multiplier 10, constant 200
    final to = calloc<Uint8>(20);
    final td = to.asTypedList(20).buffer.asByteData();
    td.setUint32(0, 50, Endian.little);
    td.setUint32(4, 10, Endian.little);
    td.setUint32(8, 200, Endian.little);
    td.setUint32(12, 10, Endian.little);
    td.setUint32(16, 200, Endian.little);
    k.lookupFunction<_SetCommState, _SetCommStateDart>('SetCommTimeouts')(
      h,
      to,
    );
    calloc.free(to);
    return WindowsSerial._(h, k);
  }

  Future<Uint8List> transact(Uint8List frame, Duration timeout) async {
    final purge = _k.lookupFunction<_Purge, _PurgeDart>('PurgeComm');
    purge(_handle, 0x0008 | 0x0004); // RXCLEAR|TXCLEAR
    final write = _k.lookupFunction<_ReadWrite, _ReadWriteDart>('WriteFile');
    final read = _k.lookupFunction<_ReadWrite, _ReadWriteDart>('ReadFile');
    final wbuf = calloc<Uint8>(frame.length);
    wbuf.asTypedList(frame.length).setAll(0, frame);
    final written = calloc<Uint32>();
    final ok = write(_handle, wbuf, frame.length, written, nullptr);
    calloc.free(wbuf);
    calloc.free(written);
    if (ok == 0) throw StateError('Gagal menulis ke port serial');

    final out = BytesBuilder();
    final deadline = DateTime.now().add(timeout);
    final rbuf = calloc<Uint8>(256);
    final got = calloc<Uint32>();
    try {
      while (DateTime.now().isBefore(deadline)) {
        final r = read(_handle, rbuf, 256, got, nullptr);
        if (r != 0 && got.value > 0) {
          out.add(rbuf.asTypedList(got.value).toList());
          // Frame Modbus RTU: jeda antar-byte menandai akhir; cukup tunggu singkat.
          await Future<void>.delayed(const Duration(milliseconds: 30));
          final r2 = read(_handle, rbuf, 256, got, nullptr);
          if (r2 == 0 || got.value == 0) break;
          out.add(rbuf.asTypedList(got.value).toList());
        } else {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      }
    } finally {
      calloc.free(rbuf);
      calloc.free(got);
    }
    if (out.isEmpty) throw TimeoutException('Tidak ada respons dari sensor');
    return out.toBytes();
  }

  void close() =>
      _k.lookupFunction<_CloseHandle, _CloseHandleDart>('CloseHandle')(_handle);
}
