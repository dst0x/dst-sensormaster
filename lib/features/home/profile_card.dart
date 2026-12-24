import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';
import 'package:sensor_modbus/data/models/sensor_profile.dart';
import 'package:sensor_modbus/shared/widgets/profile_dropdown.dart';

// Kartu Profil di Baca Sensor: hanya untuk memilih profil sensor
// (desain terbaru Dani 24 Des 2026). Setingan port, slave, baud,
// parity, stop bit, hubungkan/putuskan, dan simulasi ada di menu
// Connect pada menu bar atas, tersinkron dengan menu Konfigurasi.
class ProfileCard extends StatefulWidget {
  final List<SensorProfile> profiles;
  final SensorProfile profile;
  final void Function(SensorProfile) onProfileChanged;
  final String statusText;
  final ValueListenable<DateTime?> lastReadAt;

  const ProfileCard({
    super.key,
    required this.profiles,
    required this.profile,
    required this.onProfileChanged,
    required this.statusText,
    required this.lastReadAt,
  });

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  bool _noteExpanded = false;

  @override
  void didUpdateWidget(ProfileCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) _noteExpanded = false;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.library_books_outlined,
                  size: 16,
                  color: context.palette.accent,
                ),
                const SizedBox(width: 9),
                Text(
                  'Profil',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: context.palette.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ProfileDropdown(
              profiles: widget.profiles,
              selected: widget.profile,
              label: 'Profil sensor',
              onChanged: widget.onProfileChanged,
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.profile.verify.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: widget.profile.verify == VerifyStatus.belum
                          ? context.palette.accent
                          : context.palette.muted,
                    ),
                  ),
                ),
                if (widget.profile.note.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        setState(() => _noteExpanded = !_noteExpanded),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _noteExpanded ? 'Sembunyikan' : 'Detail sumber',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.profile.note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                widget.profile.note,
                maxLines: _noteExpanded ? null : 1,
                overflow: _noteExpanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: context.palette.muted),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              widget.statusText,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: context.palette.muted,
              ),
            ),
            ValueListenableBuilder<DateTime?>(
              valueListenable: widget.lastReadAt,
              builder: (context, lastRead, _) => lastRead == null
                  ? const SizedBox.shrink()
                  : Text(
                      'Terakhir dibaca '
                      '${lastRead.toString().substring(11, 19)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
