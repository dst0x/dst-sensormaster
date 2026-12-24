import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/app/parameter_settings.dart';
import 'package:sensor_modbus/core/modbus/modbus_crc.dart';
import 'package:sensor_modbus/core/modbus/modbus_frame.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/core/transport/simulation_transport.dart';
import 'package:sensor_modbus/core/transport/transport_factory.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/calibration.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_assets.dart';
import 'package:sensor_modbus/features/calibration/calibration_page.dart';
import 'package:sensor_modbus/features/catalog/catalog_view.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';
import 'package:sensor_modbus/features/config/config_form.dart';
import 'package:sensor_modbus/features/home/app_menu_bar.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';
import 'package:sensor_modbus/features/home/detected_sensors_card.dart';
import 'package:sensor_modbus/features/home/frame_log_card.dart';
import 'package:sensor_modbus/features/home/parameter_grid.dart';
import 'package:sensor_modbus/features/home/parameter_picker_panel.dart';
import 'package:sensor_modbus/features/home/profile_card.dart';
import 'package:sensor_modbus/features/home/scan_matching.dart';
import 'package:sensor_modbus/features/home/scan_page.dart';
import 'package:sensor_modbus/shared/widgets/glass_nav_bar.dart';

// Setting auto-scan. Baud diurutkan dari yang paling sering dipakai
// sensor di lapangan, jadi yang cocok ketemu lebih dulu.
const _scanBaudRates = [9600, 4800, 19200, 38400, 115200, 2400];
const _scanSlaveIdMax = 255;

// Timeout/jeda probe ada di scan_matching.dart: datasheet
// W87XM mewajibkan jeda antar frame >=500 ms, timeout lama
// 250 ms membuat sensor itu diam bila ada sensor lain di bus.
Duration _probeTimeout(int baudRate) => probeTimeout(baudRate);

