import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/modbus/modbus_crc.dart';
import 'package:sensor_modbus/core/modbus/modbus_frame.dart';
import 'package:sensor_modbus/core/modbus/register_codec.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/core/transport/simulation_transport.dart';
import 'package:sensor_modbus/core/transport/transport_factory.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/sensor_assets.dart';
import 'package:sensor_modbus/features/catalog/catalog_view.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';
import 'package:sensor_modbus/features/config/config_form.dart';
import 'package:sensor_modbus/features/home/connection_card.dart';
import 'package:sensor_modbus/features/home/detected_sensor.dart';
import 'package:sensor_modbus/features/home/detected_sensors_card.dart';
import 'package:sensor_modbus/features/home/frame_log_card.dart';
import 'package:sensor_modbus/features/home/parameter_grid.dart';
import 'package:sensor_modbus/features/home/scan_page.dart';
import 'package:sensor_modbus/shared/widgets/glass_nav_bar.dart';

// Setting auto-scan. Baud diurutkan dari yang paling sering dipakai
// sensor di lapangan, jadi yang cocok ketemu lebih dulu.
const _scanBaudRates = [9600, 4800, 19200, 38400, 115200, 2400];
const _scanSlaveIdMax = 32;

// Timeout pendek supaya memindai 36 kombinasi setting tidak terasa
// lama; sensor yang setting-nya cocok menjawab jauh lebih cepat.
const _scanTimeout = Duration(milliseconds: 140);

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
  SerialTransport? _transport;
  SimulationTransport? _virtualSensor;
  String? _selectedPort;
  List<String> _availablePorts = [];
  int _slaveId = 1;
  SerialSettings _serialSettings = const SerialSettings(9600, 'N', 1);
  bool _connected = false;
  bool _showOptionalParameters = false;
  Timer? _pollTimer;
  bool _reading = false;
  // Nilai polling dan log frame lewat notifier: yang rebuild hanya
  // grid parameter dan kartu debug, bukan seluruh halaman.
  final _readings = ValueNotifier<Map<String, double>>(const {});
  final _frameLogLines = ValueNotifier<List<String>>(const []);
  final _lastReadAt = ValueNotifier<DateTime?>(null);
  String _statusText =
      'Belum terhubung. Pilih profil, lalu Hubungkan '
      '(mode Simulasi bisa dicoba tanpa hardware).';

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
    // Masuk layar baca langsung scan; pengguna tinggal pilih sensornya.
    _refreshPorts().then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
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
                  '(${_profile.name}, slave $_slaveId, '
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
    if (transport != null) await _onBus(transport.close);
    if (!mounted) return;
    setState(() {
      _connected = false;
      _statusText = 'Terputus.';
    });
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
                (parameter) => _showOptionalParameters || !parameter.optional,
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
          'Membaca ${_profile.name}, slave $_slaveId, '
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

  Future<void> _scan() async {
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
      var combinationsDone = 0;
      for (final (baudRate, parity, stopBits) in _scanCombinations) {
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
          for (var slaveId = 1; slaveId <= _scanSlaveIdMax; slaveId++) {
            if (cancelled()) break;
            // Progres diperbarui paling cepat 4x/detik; setState tiap
            // slave membuat halaman dibangun ulang terus-menerus.
            final now = DateTime.now();
            if (now.difference(lastProgressAt).inMilliseconds >= 250 &&
                mounted) {
              lastProgressAt = now;
              setState(
                () => _scanProgress =
                    'Memindai otomatis ${settings.label}, slave $slaveId '
                    '($combinationsDone/${_scanCombinations.length} '
                    'kombinasi) …',
              );
            }
            if (_simulation &&
                _virtualSensor != null &&
                slaveId != _virtualSensor!.slaveId) {
              continue;
            }
            final detected = await _probeSlave(transport, slaveId, settings);
            if (detected == null || cancelled()) continue;
            setState(() {
              _detectedSensors.add(detected);
              _scanMessages.add(
                'Ditemukan: slave $slaveId, ${settings.label}'
                '${detected.profile != null ? ' — ${detected.profile!.name}' : ' — profil belum cocok, pilih manual'}',
              );
            });
          }
        } finally {
          await _onBus(transport.close);
        }
      }
      if (!cancelled() && _detectedSensors.isEmpty && mounted) {
        setState(
          () => _scanMessages.add(
            'Tidak ditemukan sensor pada slave 1-$_scanSlaveIdMax. '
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
  // Kalau ada, profil yang setting bawaannya sama dicoba satu-satu
  // sampai ada yang parameter pertamanya terbaca.
  Future<DetectedSensor?> _probeSlave(
    SerialTransport transport,
    int slaveId,
    SerialSettings settings,
  ) async {
    try {
      final response = await _onBus(
        () => transport.transact(
          ModbusFrame.readRegisters(slaveId, 3, 0, 1),
          timeout: _scanTimeout,
        ),
      );
      final answered =
          response.length >= 4 &&
          response[0] == slaveId &&
          ModbusCrc.isValid(response);
      if (!answered) return null;
    } catch (_) {
      return null;
    }
    final candidates = _allProfiles
        .where(
          (profile) =>
              profile.defaultSlave == slaveId &&
              profile.defaultBaud == settings.baudRate &&
              profile.defaultParity == settings.parity &&
              profile.defaultStopBits == settings.stopBits &&
              profile.parameters.isNotEmpty,
        )
        .take(24);
    for (final candidate in candidates) {
      final firstParameter = candidate.parameters.first;
      try {
        final response = await _onBus(
          () => transport.transact(
            ModbusFrame.readRegisters(
              slaveId,
              candidate.function,
              firstParameter.address,
              firstParameter.type.registerCount,
            ),
            timeout: _scanTimeout,
          ),
        );
        parseRegisterResponse(response, expectedSlaveId: slaveId);
        return DetectedSensor(
          slaveId: slaveId,
          settings: settings,
          profile: candidate,
        );
      } catch (_) {
        // Profil ini bukan sensornya, coba kandidat berikutnya.
      }
    }
    return DetectedSensor(
      slaveId: slaveId,
      settings: settings,
      profile: _simulation ? _profile : null,
    );
  }

  Future<void> _readDetected(DetectedSensor detected) async {
    setState(() {
      if (detected.profile != null) _profile = detected.profile!;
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
          'Register konfigurasi $label untuk ${_profile.name} belum '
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
    if (index == 0 && !_connected && !_hasScanned) _scan();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    final titles = [
      'Baca Sensor',
      'Auto-Scan',
      'Konfigurasi',
      'Katalog & Profil',
    ];
    // Hanya halaman aktif yang dibangun; katalog 427 entri tidak
    // ikut dibangun saat pengguna di tab Pantau.
    final page = switch (_selectedTab) {
      1 => ScanPage(
        profileName: _profile.name,
        simulationNote: _simulation
            ? ' (mode simulasi: sensor virtual slave '
                  '${_virtualSensor?.slaveId ?? _profile.defaultSlave}, '
                  '${_virtualSensor?.settings.label ?? ''})'
            : null,
        scanning: _scanning,
        scanProgress: _scanProgress,
        scanMessages: _scanMessages,
        onStartScan: _scan,
        onCancelScan: _cancelScan,
        connectionCard: _connectionCard(),
      ),
      2 => _configPage(),
      3 => _catalogPage(),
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
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            Text(
              titles[_selectedTab],
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<ThemeMode>(
            tooltip: 'Tema',
            initialValue: widget.themeMode,
            onSelected: widget.onThemeChanged,
            icon: Icon(switch (widget.themeMode) {
              ThemeMode.light => Icons.light_mode_outlined,
              ThemeMode.system => Icons.brightness_auto_outlined,
              ThemeMode.dark => Icons.dark_mode_outlined,
            }),
            itemBuilder: (context) => const [
              PopupMenuItem(value: ThemeMode.light, child: Text('Terang')),
              PopupMenuItem(value: ThemeMode.dark, child: Text('Gelap')),
              PopupMenuItem(value: ThemeMode.system, child: Text('Sistem')),
            ],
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
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _selectedTab,
              onDestinationSelected: _selectTab,
              backgroundColor: context.palette.surface,
              indicatorColor: context.palette.indicator,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.monitor_heart_outlined),
                  label: Text('Baca'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.radar_outlined),
                  label: Text('Scan'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.tune_outlined),
                  label: Text('Konfigurasi'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.library_books_outlined),
                  label: Text('Katalog'),
                ),
              ],
            ),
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
                  icon: Icons.library_books_outlined,
                  label: 'Katalog',
                ),
              ],
            ),
    );
  }

  Widget _connectionCard() {
    return ConnectionCard(
      profiles: _allProfiles,
      profile: _profile,
      onProfileChanged: _selectProfile,
      simulation: _simulation,
      onSimulationChanged: _connected
          ? null
          : (enabled) {
              setState(() {
                _simulation = enabled;
                _hasScanned = false;
              });
              _refreshPorts().then((_) => _scan());
            },
      ports: _availablePorts,
      selectedPort: _selectedPort,
      onPortChanged: (port) => setState(() => _selectedPort = port),
      slaveId: _slaveId,
      onSlaveIdChanged: (slaveId) => _slaveId = slaveId,
      settings: _serialSettings,
      onSettingsChanged: (settings) =>
          setState(() => _serialSettings = settings),
      connected: _connected,
      onConnectToggle: _scanning ? null : (_connected ? _disconnect : _connect),
      onRefreshPorts: _refreshPorts,
      statusText: _statusText,
      lastReadAt: _lastReadAt,
    );
  }

  Widget _monitorPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 110),
      children: [
        DetectedSensorsCard(
          scanning: _scanning,
          scanProgress: _scanProgress,
          hasScanned: _hasScanned,
          detected: _detectedSensors,
          onRescan: _scan,
          onCancelScan: _cancelScan,
          onRead: _readDetected,
        ),
        const SizedBox(height: 12),
        _connectionCard(),
        const SizedBox(height: 18),
        ParameterGrid(
          profile: _profile,
          readings: _readings,
          connected: _connected,
          simulation: _simulation,
          slaveId: _slaveId,
          settingsLabel: _serialSettings.label,
          onConfigure: () => _selectTab(2),
          showOptional: _showOptionalParameters,
          onToggleOptional: () => setState(
            () => _showOptionalParameters = !_showOptionalParameters,
          ),
        ),
        const SizedBox(height: 9),
        FrameLogCard(lines: _frameLogLines),
      ],
    );
  }

  Widget _configPage() {
    final registers = _profile.communicationRegisters;
    return ConfigForm(
      profile: _profile,
      slaveId: _slaveId,
      currentSettings: _serialSettings,
      onWrite: (label, registerValue) {
        final registerAddress = switch (label) {
          'Slave Address' => registers.slaveAddress,
          'Baud Rate' => registers.baudRate,
          'Parity' => registers.parity,
          _ => registers.stopBits,
        };
        _writeCommunicationRegister(label, registerAddress, registerValue);
      },
    );
  }

  Widget _catalogPage() {
    return CatalogView(
      entries: _catalogEntries,
      totalFiles: _catalogTotalFiles,
      profiles: _allProfiles,
      onUseProfile: (profile) => setState(() {
        _profile = profile;
        _virtualSensor = SimulationTransport(profile);
        _selectedTab = 0;
      }),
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
          _profile = profile;
          _virtualSensor = SimulationTransport(profile);
          _selectedTab = 0;
        });
        _showMessage('Profil "${profile.name}" disimpan dan dipilih.');
      },
    );
  }
}
