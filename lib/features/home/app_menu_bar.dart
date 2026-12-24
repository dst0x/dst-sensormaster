import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/core/transport/serial_transport.dart';
import 'package:sensor_modbus/shared/widgets/serial_setting_fields.dart';

// Menu bar kecil gaya desktop di atas navbar utama
// (desain terbaru Dani 24 Des 2026): File, Connect, Help.
// Semua setingan koneksi ada di Connect; baud, parity, stop bit,
// dan slave ID satu nilai yang sama dengan menu Konfigurasi
// karena state-nya dipegang HomePage.
class AppMenuBar extends StatefulWidget {
  final List<String> ports;
  final String? selectedPort;
  final void Function(String?) onPortChanged;
  final int slaveId;
  final void Function(int) onSlaveIdChanged;
  final SerialSettings settings;
  final void Function(SerialSettings) onSettingsChanged;
  final bool simulation;
  final void Function(bool)? onSimulationChanged;
  final bool connected;
  final VoidCallback? onConnectToggle;
  final VoidCallback onRefreshPorts;
  final VoidCallback onExportLog;

  const AppMenuBar({
    super.key,
    required this.ports,
    required this.selectedPort,
    required this.onPortChanged,
    required this.slaveId,
    required this.onSlaveIdChanged,
    required this.settings,
    required this.onSettingsChanged,
    required this.simulation,
    required this.onSimulationChanged,
    required this.connected,
    required this.onConnectToggle,
    required this.onRefreshPorts,
    required this.onExportLog,
  });

  @override
  State<AppMenuBar> createState() => _AppMenuBarState();
}

class _AppMenuBarState extends State<AppMenuBar> {
  // Menu yang sedang terbuka: 'file', 'connect', 'help', atau null.
  // Panel menu adalah popup overlay melayang di atas konten
  // (Dani 24 Des 2026: "Ininya pop up aja"), bukan bagian dari
  // layout, jadi membuka menu tidak menggeser isi halaman.
  String? _openMenu;
  String? _slaveIdError;
  OverlayEntry? _menuEntry;
  final _menuBarKey = GlobalKey();
  final _buttonKeys = <String, GlobalKey>{
    'file': GlobalKey(),
    'connect': GlobalKey(),
    'help': GlobalKey(),
  };

