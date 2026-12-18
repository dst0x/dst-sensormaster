import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/modbus/modbus.dart';
import 'package:sensor_modbus/core/transport/transport.dart';
import 'package:sensor_modbus/data/builtin/builtin_profiles.dart';
import 'package:sensor_modbus/data/models/catalog_entry.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/data/repositories/sensor_repository.dart';
import 'package:sensor_modbus/features/catalog/catalog_view.dart';
import 'package:sensor_modbus/features/catalog/custom_profile_dialog.dart';
import 'package:sensor_modbus/features/config/config_form.dart';
import 'package:sensor_modbus/shared/app_constants.dart';

/// Layar utama: Baca Sensor, Auto-Scan, Konfigurasi, Katalog & Profil.
///
/// Masuk layar baca langsung menjalankan auto-scan otomatis; pengguna
/// tinggal memilih sensor terdeteksi.
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _repository = const SensorRepository();
  int _tab = 0;
  SensorProfile _profile = builtinProfiles.first;
  final List<SensorProfile> _custom = [];
  List<SensorProfile> _extracted = [];
  List<CatalogEntry> _catalog = [];
  int _catalogTotal = 0;
  bool _simulation = true;
  SerialTransport? _transport;
  SimulationTransport? _sim;
  String? _port;
  List<String> _ports = [];
  int _slave = 1;
  SerialConfig _serial = const SerialConfig(
    AppConstants.defaultBaud,
    AppConstants.defaultParity,
    AppConstants.defaultStopBits,
  );
  bool _connected = false;
  Timer? _timer;
  final Map<String, double> _values = {};
  String _status =
      'Belum terhubung. Pilih profil, lalu Hubungkan (mode Simulasi bisa dicoba tanpa hardware).';
  final List<String> _debug = [];
  DateTime? _lastRead;
  bool _scanning = false;
  final List<String> _scanResults = [];
  String _scanProgress = '';
  final List<({int slave, SerialConfig cfg, SensorProfile? profile})>
  _detected = [];
  bool _autoScanned = false;

  List<SensorProfile> get _allProfiles => [
    ...builtinProfiles,
    ..._extracted,
    ..._custom,
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    _loadExtracted();
    _refreshPorts().then((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scan(auto: true));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _transport?.close();
    super.dispose();
  }

  Future<void> _loadExtracted() async {
    try {
      final profiles = await _repository.loadExtractedProfiles();
      setState(() => _extracted = profiles);
      _log('${_extracted.length} profil hasil ekstraksi datasheet dimuat.');
    } catch (e) {
      _log('Profil ekstraksi gagal dimuat: $e');
    }
  }

  Future<void> _loadCatalog() async {
    try {
      final data = await _repository.loadCatalog();
      setState(() {
        _catalogTotal = data.totalFiles;
        _catalog = data.entries;
      });
    } catch (e) {
      _log('Katalog gagal dimuat: $e');
    }
  }

  void _log(String s) {
    if (!mounted) return;
    setState(() {
      _debug.insert(0, '${DateTime.now().toString().substring(11, 19)}  $s');
      if (_debug.length > AppConstants.maxDebugLines) _debug.removeLast();
    });
  }

  SerialTransport _makeTransport() {
    if (_simulation) {
      _sim ??= SimulationTransport(_profile);
      _sim!.profile = _profile;
      return _sim!;
    }
    return realTransport();
  }

  Future<void> _refreshPorts() async {
    try {
      final ports = await _makeTransport().listPorts();
      setState(() {
        _ports = ports;
        _port = ports.isNotEmpty ? ports.first : null;
      });
    } catch (e) {
      setState(() => _status = 'Daftar port gagal dibaca: $e');
    }
  }

  Future<void> _connect() async {
    try {
      _transport = _makeTransport();
      await _transport!.open(_port ?? '', _serial);
      setState(() {
        _connected = true;
        _status = _simulation
            ? 'Terhubung ke sensor virtual (${_profile.name}, slave $_slave, ${_serial.label}).'
            : 'Terhubung ke $_port, slave $_slave, ${_serial.label}.';
      });
      _timer?.cancel();
      _readOnce();
      _timer = Timer.periodic(AppConstants.pollInterval, (_) => _readOnce());
    } catch (e) {
      setState(() => _status = 'Gagal terhubung: $e');
    }
  }

  Future<void> _disconnect() async {
    _timer?.cancel();
    await _transport?.close();
    setState(() {
      _connected = false;
      _status = 'Terputus.';
    });
  }

  bool _reading = false;
  Future<void> _readOnce() async {
    if (!_connected || _reading || _transport == null) return;
    _reading = true;
    try {
      for (final p in _profile.parameters) {
        final req = ModbusFrame.readRequest(
          _slave,
          _profile.function,
          p.address,
          p.type.registerCount,
        );
        final resp = await _transport!.transact(req);
        final parsed = parseReadResponse(resp, expectSlave: _slave);
        _values[p.name] = decodeValue(
          parsed.registers,
          p.type,
          p.scale,
          p.offset,
          wordSwap: p.wordSwap,
          byteSwap: p.byteSwap,
        );
        _log('RX ${p.name}: ${ModbusFrame.hex(resp)}');
      }
      setState(() {
        _lastRead = DateTime.now();
        _status =
            'Membaca ${_profile.name} — slave $_slave, ${_serial.label}'
            '${_simulation ? ' (simulasi)' : ''}.';
      });
    } catch (e) {
      setState(() => _status = 'Baca gagal: $e');
      _log('ERR $e');
    } finally {
      _reading = false;
    }
  }

  Future<void> _scan({bool auto = false}) async {
    if (_scanning) return;
    final wasConnected = _connected;
    _timer?.cancel();
    setState(() {
      _scanning = true;
      _scanResults.clear();
      _detected.clear();
    });
    final bauds = AppConstants.scanBauds;
    final parities = AppConstants.scanParities;
    try {
      final t = _makeTransport();
      var done = 0;
      final total = bauds.length * parities.length * 2;
      for (final baud in bauds) {
        for (final parity in parities) {
          for (final stop in AppConstants.scanStopBits) {
            done++;
            if (mounted) {
              setState(
                () => _scanProgress =
                    'Memindai otomatis $baud 8$parity$stop \u2026 ($done/$total)',
              );
            }
            final cfg = SerialConfig(baud, parity, stop);
            if (_simulation && _sim != null && cfg != _sim!.config) continue;
            await t.open(_port ?? '', cfg);
            for (
              var id = AppConstants.scanSlaveMin;
              id <= AppConstants.scanSlaveMax;
              id++
            ) {
              if (_simulation && _sim != null && id != _sim!.slave) continue;
              var present = false;
              try {
                final resp = await t.transact(
                  ModbusFrame.readRequest(id, 3, 0, 1),
                  timeout: AppConstants.scanTimeout,
                );
                if (resp.length >= 4 &&
                    resp[0] == id &&
                    ModbusCrc.isValid(resp)) {
                  present = true;
                }
              } catch (_) {}
              if (!present) continue;
              final candidates = _allProfiles
                  .where(
                    (p) =>
                        p.defaultSlave == id &&
                        p.defaultBaud == baud &&
                        p.defaultParity == parity &&
                        p.defaultStopBits == stop &&
                        p.parameters.isNotEmpty,
                  )
                  .take(24)
                  .toList();
              SensorProfile? matched;
              for (final cand in candidates) {
                try {
                  final fp = cand.parameters.first;
                  final resp = await t.transact(
                    ModbusFrame.readRequest(
                      id,
                      cand.function,
                      fp.address,
                      fp.type.registerCount,
                    ),
                    timeout: AppConstants.scanTimeout,
                  );
                  parseReadResponse(resp, expectSlave: id);
                  matched = cand;
                  break;
                } catch (_) {}
              }
              if (_simulation) matched ??= _profile;
              if (mounted) {
                setState(() {
                  _detected.add((slave: id, cfg: cfg, profile: matched));
                  _scanResults.add(
                    'Ditemukan: slave $id, $baud 8$parity$stop'
                    '${matched != null ? ' \u2014 ${matched.name}' : ' \u2014 profil belum cocok, pilih manual'}',
                  );
                });
              }
            }
            await t.close();
          }
        }
      }
      if (_detected.isEmpty && mounted) {
        setState(
          () => _scanResults.add(
            'Tidak ditemukan sensor pada slave 1-32. Periksa kabel A/B, power sensor, lalu Scan ulang.',
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _scanResults.add('Scan gagal: $e'));
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanProgress = '';
          _autoScanned = true;
        });
      }
      if (wasConnected) _connect();
    }
  }

  Future<void> _pickDetected(
    ({int slave, SerialConfig cfg, SensorProfile? profile}) d,
  ) async {
    setState(() {
      if (d.profile != null) _profile = d.profile!;
      _slave = d.slave;
      _serial = d.cfg;
      _values.clear();
      _tab = 0;
      if (_simulation) _sim = SimulationTransport(_profile);
    });
    await _disconnect();
    await _connect();
  }

  Future<void> _writeConfig(String label, int? register, int value) async {
    if (!_connected || _transport == null) {
      _snack('Hubungkan dulu sebelum mengubah konfigurasi.');
      return;
    }
    if (register == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Register belum terverifikasi'),
          content: Text(
            'Register konfigurasi $label untuk ${_profile.name} belum '
            'terverifikasi dari datasheet. Menulis ke register yang salah bisa '
            'mengubah perilaku sensor. Lanjutkan dengan register tebakan umum 0x0100?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Tetap tulis'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      register = 0x0100;
    }
    try {
      final req = ModbusFrame.writeSingle(_slave, register, value);
      _log('TX tulis $label: ${ModbusFrame.hex(req)}');
      final resp = await _transport!.transact(req);
      _log('RX ${ModbusFrame.hex(resp)}');
      _snack(
        '$label berhasil ditulis. Sambung ulang dengan setting baru, lalu Auto-Scan untuk verifikasi.',
      );
    } catch (e) {
      _snack('Tulis $label gagal: $e');
    }
  }

  void _snack(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.of(context).size.width >= AppConstants.wideLayoutBreakpoint;
    final pages = [_monitorPage(), _scanPage(), _configPage(), _catalogPage()];
    final titles = [
      'Baca Sensor',
      'Auto-Scan',
      'Konfigurasi',
      'Katalog & Profil',
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0B0B),
        foregroundColor: AppColors.ink,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sensor Modbus Mertani',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            Text(
              titles[_tab],
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Chip(
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              side: BorderSide.none,
              label: Text(
                _connected
                    ? (_simulation ? 'Simulasi' : 'Terhubung')
                    : 'Terputus',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                setState(() => _tab = i);
                if (i == 0 && !_connected) _scan(auto: true);
              },
              backgroundColor: AppColors.surface,
              indicatorColor: AppColors.indicator,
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
          Expanded(child: pages[_tab]),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                setState(() => _tab = i);
                if (i == 0 && !_connected) _scan(auto: true);
              },
              backgroundColor: const Color(0xFF0B0B0B),
              indicatorColor: AppColors.indicator,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.monitor_heart_outlined),
                  label: 'Pantau',
                ),
                NavigationDestination(
                  icon: Icon(Icons.radar_outlined),
                  label: 'Scan',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  label: 'Konfigurasi',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_books_outlined),
                  label: 'Katalog',
                ),
              ],
            ),
    );
  }

  Widget _connectionCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.cable_outlined,
                  size: 18,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Koneksi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const Spacer(),
                const Text('Simulasi', style: TextStyle(fontSize: 13)),
                Switch(
                  value: _simulation,
                  activeThumbColor: AppColors.accent,
                  onChanged: _connected
                      ? null
                      : (v) {
                          setState(() => _simulation = v);
                          _refreshPorts();
                        },
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<SensorProfile>(
              initialValue: _profile,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Profil sensor'),
              items: _allProfiles
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text(
                        '${p.name}${p.sku.isEmpty ? '' : ' · ${p.sku}'}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (p) {
                if (p == null) return;
                setState(() {
                  _profile = p;
                  _slave = p.defaultSlave;
                  _serial = SerialConfig(
                    p.defaultBaud,
                    p.defaultParity,
                    p.defaultStopBits,
                  );
                  _values.clear();
                  _sim = SimulationTransport(p);
                });
              },
            ),
            const SizedBox(height: 6),
            Text(
              _profile.verify.label,
              style: TextStyle(
                fontSize: 12,
                color: _profile.verify == VerifyStatus.belum
                    ? AppColors.accent
                    : AppColors.muted,
              ),
            ),
            if (_profile.note.isNotEmpty)
              Text(
                _profile.note,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    initialValue: _port,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _simulation ? 'Port' : 'Port serial / USB',
                    ),
                    items: _ports
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) => setState(() => _port = v),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    key: ValueKey('slave-$_slave'),
                    initialValue: '$_slave',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Slave ID'),
                    onChanged: (v) => _slave = int.tryParse(v) ?? _slave,
                  ),
                ),
                SizedBox(
                  width: 130,
                  child: DropdownButtonFormField<int>(
                    initialValue: _serial.baud,
                    decoration: const InputDecoration(labelText: 'Baud rate'),
                    items: AppConstants.baudOptions
                        .map(
                          (b) => DropdownMenuItem(value: b, child: Text('$b')),
                        )
                        .toList(),
                    onChanged: (v) => setState(
                      () => _serial = SerialConfig(
                        v!,
                        _serial.parity,
                        _serial.stopBits,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<String>(
                    initialValue: _serial.parity,
                    decoration: const InputDecoration(labelText: 'Parity'),
                    items: const [
                      DropdownMenuItem(value: 'N', child: Text('None')),
                      DropdownMenuItem(value: 'E', child: Text('Even')),
                      DropdownMenuItem(value: 'O', child: Text('Odd')),
                    ],
                    onChanged: (v) => setState(
                      () => _serial = SerialConfig(
                        _serial.baud,
                        v!,
                        _serial.stopBits,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<int>(
                    initialValue: _serial.stopBits,
                    decoration: const InputDecoration(labelText: 'Stop bit'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1')),
                      DropdownMenuItem(value: 2, child: Text('2')),
                    ],
                    onChanged: (v) => setState(
                      () => _serial = SerialConfig(
                        _serial.baud,
                        _serial.parity,
                        v!,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _connected ? _disconnect : _connect,
                  icon: Icon(
                    _connected ? Icons.link_off_outlined : Icons.link_outlined,
                    size: 18,
                  ),
                  label: Text(_connected ? 'Putuskan' : 'Hubungkan'),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: _refreshPorts,
                  icon: const Icon(Icons.refresh_outlined, size: 18),
                  label: const Text('Muat ulang port'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _status,
              style: const TextStyle(fontSize: 13, color: AppColors.muted),
            ),
            if (_lastRead != null)
              Text(
                'Terakhir dibaca ${_lastRead.toString().substring(11, 19)}',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _detectedCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.radar_outlined,
                  size: 18,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Sensor terdeteksi',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _scanning ? null : () => _scan(),
                  icon: const Icon(Icons.refresh_outlined, size: 16),
                  label: const Text('Scan ulang'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_scanning) ...[
              const LinearProgressIndicator(
                color: AppColors.accent,
                backgroundColor: AppColors.indicator,
              ),
              const SizedBox(height: 6),
              Text(
                _scanProgress.isEmpty
                    ? 'Memindai otomatis\u2026'
                    : _scanProgress,
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ] else if (_detected.isEmpty)
              Text(
                _autoScanned
                    ? 'Belum ada sensor terdeteksi. Periksa kabel A/B dan power, lalu Scan ulang.'
                    : 'Memindai otomatis saat perangkat terhubung\u2026',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              )
            else
              ..._detected.map(
                (d) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.sensors_outlined,
                    size: 20,
                    color: AppColors.accent,
                  ),
                  title: Text(
                    d.profile?.name ?? 'Perangkat Modbus (profil belum cocok)',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Slave ${d.slave} \u00b7 ${d.cfg.label}'
                    '${d.profile != null ? ' \u00b7 ${d.profile!.category}' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                  trailing: FilledButton(
                    onPressed: () => _pickDetected(d),
                    child: const Text('Baca'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _monitorPage() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _detectedCard(),
        const SizedBox(height: 12),
        _connectionCard(),
        const SizedBox(height: 16),
        Text(
          'Parameter ${_profile.name}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Nilai matang hasil konversi register — bukan hex mentah. Polling tiap 1 detik.',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth > 900
                ? 4
                : c.maxWidth > 560
                ? 3
                : 2;
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.9,
              children: _profile.parameters.map((p) {
                final v = _values[p.name];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              v == null ? '—' : v.toStringAsFixed(p.decimals),
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              p.unit,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Register 0x${p.address.toRadixString(16).padLeft(4, '0').toUpperCase()} · ${p.type.label}'
                          '${p.scale != 1 ? ' · skala ${p.scale}' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Debug frame (hex)',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                if (_debug.isEmpty)
                  const Text(
                    'Belum ada frame. Hubungkan sensor untuk mulai.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  )
                else
                  ..._debug
                      .take(12)
                      .map(
                        (d) => Text(
                          d,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: AppColors.muted,
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _scanPage() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Auto-scan sensor',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Memindai kombinasi baud rate, parity, stop bit, dan slave ID 1–32 '
                  'dengan profil ${_profile.name}'
                  '${_simulation ? ' (mode simulasi: sensor virtual slave ${_sim?.slave ?? _profile.defaultSlave}, ${_sim?.config.label ?? ''})' : ''}.',
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _scanning ? null : _scan,
                  icon: const Icon(Icons.radar_outlined, size: 18),
                  label: Text(_scanning ? 'Memindai…' : 'Mulai scan'),
                ),
                if (_scanProgress.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    color: AppColors.accent,
                    backgroundColor: AppColors.indicator,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _scanProgress,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ..._scanResults.map(
                  (r) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      r.startsWith('Ditemukan')
                          ? Icons.check_circle_outline
                          : Icons.info_outline,
                      size: 18,
                      color: r.startsWith('Ditemukan')
                          ? AppColors.accent
                          : AppColors.muted,
                    ),
                    title: Text(r, style: const TextStyle(fontSize: 13)),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _connectionCard(),
      ],
    );
  }

  Widget _configPage() {
    final c = _profile.config;
    return ConfigForm(
      profile: _profile,
      slave: _slave,
      serial: _serial,
      onWrite: (label, value) {
        final reg = switch (label) {
          'Slave Address' => c.slaveAddress,
          'Baud Rate' => c.baudRate,
          'Parity' => c.parity,
          _ => c.stopBits,
        };
        _writeConfig(label, reg, value);
      },
    );
  }

  Widget _catalogPage() {
    return CatalogView(
      entries: _catalog,
      totalFiles: _catalogTotal,
      profiles: _allProfiles,
      onUseProfile: (p) => setState(() {
        _profile = p;
        _slave = p.defaultSlave;
        _serial = SerialConfig(
          p.defaultBaud,
          p.defaultParity,
          p.defaultStopBits,
        );
        _sim = SimulationTransport(p);
        _tab = 0;
      }),
      onAddCustom: (p) => setState(() => _custom.add(p)),
      onCompleteEntry: (e) async {
        final p = await showDialog<SensorProfile>(
          context: context,
          builder: (_) => CustomProfileDialog(
            prefillName: e.name,
            prefillCategory: e.category,
          ),
        );
        if (p != null) {
          setState(() {
            _custom.add(p);
            _profile = p;
            _sim = SimulationTransport(p);
            _tab = 0;
          });
          _snack('Profil "${p.name}" disimpan dan dipilih.');
        }
      },
    );
  }
}