// Kombinasi setting diurutkan dari yang paling sering di lapangan
// (8N1 dulu semua baud), bukan baud luar parity dalam, supaya
// sensor ketemu di menit pertama bukan setelah 36 kombinasi.
final _scanCombinations = <(int, String, int)>[
  for (final baud in _scanBaudRates) (baud, 'N', 1),
  for (final baud in _scanBaudRates) (baud, 'E', 1),
  for (final baud in _scanBaudRates) (baud, 'O', 1),
  for (final baud in _scanBaudRates) (baud, 'N', 2),
  for (final baud in _scanBaudRates) (baud, 'E', 2),
  for (final baud in _scanBaudRates) (baud, 'O', 2),
];
const _pollInterval = Duration(seconds: 1);
const _maxFrameLogLines = 60;

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _assets = const SensorAssets();

  int _selectedTab = 0;
  SensorProfile _profile = builtinProfiles.first;
  final List<SensorProfile> _customProfiles = [];
  List<SensorProfile> _extractedProfiles = [];
  List<CatalogEntry> _catalogEntries = [];
  int _catalogTotalFiles = 0;

  bool _simulation = true;
  // Selama ganti mode, switch dikunci: putus koneksi lama dulu,
  // jangan sampai dua pergantian mode berebut port yang sama.
  bool _switchingMode = false;
  SerialTransport? _transport;
  SimulationTransport? _virtualSensor;
  String? _selectedPort;
  List<String> _availablePorts = [];
  int _slaveId = 1;
  SerialSettings _serialSettings = const SerialSettings(9600, 'N', 1);
  bool _connected = false;
  // Parameter panel kanan per profil; belum ada pilihan berarti
  // parameter utama saja yang ditampilkan.
  Map<String, Set<String>> _selectedParameters = {};
  Timer? _pollTimer;
  bool _reading = false;
  // Nilai polling dan log frame lewat notifier: yang rebuild hanya
  // grid parameter dan kartu debug, bukan seluruh halaman.
  final _readings = ValueNotifier<Map<String, double>>(const {});
  final _frameLogLines = ValueNotifier<List<String>>(const []);
  DateTime? _lastBusActivity;
  final _lastReadAt = ValueNotifier<DateTime?>(null);
  String _statusText =
      'Belum terhubung. Pilih profil, lalu Hubungkan lewat '
      'menu Connect (mode Simulasi bisa dicoba tanpa hardware).';

  bool _scanning = false;
  // Naik tiap scan dibatalkan; loop scan lama berhenti di putaran
  // berikutnya, tidak berebut port dengan polling/koneksi baru.
  int _scanGeneration = 0;
  int _consecutiveReadErrors = 0;
  // Satu transaksi bus pada satu waktu: polling, scan, dan tulis
  // konfigurasi antre, frame tidak saling menyela di kabel yang sama.
  Future<void> _busQueue = Future.value();
  bool _hasScanned = false;
  String _scanProgress = '';
  final List<String> _scanMessages = [];
  final List<DetectedSensor> _detectedSensors = [];

  List<SensorProfile>? _allProfilesCache;

  List<SensorProfile> get _allProfiles => _allProfilesCache ??= [
    ...builtinProfiles,
    ..._extractedProfiles,
    ..._customProfiles,
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    _loadExtractedProfiles();
    _loadParameterSelections();
    // Masuk layar baca langsung scan; pengguna tinggal pilih sensornya.
    _refreshPorts().then((_) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scan(profileOnly: true),
      );
    });
  }

  @override
  void dispose() {
    _scanGeneration++;
    _pollTimer?.cancel();
    _readings.dispose();
    _frameLogLines.dispose();
    _lastReadAt.dispose();
    _transport?.close();
    super.dispose();
  }

  Future<void> _loadExtractedProfiles() async {
    try {
      final profiles = await _assets.loadExtractedProfiles();
      if (!mounted) return;
      setState(() {
        _extractedProfiles = profiles;
        _allProfilesCache = null;
      });
      _logFrame('${profiles.length} profil hasil ekstraksi datasheet dimuat.');
    } catch (error) {
      _logFrame('Profil ekstraksi gagal dimuat: $error');
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await _assets.loadCatalog();
      if (!mounted) return;
      setState(() {
        _catalogTotalFiles = catalog.totalFiles;
        _catalogEntries = catalog.entries;
      });
    } catch (error) {
      _logFrame('Katalog gagal dimuat: $error');
    }
  }

  Future<void> _loadParameterSelections() async {
    final selections = await ParameterSettings.load();
    if (!mounted || selections.isEmpty) return;
    setState(() => _selectedParameters = selections);
  }

  Set<String> get _shownParameterNames {
    final saved = _selectedParameters[_profile.id];
    if (saved != null) return saved;
    return {
      for (final parameter in _profile.parameters)
        if (!parameter.optional) parameter.name,
    };
  }

  void _toggleShownParameter(String name, bool shown) {
    final names = {..._shownParameterNames};
    if (shown) {
      names.add(name);
    } else {
      names.remove(name);
    }
    setState(() {
      _selectedParameters = {..._selectedParameters, _profile.id: names};
    });
    ParameterSettings.save(_selectedParameters);
  }

  void _logFrame(String line) {
    if (!mounted) return;
    final lines = [
      '${DateTime.now().toString().substring(11, 19)}  $line',
      ..._frameLogLines.value,
    ];
    _frameLogLines.value = lines.length > _maxFrameLogLines
        ? lines.sublist(0, _maxFrameLogLines)
        : lines;
  }

  SerialTransport _transportForMode() {
    if (!_simulation) return hardwareTransport();
    final virtualSensor = _virtualSensor ??= SimulationTransport(_profile);
    virtualSensor.profile = _profile;
    return virtualSensor;
  }

  Future<void> _refreshPorts() async {
    try {
      final ports = await _transportForMode().listPorts();
      if (!mounted) return;
      setState(() {
        _availablePorts = ports;
        _selectedPort = ports.isNotEmpty ? ports.first : null;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _statusText = 'Daftar port gagal dibaca: $error');
      }
    }
  }

  void _selectProfile(SensorProfile profile) {
    setState(() {
      _profile = profile;
      _slaveId = profile.defaultSlave;
      _serialSettings = SerialSettings(
        profile.defaultBaud,
        profile.defaultParity,
        profile.defaultStopBits,
      );
      _readings.value = const {};
      _virtualSensor = SimulationTransport(profile);
    });
  }

  Future<T> _onBus<T>(Future<T> Function() action) {
    final result = _busQueue.then((_) => action());
    _busQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  void _cancelScan() {
    if (!_scanning) return;
    _scanGeneration++;
    if (mounted) {
      setState(() {
        _scanning = false;
        _scanProgress = '';
        _scanMessages.add('Scan dibatalkan.');
      });
    }
  }

  Future<void> _connect() async {
    if (_scanning) _cancelScan();
    if (!_simulation && (_selectedPort == null || _selectedPort!.isEmpty)) {
      await _refreshPorts();
      if (_selectedPort == null || _selectedPort!.isEmpty) {
        setState(
          () => _statusText =
              'Port belum ada. Colok adapter USB-RS485, pastikan '
              'muncul /dev/ttyUSB0 atau /dev/ttyACM0, pengguna masuk '
              'grup dialout, lalu refresh port.',
        );
        return;
      }
    }
    try {
      _transport = _transportForMode();
      final transport = _transport!;
      // Buka/tutup port antre di bus yang sama dengan transaksi,
      // supaya fd tidak ditutup/dibuka ulang di tengah polling.
      await _onBus(() => transport.open(_selectedPort ?? '', _serialSettings));
      if (transport.diagnostics.isNotEmpty) {
        _logFrame(transport.diagnostics);
      }
      if (!mounted) return;
      setState(() {
        _connected = true;
        _statusText = _simulation
            ? 'Terhubung ke sensor virtual '
                  '(${_profile.displayName}, slave $_slaveId, '
                  '${_serialSettings.label}).'
            : 'Terhubung ke $_selectedPort, slave $_slaveId, '
                  '${_serialSettings.label}.';
      });
      _consecutiveReadErrors = 0;
      _pollTimer?.cancel();
      _readParameters();
      _pollTimer = Timer.periodic(_pollInterval, (_) => _readParameters());
    } catch (error) {
      if (mounted) setState(() => _statusText = 'Gagal terhubung: $error');
    }
  }

  Future<void> _disconnect() async {
    _pollTimer?.cancel();
    final transport = _transport;
    _transport = null;
    if (transport != null) await _onBus(transport.close);
    if (!mounted) return;
    setState(() {
      _connected = false;
      _statusText = 'Terputus.';
    });
  }

  // Ganti mode Simulasi tidak pernah menghubungkan port sendiri:
  // scan/koneksi lama dibatalkan dan ditutup, lalu aplikasi diam
  // menunggu pengguna menekan Hubungkan atau Scan secara manual.
  // Daftar port hanya dibaca ulang (enumerasi, bukan membuka port)
  // supaya pilihan port langsung siap dipilih.
  Future<void> _setSimulation(bool enabled) async {
    if (_switchingMode) return;
    if (enabled == _simulation && !_connected && !_scanning) return;
    _switchingMode = true;
    try {
      _cancelScan();
      _pollTimer?.cancel();
      final transport = _transport;
      _transport = null;
      if (transport != null) await _onBus(transport.close);
      if (!mounted) return;
      setState(() {
        _simulation = enabled;
        _connected = false;
        // true supaya pindah tab tidak memicu auto-scan; tombol
        // Scan manual tetap bisa dipakai kapan saja.
        _hasScanned = true;
        _detectedSensors.clear();
        _scanMessages.clear();
        _scanProgress = '';
        _readings.value = const {};
        _statusText = enabled
            ? 'Mode Simulasi aktif. Tekan Hubungkan untuk membaca '
                  'sensor virtual, atau Scan untuk memindai.'
            : 'Simulasi dimatikan. Port belum terhubung — '
                  'hubungkan manual lewat menu Connect, atau tekan '
                  'Scan ulang.';
      });
      await _refreshPorts();
    } finally {
      _switchingMode = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _readParameters() async {
    final transport = _transport;
    if (!_connected || _reading || transport == null) return;
    _reading = true;
    try {
      final values = <String, double>{};
      final logLines = <String>[];
      // Parameter berurutan dibaca sekali jalan: Soil 6-in-1 jadi
      // satu frame slave 7 FC03 reg 0x0000 qty 6, bukan enam frame
      // qty 1. Lebih sedikit turnaround RS485, lebih cepat gagal
      // ketahuan kalau sensor diam.
      final sorted =
          _profile.parameters
              .where(
                (parameter) =>
                    !parameter.optional ||
                    _shownParameterNames.contains(parameter.name),
              )
              .toList()
            ..sort((a, b) => a.address.compareTo(b.address));
      var index = 0;
      while (index < sorted.length) {
        final groupStart = sorted[index].address;
        var groupEnd = groupStart + sorted[index].type.registerCount;
        final group = [sorted[index]];
        while (index + 1 < sorted.length &&
            sorted[index + 1].optional == sorted[index].optional &&
            sorted[index + 1].address <= groupEnd &&
            sorted[index + 1].address +
                    sorted[index + 1].type.registerCount -
                    groupStart <=
                32) {
          index++;
          group.add(sorted[index]);
          final end = sorted[index].address + sorted[index].type.registerCount;
          if (end > groupEnd) groupEnd = end;
        }
        index++;
        final request = ModbusFrame.readRegisters(
          _slaveId,
          _profile.function,
          groupStart,
          groupEnd - groupStart,
        );
        logLines.add('TX ${ModbusFrame.hex(request)}');
        final Uint8List response;
        try {
          response = await _onBus(
            () => transport.transact(
              request,
              timeout: const Duration(milliseconds: 900),
            ),
          );
        } catch (error) {
          // Register opsional yang tidak ada di unit tidak boleh
          // menggagalkan parameter utama.
          if (group.first.optional) {
            logLines.add('Opsional dilewati: $error');
            continue;
          }
          for (final line in logLines) {
            _logFrame(line);
          }
          rethrow;
        }
        logLines.add('RX ${ModbusFrame.hex(response)}');
        final parsed = parseRegisterResponse(
          response,
          expectedSlaveId: _slaveId,
        );
        for (final parameter in group) {
          final offset = parameter.address - groupStart;
          values[parameter.name] = decodeRegister(
            parsed.registers.sublist(
              offset,
              offset + parameter.type.registerCount,
            ),
            parameter.type,
            parameter.scale,
            parameter.offset,
            wordSwap: parameter.wordSwap,
            byteSwap: parameter.byteSwap,
          );
        }
      }
      _consecutiveReadErrors = 0;
      if (!mounted) return;
      _readings.value = values;
      for (final line in logLines) {
        _logFrame(line);
      }
      _lastReadAt.value = DateTime.now();
      final status =
          'Membaca ${_profile.displayName}, slave $_slaveId, '
          '${_serialSettings.label}${_simulation ? ' (simulasi)' : ''}.';
      // Status sama tiap polling; setState hanya bila berubah.
      if (status != _statusText && mounted) {
        setState(() => _statusText = status);
      }
    } catch (error) {
      // Parameter pertama saja yang gagal sudah cukup: siklus ini
      // berhenti, tidak menunggu timeout tiap parameter berikutnya.
      _consecutiveReadErrors++;
      _logFrame('ERR $error');
      if (_consecutiveReadErrors >= 5) {
        _pollTimer?.cancel();
        if (mounted) {
          setState(() {
            _connected = false;
            _statusText =
                'Pembacaan berhenti setelah 5x gagal: $error '
                'Periksa kabel A/B, power sensor, port, dan setting '
                'komunikasi, lalu Hubungkan lagi.';
          });
        }
        await _onBus(transport.close);
      } else if (mounted) {
        setState(
          () => _statusText = 'Baca gagal (${_consecutiveReadErrors}x): $error',
        );
      }
    } finally {
      _reading = false;
    }
  }

  // Baca Sensor: scan profil terpilih saja. Tab Auto-Scan:
  // scan semua sensor, tidak terpaku profil (Dani 24 Des).
  Future<void> _scan({required bool profileOnly}) async {
    if (_scanning) return;
    if (!_simulation && (_selectedPort == null || _selectedPort!.isEmpty)) {
      await _refreshPorts();
      if (_selectedPort == null || _selectedPort!.isEmpty) {
        if (!mounted) return;
        setState(() {
          _hasScanned = true;
          _scanMessages
            ..clear()
            ..add(
              'Port belum ada, scan dilewati. Colok adapter USB-RS485, '
              'pastikan pengguna masuk grup dialout, lalu Scan ulang. '
              'Mode Simulasi bisa dicoba tanpa hardware.',
            );
        });
        return;
      }
    }
    if (!mounted) return;
    final generation = ++_scanGeneration;
    bool cancelled() => generation != _scanGeneration || !mounted;
    final wasConnected = _connected;
    _pollTimer?.cancel();
    setState(() {
      _scanning = true;
      _scanMessages.clear();
      _detectedSensors.clear();
    });
    var lastProgressAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      final transport = _transportForMode();
      // Mode profil: satu kombinasi saja, setting bawaan profil
      // terpilih. Mode semua: 36 kombinasi seperti sebelumnya.
      final combinations = profileOnly
          ? <(int, String, int)>[
              (
                _profile.defaultBaud,
                _profile.defaultParity,
                _profile.defaultStopBits,
              ),
            ]
          : _scanCombinations;
      var combinationsDone = 0;
      for (final (baudRate, parity, stopBits) in combinations) {
        if (cancelled()) break;
        combinationsDone++;
        final settings = SerialSettings(baudRate, parity, stopBits);
        // Sensor virtual hanya menjawab di setting-nya sendiri;
        // kombinasi lain dilewati biar scan simulasi tidak lama.
        if (_simulation &&
            _virtualSensor != null &&
            settings != _virtualSensor!.settings) {
          continue;
        }
        await _onBus(() => transport.open(_selectedPort ?? '', settings));
        try {
          // Slave 0 adalah broadcast: W87XM menjawab di 00
          // sebagai alias alamat aslinya, jadi memprobe 0
          // hanya membuat entri hantu. Pindai 1-255 saja.
          for (var slaveId = 1; slaveId <= _scanSlaveIdMax; slaveId++) {
            if (cancelled()) break;
            // Progres diperbarui paling cepat 4x/detik; setState tiap
            // slave membuat halaman dibangun ulang terus-menerus.
            final now = DateTime.now();
            if (now.difference(lastProgressAt).inMilliseconds >= 250 &&
                mounted) {
              lastProgressAt = now;
              setState(
                () => _scanProgress = profileOnly
                    ? 'Memindai profil ${_profile.displayName} '
                          '${settings.label}, slave $slaveId …'
                    : 'Memindai otomatis ${settings.label}, slave '
                          '$slaveId ($combinationsDone/'
                          '${combinations.length} kombinasi) …',
              );
            }
            if (_simulation &&
                _virtualSensor != null &&
                slaveId != _virtualSensor!.slaveId) {
              continue;
            }
            // Slave+baud yang sudah ketemu tidak diprobe lagi di
            // kombinasi berikutnya: penerima toleran membuatnya
            // menjawab lagi dan tampil duplikat.
            final alreadyFound = _detectedSensors.any(
              (entry) =>
                  entry.slaveId == slaveId &&
                  entry.settings.baudRate == settings.baudRate,
            );
            if (alreadyFound) continue;
            final candidate = profileOnly
                ? await _probeSlaveProfile(transport, slaveId, settings)
                : await _probeSlave(transport, slaveId, settings);
            if (candidate == null || cancelled()) continue;
            // Kandidat diverifikasi ketat ke semua varian
            // parity/stop pada baud ini: setting asli sensor yang
            // ditampilkan, bukan 8N1 yang dipaksakan. Sensor
            // default parity even / stop bit 2 tetap ketemu apa
            // adanya.
            // Mode profil settingnya sudah pasti dari profil,
            // tidak perlu verifikasi varian parity/stop.
            final resolved = _simulation || profileOnly
                ? candidate
                : await _resolveSettings(
                    transport,
                    slaveId,
                    settings,
                    candidate,
                  );
            if (resolved == null || cancelled()) continue;
            // Resolusi membuka port bergantian; kembalikan ke
            // kombinasi scan yang sedang berjalan.
            await _onBus(() => transport.open(_selectedPort ?? '', settings));
            if (cancelled()) break;
            setState(() {
              if (mergeDetected(_detectedSensors, resolved)) {
                _scanMessages.add(
                  'Ditemukan: slave $slaveId, ${resolved.settings.label}'
                  '${resolved.profile != null ? ' — ${resolved.profile!.displayName}${resolved.identity == IdentityStatus.belumTentu ? ' (menjawab, belum tentu profil ini)' : ''}' : ' — profil belum cocok, pilih manual'}',
                );
              }
            });
          }
        } finally {
          await _onBus(transport.close);
        }
      }
      if (!cancelled() && _detectedSensors.isEmpty && mounted) {
        setState(
          () => _scanMessages.add(
            profileOnly
                ? 'Tidak ditemukan ${_profile.displayName} pada slave '
                      '1-$_scanSlaveIdMax. Periksa profil terpilih, '
                      'kabel A/B, power sensor, lalu Scan ulang. '
                      'Atau pakai mode Semua profil.'
                : 'Tidak ditemukan sensor pada slave 1-$_scanSlaveIdMax. '
                      'Periksa kabel A/B, power sensor, lalu Scan ulang.',
          ),
        );
      }
    } catch (error) {
      if (!cancelled() && mounted) {
        setState(() => _scanMessages.add('Scan gagal: $error'));
      }
    } finally {
      if (!cancelled() && mounted) {
        setState(() {
          _scanning = false;
          _scanProgress = '';
          _hasScanned = true;
        });
        if (wasConnected) _connect();
      }
    }
  }

  // Satu slave ID pada satu kombinasi setting: ada yang menjawab?
  // Kalau ada, profil ditentukan dari blok register + kewajaran
  // nilai (scan_matching.dart), bukan dari alamat bawaan profil:
  // sensor di lapangan sering dipindah alamatnya, dan register 0
  // terbaca di hampir semua sensor.

  // Tunggu bus sepi >=550 ms sejak frame terakhir (syarat
  // datasheet W87XM antar frame, ke slave mana pun), lalu catat
  // aktivitas ini. Dipakai sebelum setiap frame scan.
  Future<void> _waitBusQuiet() async {
    final wait = quietDelayNeeded(_lastBusActivity, DateTime.now());
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _lastBusActivity = DateTime.now();
  }

  Future<List<int>?> _readBlock(
    SerialTransport transport,
    int slaveId,
    int function,
    int address,
    int count,
    SerialSettings settings,
  ) async {
    try {
      await _waitBusQuiet();
      final response = await _onBus(
        () => transport.transact(
          ModbusFrame.readRegisters(slaveId, function, address, count),
          timeout: _probeTimeout(settings.baudRate),
        ),
      );
      _lastBusActivity = DateTime.now();
      return parseRegisterResponse(
        response,
        expectedSlaveId: slaveId,
      ).registers;
    } catch (_) {
      _lastBusActivity = DateTime.now();
      return null;
    }
  }

  // Probe mode profil terpilih: hanya function code dan blok
  // register profil itu yang dibaca, hasilnya dilabeli profil
  // itu. User memilih profilnya sendiri: jawaban valid dari
  // slave = terdeteksi. Kewajaran nilai hanya peringatan log,
  // tidak menolak (blok W87XM asli pernah ditolak di sini).
  Future<DetectedSensor?> _probeSlaveProfile(
    SerialTransport transport,
    int slaveId,
    SerialSettings settings,
  ) async {
    final profile = _profile;
    final range = profileProbeRange(profile);
    List<int>? block;
    for (final count in {range.count, 8, 4, 1}) {
      if (count > range.count) continue;
      block = await _readBlock(
        transport,
        slaveId,
        profile.function,
        range.address,
        count,
        settings,
      );
      if (block != null && block.length >= count) break;
      block = null;
      await Future<void>.delayed(interFrameGap);
    }
    if (block == null) {
      _logFrame(
        'SCAN profil ${profile.displayName} slave $slaveId '
        '${settings.label} tidak menjawab',
      );
      return null;
    }
    _logFrame(
      'SCAN profil ${profile.displayName} slave $slaveId '
      '${settings.label} register: ${block.join(', ')}',
    );
    if (!profileScanAccepts(block)) return null;
    // Menjawab tidak otomatis berarti profil ini: soil MEC10
    // slave 7 ikut tampil sebagai BGT-W87XM1 (24 Des 14:48).
    // Tetap tampilkan yang menjawab, tapi konfirmasi identitas
    // dari sidik jari bila ada; tidak cocok / tidak terbaca =
    // label peringatan, bukan nama polos.
    List<int>? w87Config;
    if (isW87Profile(profile) && !_simulation) {
      w87Config = [];
      for (final address in [0x0010, 0x0014, 0x0020]) {
        final value = await _readBlock(
          transport,
          slaveId,
          3,
          address,
          1,
          settings,
        );
        if (value == null || value.isEmpty) {
          w87Config = null;
          break;
        }
        w87Config!.add(value.first);
        await Future<void>.delayed(interFrameGap);
      }
    }
    final identity = _simulation
        ? null
        : profileIdentityStatus(
            profile,
            block,
            slaveId: slaveId,
            w87Config: w87Config,
          );
    _logFrame(
      'SCAN slave $slaveId menjawab sebagai '
      '${profile.displayName}: '
      '${identity == IdentityStatus.terkonfirmasi ? 'terkonfirmasi' : 'belum tentu profil ini'}',
    );
    return DetectedSensor(
      slaveId: slaveId,
      settings: settings,
      profile: profile,
      rawRegisters: block,
      identity: identity,
    );
  }

  Future<DetectedSensor?> _probeSlave(
    SerialTransport transport,
    int slaveId,
    SerialSettings settings,
  ) async {
    // Probe awal register 0. Frame yang datang tapi slave-nya
    // beda / CRC rusak berarti ada jawaban terlambat dari probe
    // sebelumnya di bus yang sama: tunggu jeda sepi lalu ulangi
    // sekali, jangan langsung anggap alamat ini kosong.
    var answered = false;
    for (var attempt = 0; attempt < 2 && !answered; attempt++) {
      try {
        await _waitBusQuiet();
        final response = await _onBus(
          () => transport.transact(
            ModbusFrame.readRegisters(slaveId, 3, 0, 1),
            timeout: _probeTimeout(settings.baudRate),
          ),
        );
        _lastBusActivity = DateTime.now();
        _logFrame(
          'SCAN slave $slaveId ${settings.label} RX '
          '${ModbusFrame.hex(response)}',
        );
        answered =
            response.length >= 4 &&
            response[0] == slaveId &&
            ModbusCrc.isValid(response);
        if (!answered && attempt == 0) {
          await Future<void>.delayed(interFrameGap);
        }
      } catch (_) {
        _lastBusActivity = DateTime.now();
        _logFrame(
          'SCAN slave $slaveId ${settings.label} timeout '
          '(percobaan ${attempt + 1})',
        );
        // Bus sudah terbukti ada sensornya: sensor lambat bisa
        // menjawab lewat jendela 600 ms. Tunggu jeda sepi lalu
        // ulangi sekali, jangan langsung ganti alamat.
        if (attempt == 0 && _detectedSensors.isNotEmpty) {
          await Future<void>.delayed(interFrameGap);
          continue;
        }
        return null;
      }
    }
    if (!answered) return null;
    // Ada yang menjawab: beri jeda antar frame >=500 ms sebelum
    // frame berikutnya (syarat datasheet W87XM), supaya sensor
    // lambat tidak diam di probe berikutnya.
    await Future<void>.delayed(interFrameGap);

    if (_simulation) {
      return DetectedSensor(
        slaveId: slaveId,
        settings: settings,
        profile: _profile,
      );
    }

    // Blok 0..15 sekali baca; sensor yang menolak blok besar
    // dicoba blok lebih kecil. FC4 dicoba bila FC3 tidak memberi
    // blok, untuk profil function 4.
    for (final function in [3, 4]) {
      List<int>? block;
      for (final count in [16, 8, 4]) {
        block = await _readBlock(
          transport,
          slaveId,
          function,
          0,
          count,
          settings,
        );
        if (block != null && block.length >= count) break;
        await Future<void>.delayed(interFrameGap);
      }
      if (block == null) continue;
      final matches = scoreProfiles(
        _allProfiles,
        block,
        slaveId: slaveId,
        baudRate: settings.baudRate,
        parity: settings.parity,
        stopBits: settings.stopBits,
        function: function,
      );
      var profile = confidentMatch(matches);
      // Sidik jari W87XM: reg 0x0010/0x0014/0x0020. Bila cocok,
      // keluarga ini pasti, tinggal pilih varian skor tertinggi
      // di antara W87XM1/W87XP1 dari blok parameternya.
      final baudCode = await _readBlock(
        transport,
        slaveId,
        3,
        0x0010,
        1,
        settings,
      );
      await Future<void>.delayed(interFrameGap);
      final protocol = await _readBlock(
        transport,
        slaveId,
        3,
        0x0014,
        1,
        settings,
      );
      await Future<void>.delayed(interFrameGap);
      final addressReg = await _readBlock(
        transport,
        slaveId,
        3,
        0x0020,
        1,
        settings,
      );
      if (baudCode != null &&
          protocol != null &&
          addressReg != null &&
          isW87Fingerprint(
            baudCode: baudCode.first,
            protocol: protocol.first,
            addressRegister: addressReg.first,
            slaveId: slaveId,
            baudRate: settings.baudRate,
          )) {
        final w87 = matches.where((m) => isW87Profile(m.profile)).toList();
        if (w87.isNotEmpty) profile = w87.first.profile;
      }
      if (profile != null) {
        return DetectedSensor(
          slaveId: slaveId,
          settings: settings,
          profile: profile,
          candidates: matches.take(3).map((m) => m.profile).toList(),
          candidateScores: matches.take(3).map((m) => m.score).toList(),
          rawRegisters: block,
        );
      }
      // Blok terbaca tapi tidak ada profil yang meyakinkan:
      // jangan tebak nama. Tetap laporkan sensornya beserta
      // kandidat teratas untuk dipilih manual.
      _logFrame(
        'SCAN slave $slaveId kandidat: '
        '${matches.take(3).map((m) => '${m.profile.displayName} '
            'skor ${m.score.toStringAsFixed(1)}').join(', ')}',
      );
      return DetectedSensor(
        slaveId: slaveId,
        settings: settings,
        candidates: matches.take(3).map((m) => m.profile).toList(),
        candidateScores: matches.take(3).map((m) => m.score).toList(),
        rawRegisters: block,
      );
    }
    return DetectedSensor(slaveId: slaveId, settings: settings);
  }

  // Verifikasi ketat satu slave+baud ke semua varian parity/stop.
  // Varian yang menjawab tanpa parity/framing error adalah setting
  // asli; varian toleransi penerima menghasilkan error atau diam.
  // Stop bit 1 vs 2 tidak selalu terbedakan dari jeda idle, jadi
  // bila dua varian sama bersih, setting bawaan profil yang cocok
  // yang menentukan, bukan tebakan 8N1.
  Future<DetectedSensor?> _resolveSettings(
    SerialTransport transport,
    int slaveId,
    SerialSettings foundAt,
    DetectedSensor candidate,
  ) async {
    final variants = <(SerialSettings, int)>[];
    for (final parity in ['N', 'E', 'O']) {
      for (final stopBits in [1, 2]) {
        final variant = SerialSettings(foundAt.baudRate, parity, stopBits);
        try {
          await _onBus(() => transport.open(_selectedPort ?? '', variant));
          // Varian diprobe beruntun tanpa jeda membuat W87XM
          // diam (datasheet: jeda antar frame >=500 ms).
          await _waitBusQuiet();
          final response = await _onBus(
            () => transport.transact(
              ModbusFrame.readRegisters(slaveId, 3, 0, 1),
              timeout: _probeTimeout(variant.baudRate),
            ),
          );
          final answered =
              response.length >= 4 &&
              response[0] == slaveId &&
              ModbusCrc.isValid(response);
          _lastBusActivity = DateTime.now();
          _logFrame(
            'SCAN verifikasi slave $slaveId ${variant.label} RX '
            '${ModbusFrame.hex(response)}',
          );
          if (answered) variants.add((variant, transport.lastFrameErrors));
        } catch (_) {
          _lastBusActivity = DateTime.now();
          _logFrame(
            'SCAN verifikasi slave $slaveId ${variant.label} '
            'tidak menjawab',
          );
        }
      }
    }
    // Kandidat sudah terbukti menjawab di setting temuan awal.
    // Verifikasi yang gagal (mis. sensor lambat diam setelah
    // diprobe beruntun) tidak boleh membuang temuan itu.
    if (variants.isEmpty) return candidate;
    variants.sort((a, b) => a.$2.compareTo(b.$2));
    final cleanest = variants.first.$2;
    final clean = variants.where((v) => v.$2 == cleanest).toList();
    var chosen = clean.first.$1;
    if (clean.length > 1) {
      // Sama bersih: profil yang setting bawaannya salah satu
      // varian bersih menentukan setting asli.
      for (final profile in _allProfiles) {
        final match = clean.where(
          (v) =>
              profile.defaultSlave == slaveId &&
              profile.defaultBaud == v.$1.baudRate &&
              profile.defaultParity == v.$1.parity &&
              profile.defaultStopBits == v.$1.stopBits,
        );
        if (match.isNotEmpty) {
          chosen = match.first.$1;
          break;
        }
      }
    }
    // Profil dicoba pada setting terpilih, bukan setting temuan awal.
    try {
      await _onBus(() => transport.open(_selectedPort ?? '', chosen));
    } catch (_) {
      return candidate;
    }
    final probed = await _probeSlave(transport, slaveId, chosen);
    if (probed == null) return candidate;
    // Kandidat/skor/register mentah wajib ikut: membuangnya di
    // sini membuat kartu tampil generik "profil belum cocok"
    // tanpa kandidat (lapangan 24 Des 13:58, slave 7 soil).
    return DetectedSensor(
      slaveId: slaveId,
      settings: chosen,
      profile: probed.profile,
      candidates: probed.candidates.isNotEmpty
          ? probed.candidates
          : candidate.candidates,
      candidateScores: probed.candidateScores.isNotEmpty
          ? probed.candidateScores
          : candidate.candidateScores,
      rawRegisters: probed.rawRegisters.isNotEmpty
          ? probed.rawRegisters
          : candidate.rawRegisters,
      frameErrors: cleanest,
    );
  }

  Future<void> _readDetected(DetectedSensor detected) async {
    setState(() {
      if (detected.profile != null) {
        _profile = detected.profile!;
      }
      _slaveId = detected.slaveId;
      _serialSettings = detected.settings;
      _readings.value = const {};
      _selectedTab = 0;
      if (_simulation) _virtualSensor = SimulationTransport(_profile);
    });
    await _disconnect();
    await _connect();
  }

  Future<void> _writeCommunicationRegister(
    String label,
    int? registerAddress,
    int registerValue,
  ) async {
    final transport = _transport;
    if (!_connected || transport == null) {
      _showMessage('Hubungkan dulu sebelum mengubah konfigurasi.');
      return;
    }
    if (registerAddress == null) {
      final confirmed = await _confirmUnverifiedRegister(label);
      if (!confirmed) return;
      registerAddress = 0x0100;
    }
    try {
      final request = ModbusFrame.writeRegister(
        _slaveId,
        registerAddress,
        registerValue,
      );
      _logFrame('TX tulis $label: ${ModbusFrame.hex(request)}');
      final response = await _onBus(() => transport.transact(request));
      _logFrame('RX ${ModbusFrame.hex(response)}');
      _showMessage(
        '$label berhasil ditulis. Sambung ulang dengan setting baru, '
        'lalu Auto-Scan untuk verifikasi.',
      );
    } catch (error) {
      _showMessage('Tulis $label gagal: $error');
    }
  }

  Future<bool> _confirmUnverifiedRegister(String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Register belum terverifikasi'),
        content: Text(
          'Register konfigurasi $label untuk ${_profile.displayName} belum '
          'terverifikasi dari datasheet. Menulis ke register yang salah '
          'bisa mengubah perilaku sensor. Lanjutkan dengan register '
          'tebakan umum 0x0100?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Tetap tulis'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<List<int>> _readCalibrationField(CalibrationField field) async {
    final transport = _transport;
    if (!_connected || transport == null || field.address == null) {
      throw ModbusException('Hubungkan sensor dulu untuk membaca kalibrasi.');
    }
    final request = ModbusFrame.readRegisters(
      _slaveId,
      _profile.function,
      field.address!,
      field.registerCount,
    );
    _logFrame('TX kalibrasi ${field.name}: ${ModbusFrame.hex(request)}');
    final response = await _onBus(() => transport.transact(request));
    _logFrame('RX ${ModbusFrame.hex(response)}');
    return parseRegisterResponse(response, expectedSlaveId: _slaveId).registers;
  }

  Future<void> _writeCalibrationField(
    CalibrationField field,
    List<int> values,
  ) async {
    final transport = _transport;
    if (!_connected || transport == null || field.address == null) {
      throw ModbusException('Hubungkan sensor dulu untuk menulis kalibrasi.');
    }
    if (!field.writable || !field.verified) {
      throw ModbusException(
        'Register kalibrasi ${field.name} belum terverifikasi.',
      );
    }
    final request = values.length == 1
        ? ModbusFrame.writeRegister(_slaveId, field.address!, values.first)
        : ModbusFrame.writeRegisters(_slaveId, field.address!, values);
    _logFrame('TX kalibrasi ${field.name}: ${ModbusFrame.hex(request)}');
    final response = await _onBus(() => transport.transact(request));
    _logFrame('RX ${ModbusFrame.hex(response)}');
    if (response.length < 4 ||
        response[0] != _slaveId ||
        !ModbusCrc.isValid(response) ||
        response[1] & 0x80 != 0) {
      throw ModbusException('Sensor menolak tulis kalibrasi.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectTab(int index) {
    // Pindah ke Konfigurasi/Katalog membatalkan scan yang berjalan,
    // port bebas dipakai lagi dan UI tidak menunggu scan selesai.
    if (index > 1) _cancelScan();
    setState(() => _selectedTab = index);
    if (index == 0 && !_connected && !_hasScanned) _scan(profileOnly: true);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final titles = [
      'Baca Sensor',
      'Auto-Scan',
      'Konfigurasi',
      'Kalibrasi',
      'Katalog & Profil',
    ];
    // Hanya halaman aktif yang dibangun; katalog 427 entri tidak
    // ikut dibangun saat pengguna di tab Pantau.
    final page = switch (_selectedTab) {
      1 => ScanPage(
        simulationNote: _simulation
            ? ' (mode simulasi: sensor virtual slave '
                  '${_virtualSensor?.slaveId ?? _profile.defaultSlave}, '
                  '${_virtualSensor?.settings.label ?? ''})'
            : null,
        scanning: _scanning,
        scanProgress: _scanProgress,
        scanMessages: _scanMessages,
        onStartScan: () => _scan(profileOnly: false),
        onCancelScan: _cancelScan,
      ),
      2 => _configPage(),
      3 => CalibrationPage(
        profiles: _allProfiles,
        profile: _profile,
        onProfileChanged: _selectProfile,
        connected: _connected,
        onReadField: _readCalibrationField,
        onWriteField: _writeCalibrationField,
      ),
      4 => _catalogPage(),
      _ => _monitorPage(),
    };
    return Scaffold(
      // Konten mengalir di belakang navbar kaca; padding bawah
      // tiap halaman menjaga isi terakhir tidak tertutup bar.
      extendBody: !wide,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        foregroundColor: context.palette.ink,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sensor Modbus Mertani',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15.5,
              ),
            ),
            Text(
              titles[_selectedTab],
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? 'Mode terang'
                : 'Mode gelap',
            onPressed: () => widget.onThemeChanged(
              Theme.of(context).brightness == Brightness.dark
                  ? ThemeMode.light
                  : ThemeMode.dark,
            ),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.dark_mode_outlined
                  : Icons.light_mode_outlined,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              backgroundColor: context.palette.surfaceMuted,
              side: BorderSide.none,
              label: Text(
                _connected
                    ? (_simulation ? 'Simulasi' : 'Terhubung')
                    : 'Terputus',
                style: TextStyle(color: context.palette.ink, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _appMenuBar(),
          if (wide) _topNavigation(context),
          Expanded(child: page),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : GlassNavBar(
              selectedIndex: _selectedTab,
              onSelected: _selectTab,
              items: const [
                GlassNavItem(
                  icon: Icons.monitor_heart_outlined,
                  label: 'Pantau',
                ),
                GlassNavItem(icon: Icons.radar_outlined, label: 'Scan'),
                GlassNavItem(icon: Icons.tune_outlined, label: 'Konfigurasi'),
                GlassNavItem(
                  icon: Icons.center_focus_strong_outlined,
                  label: 'Kalibrasi',
                ),
                GlassNavItem(
                  icon: Icons.library_books_outlined,
                  label: 'Katalog',
                ),
              ],
            ),
    );
  }

  // Menu bar kecil File · Connect · Help di atas navbar utama
  // (desain terbaru Dani 24 Des 2026). Setingan Connect satu
  // nilai dengan menu Konfigurasi karena state-nya sama di sini.
  Widget _appMenuBar() {
    return AppMenuBar(
      ports: _availablePorts,
      selectedPort: _selectedPort,
      onPortChanged: (port) => setState(() => _selectedPort = port),
      slaveId: _slaveId,
      onSlaveIdChanged: (slaveId) => setState(() => _slaveId = slaveId),
      settings: _serialSettings,
      onSettingsChanged: (settings) =>
          setState(() => _serialSettings = settings),
      simulation: _simulation,
      // Switch tetap bisa dipakai saat terhubung/scan: _setSimulation
      // memutus koneksi lama dengan bersih dan tidak menyambung lagi.
      onSimulationChanged: _switchingMode ? null : _setSimulation,
      connected: _connected,
      onConnectToggle: _scanning ? null : (_connected ? _disconnect : _connect),
      onRefreshPorts: _refreshPorts,
      onExportLog: _exportLog,
    );
  }

  // File > Ekspor log: log frame disalin sebagai teks supaya bisa
  // ditempel ke chat/file di semua platform (Linux/Android/Windows).
  Future<void> _exportLog() async {
    final text = StringBuffer()
      ..writeln('Log Sensor Modbus Mertani')
      ..writeln(
        'Profil: ${_profile.displayName} · slave $_slaveId · '
        '${_serialSettings.label} · '
        '${_simulation
            ? 'Simulasi'
            : _connected
            ? 'Terhubung'
            : 'Terputus'}',
      )
      ..writeln()
      ..write(_frameLogLines.value.reversed.join('\n'));
    await Clipboard.setData(ClipboardData(text: text.toString()));
    _showMessage('Log disalin. Tempel ke file teks untuk menyimpannya.');
  }

  // Kartu di Baca Sensor hanya untuk profil; setingan koneksi
  // ada di menu Connect (desain terbaru Dani 24 Des 2026).
  Widget _profileCard() {
    return ProfileCard(
      profiles: _allProfiles,
      profile: _profile,
      onProfileChanged: _selectProfile,
      statusText: _statusText,
      lastReadAt: _lastReadAt,
    );
  }

  // Navigasi atas gaya desktop klasik (desain 02); di HP navbar
  // kaca melayang yang dipakai.
  Widget _topNavigation(BuildContext context) {
    final palette = context.palette;
    final items = [
      (Icons.monitor_heart_outlined, 'Baca Sensor'),
      (Icons.radar_outlined, 'Auto-Scan'),
      (Icons.tune_outlined, 'Konfigurasi'),
      (Icons.center_focus_strong_outlined, 'Kalibrasi'),
      (Icons.library_books_outlined, 'Katalog & Profil'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            InkWell(
              onTap: () => _selectTab(i),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _selectedTab == i
                      ? palette.indicator
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _selectedTab == i
                        ? palette.accent.withValues(alpha: 0.45)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      items[i].$1,
                      size: 17,
                      color: _selectedTab == i ? palette.accent : palette.muted,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      items[i].$2,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _selectedTab == i
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _selectedTab == i ? palette.ink : palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _parameterPicker() {
    return ParameterPickerPanel(
      profile: _profile,
      readings: _readings,
      selected: _shownParameterNames,
      onToggle: _toggleShownParameter,
    );
  }

  Widget _detectedCard() {
    return DetectedSensorsCard(
      scanning: _scanning,
      scanProgress: _scanProgress,
      hasScanned: _hasScanned,
      detected: _detectedSensors,
      onRescan: () => _scan(profileOnly: true),
      onCancelScan: _cancelScan,
      onRead: _readDetected,
      scanModeLabel: 'Scan profil terpilih: ${_profile.displayName}',
    );
  }

  // Chip opsional di grid dan centang panel kanan satu sumber:
  // menyalakan chip mencentang semua parameter opsional, mematikan
  // mencabutnya, kartu di tengah mengikuti.
  void _toggleOptionalParameters() {
    final optionalNames = {
      for (final parameter in _profile.parameters)
        if (parameter.optional) parameter.name,
    };
    final names = {..._shownParameterNames};
    if (names.intersection(optionalNames).isEmpty) {
      names.addAll(optionalNames);
    } else {
      names.removeAll(optionalNames);
    }
    setState(() {
      _selectedParameters = {..._selectedParameters, _profile.id: names};
    });
    ParameterSettings.save(_selectedParameters);
  }

  Widget _mainParameterGrid() {
    return ParameterGrid(
      profile: _profile,
      readings: _readings,
      connected: _connected,
      simulation: _simulation,
      slaveId: _slaveId,
      settingsLabel: _serialSettings.label,
      // Konfigurasi hanya di menu Konfigurasi, tidak diduplikasi
      // di Baca Sensor (permintaan Dani 24 Des 2026).
      showOptional: _profile.parameters.any(
        (parameter) =>
            parameter.optional && _shownParameterNames.contains(parameter.name),
      ),
      onToggleOptional: _toggleOptionalParameters,
      // Kartu di tengah persis parameter yang dicentang di panel
      // kanan: centang dicabut kartunya hilang, dicentang muncul.
      shownParameters: _profile.parameters
          .where((parameter) => _shownParameterNames.contains(parameter.name))
          .toList(),
    );
  }

  Widget _monitorPage() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Desktop lebar: topbar + tiga kolom (desain 02). Kiri
        // sensor terdeteksi dan profil; tengah parameter
        // utama; kanan parameter pilihan dan debug frame di
        // bawahnya, jadi tiga kolom seimbang tingginya.
        if (constraints.maxWidth >= 1150) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 30,
                  child: Column(
                    children: [
                      _detectedCard(),
                      const SizedBox(height: 10),
                      _profileCard(),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(flex: 42, child: _mainParameterGrid()),
                const SizedBox(width: 10),
                Expanded(
                  flex: 28,
                  child: Column(
                    children: [
                      _parameterPicker(),
                      const SizedBox(height: 10),
                      FrameLogCard(lines: _frameLogLines),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
          children: [
            _detectedCard(),
            const SizedBox(height: 12),
            _profileCard(),
            const SizedBox(height: 12),
            _mainParameterGrid(),
            const SizedBox(height: 12),
            _parameterPicker(),
            const SizedBox(height: 9),
            FrameLogCard(lines: _frameLogLines),
          ],
        );
      },
    );
  }

  void _writeConfig(String label, int registerValue) {
    final registers = _profile.communicationRegisters;
    final registerAddress = switch (label) {
      'Slave Address' => registers.slaveAddress,
      'Baud Rate' => registers.baudRate,
      'Parity' => registers.parity,
      _ => registers.stopBits,
    };
    _writeCommunicationRegister(label, registerAddress, registerValue);
  }

  Widget _configPage() {
    return ConfigForm(
      profile: _profile,
      slaveId: _slaveId,
      currentSettings: _serialSettings,
      onWrite: _writeConfig,
    );
  }

  Widget _catalogPage() {
    return CatalogView(
      entries: _catalogEntries,
      totalFiles: _catalogTotalFiles,
      profiles: _allProfiles,
      onUseProfile: (profile) {
        _selectProfile(profile);
        setState(() => _selectedTab = 0);
      },
      onAddCustom: (profile) => setState(() {
        _customProfiles.add(profile);
        _allProfilesCache = null;
      }),
      onCompleteEntry: (entry) async {
        final profile = await showDialog<SensorProfile>(
          context: context,
          builder: (_) => CustomProfileDialog(
            prefillName: entry.name,
            prefillCategory: entry.category,
          ),
        );
        if (profile == null) return;
        setState(() {
          _customProfiles.add(profile);
          _allProfilesCache = null;
          _selectedTab = 0;
        });
        _selectProfile(profile);
        _showMessage('Profil "${profile.name}" disimpan dan dipilih.');
      },
    );
  }
}