  @override
  void didUpdateWidget(AppMenuBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Setingan berubah dari luar (mis. toggle Simulasi) harus
    // langsung terlihat di popup yang sedang terbuka.
    // Ditunda ke frame berikutnya: markNeedsBuild tidak boleh
    // dipanggil saat build berjalan.
    if (_menuEntry != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _menuEntry?.markNeedsBuild();
      });
    }
  }

  @override
  void dispose() {
    _removeMenuEntry();
    super.dispose();
  }

  bool _onKeyEvent(KeyEvent event) {
    if (_openMenu != null &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _closeMenus();
      return true;
    }
    return false;
  }

  void _removeMenuEntry() {
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    _menuEntry?.remove();
    _menuEntry = null;
  }

  void _toggleMenu(String menu) {
    if (_openMenu == menu) {
      _closeMenus();
    } else {
      setState(() => _openMenu = menu);
      _showMenuPopup(menu);
    }
  }

  void _closeMenus() {
    _removeMenuEntry();
    if (_openMenu != null && mounted) {
      setState(() => _openMenu = null);
    } else {
      _openMenu = null;
    }
  }

  void _showMenuPopup(String menu) {
    _removeMenuEntry();
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    final overlay = Overlay.of(context);
    _menuEntry = OverlayEntry(
      builder: (overlayContext) {
        final screen = MediaQuery.of(overlayContext).size;
        // Jangkar: tepat di bawah tombol menu yang diklik.
        var left = 10.0;
        var top = 0.0;
        final buttonBox =
            _buttonKeys[menu]?.currentContext?.findRenderObject() as RenderBox?;
        if (buttonBox != null && buttonBox.hasSize) {
          final offset = buttonBox.localToGlobal(Offset.zero);
          left = offset.dx;
          top = offset.dy + buttonBox.size.height + 6;
        }
        final wide = menu == 'connect';
        final panelWidth = wide ? (screen.width - 20).clamp(0.0, 322.0) : 224.0;
        left = left.clamp(
          10.0,
          (screen.width - panelWidth - 10).clamp(10.0, screen.width),
        );
        // Penghalang klik luar mulai di bawah menu bar supaya
        // tombol File/Connect/Help tetap bisa diklik untuk
        // pindah menu atau menutup popup.
        var barrierTop = top - 6;
        final barBox =
            _menuBarKey.currentContext?.findRenderObject() as RenderBox?;
        if (barBox != null && barBox.hasSize) {
          barrierTop =
              barBox.localToGlobal(Offset.zero).dy + barBox.size.height;
        }
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: barrierTop,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeMenus,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              child: Material(
                type: MaterialType.transparency,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (screen.height - top - 12).clamp(
                      0.0,
                      screen.height,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: _menuPanel(overlayContext, menu, panelWidth),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_menuEntry!);
  }

  String get _statusLabel {
    final port = widget.simulation
        ? 'Simulasi'
        : (widget.selectedPort ?? 'Port belum dipilih');
    final state = widget.simulation
        ? 'Simulasi'
        : widget.connected
        ? 'Terhubung'
        : 'Terputus';
    return '$port · ${widget.settings.label} · $state';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: _menuBarKey,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.background,
        border: Border(
          top: BorderSide(color: palette.border),
          bottom: BorderSide(color: palette.border),
        ),
      ),
      child: Row(
        children: [
          _menuButton(context, 'file', 'File'),
          _menuButton(context, 'connect', 'Connect'),
          _menuButton(context, 'help', 'Help'),
          const Spacer(),
          // Status ringkas di kanan; disembunyikan di layar
          // sempit seperti preview (max-width 560px).
          if (MediaQuery.of(context).size.width > 560)
            Flexible(
              child: Text(
                _statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: palette.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _menuButton(BuildContext context, String menu, String label) {
    final palette = context.palette;
    final open = _openMenu == menu;
    return Padding(
      key: _buttonKeys[menu],
      padding: const EdgeInsets.only(right: 2),
      child: InkWell(
        onTap: () => _toggleMenu(menu),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: open ? palette.indicator : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: open
                  ? palette.accent.withValues(alpha: 0.45)
                  : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: open ? palette.accent : palette.muted,
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuPanel(BuildContext context, String menu, double width) {
    final palette = context.palette;
    final wide = menu == 'connect';
    return Container(
      width: width,
      padding: EdgeInsets.all(wide ? 14 : 6),
      decoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 34,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: switch (menu) {
        'file' => _filePanel(context),
        'connect' => _connectPanel(context),
        _ => _helpPanel(context),
      },
    );
  }

  Widget _menuAction(BuildContext context, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
      ),
    );
  }

  Widget _filePanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _menuAction(context, 'Ekspor log…', () {
          _closeMenus();
          widget.onExportLog();
        }),
        Container(
          height: 1,
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          color: context.palette.border,
        ),
        _menuAction(context, 'Keluar', () {
          _closeMenus();
          SystemNavigator.pop();
        }),
      ],
    );
  }

  Widget _helpPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _menuAction(context, 'Tentang', () {
          _closeMenus();
          _showHelpDialog(context, tentang: true);
        }),
        _menuAction(context, 'Panduan', () {
          _closeMenus();
          _showHelpDialog(context, tentang: false);
        }),
      ],
    );
  }

  void _showHelpDialog(BuildContext context, {required bool tentang}) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tentang ? 'Tentang' : 'Panduan'),
        content: SingleChildScrollView(
          child: tentang
              ? const Text(
                  'Sensor Modbus Mertani — aplikasi baca, scan, '
                  'konfigurasi, dan kalibrasi sensor Modbus Mertani.\n\n'
                  'Menu bar File · Connect · Help ada di atas navbar '
                  'utama; setingan koneksi ada di Connect dan '
                  'tersinkron dengan menu Konfigurasi.',
                )
              : const Text(
                  '1. Connect — atur port serial, slave ID, baud rate, '
                  'parity, stop bit, dan simulasi, lalu Hubungkan. '
                  'Setingan ini tersinkron dengan menu Konfigurasi.\n'
                  '2. Baca Sensor — kartu Profil hanya untuk memilih '
                  'profil sensor, lalu Scan ulang. Hanya profil '
                  'terpilih yang diprobe, jadi tidak bentrok dengan '
                  'sensor lain.\n'
                  '3. Auto-Scan — memindai semua sensor di bus, tidak '
                  'terpaku profil terpilih.\n'
                  '4. Konfigurasi — ubah slave address, baud rate, '
                  'parity, dan stop bit di sensor.\n'
                  '5. Kalibrasi — hanya register terverifikasi yang '
                  'bisa ditulis, selalu dengan konfirmasi lama → baru.\n'
                  '6. Simulasi dimatikan tidak langsung menghubungkan '
                  'port; hubungkan manual lewat Connect.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _connectPanel(BuildContext context) {
    final palette = context.palette;
    Widget fieldLabel(String text) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 5),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: palette.muted,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text(
            'PORT SERIAL / USB',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: palette.muted,
            ),
          ),
        ),
        DropdownButtonFormField<String>(
          initialValue: widget.ports.contains(widget.selectedPort)
              ? widget.selectedPort
              : null,
          isExpanded: true,
          decoration: const InputDecoration(
            hintText: 'Port belum ada',
            isDense: true,
          ),
          items: widget.ports
              .map((port) => DropdownMenuItem(value: port, child: Text(port)))
              .toList(),
          onChanged: widget.onPortChanged,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fieldLabel('Baud rate'),
                  BaudRateField(
                    baudRate: widget.settings.baudRate,
                    label: '',
                    onChanged: (rate) => widget.onSettingsChanged(
                      SerialSettings(
                        rate,
                        widget.settings.parity,
                        widget.settings.stopBits,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fieldLabel('Parity'),
                  ParityField(
                    parity: widget.settings.parity,
                    label: '',
                    onChanged: (parity) => widget.onSettingsChanged(
                      SerialSettings(
                        widget.settings.baudRate,
                        parity,
                        widget.settings.stopBits,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fieldLabel('Stop bit'),
                  StopBitsField(
                    stopBits: widget.settings.stopBits,
                    label: '',
                    onChanged: (stopBits) => widget.onSettingsChanged(
                      SerialSettings(
                        widget.settings.baudRate,
                        widget.settings.parity,
                        stopBits,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fieldLabel('Slave ID'),
                  TextFormField(
                    key: ValueKey('menu-slave-${widget.slaveId}'),
                    initialValue: '${widget.slaveId}',
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration: InputDecoration(
                      isDense: true,
                      errorText: _slaveIdError,
                    ),
                    onChanged: (text) {
                      final parsed = int.tryParse(text);
                      final valid =
                          parsed != null && parsed >= 0 && parsed <= 255;
                      setState(
                        () => _slaveIdError = valid ? null : 'Harus 0-255',
                      );
                      _menuEntry?.markNeedsBuild();
                      if (valid) widget.onSlaveIdChanged(parsed);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              'Simulasi',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
            const Spacer(),
            Switch(
              value: widget.simulation,
              activeThumbColor: palette.accent,
              onChanged: widget.onSimulationChanged,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: widget.onConnectToggle == null
                    ? null
                    : () {
                        _closeMenus();
                        widget.onConnectToggle!();
                      },
                child: Text(widget.connected ? 'Putuskan' : 'Hubungkan'),
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: widget.onRefreshPorts,
                icon: const Icon(Icons.refresh_outlined, size: 14),
                label: const Text(
                  'Muat ulang port',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: palette.border),
        const SizedBox(height: 10),
        Text(
          'Semua setingan koneksi ada di sini: port, slave ID, '
          'baud rate, parity, stop bit, hubungkan / putuskan, dan '
          'simulasi. Baud, parity, stop bit, dan slave ID '
          'tersinkron dengan menu Konfigurasi.',
          style: TextStyle(fontSize: 11.5, height: 1.65, color: palette.muted),
        ),
      ],
    );
  }
}
