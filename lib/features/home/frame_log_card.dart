import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

// Strip debug ringkas: frame TX/RX terakhir dalam hex, buat
// memeriksa kabel dan setting saat sensor tidak menjawab.
// Hanya empat baris terakhir; riwayat penuh tidak ditampilkan
// supaya panel profil tetap padat.
class FrameLogCard extends StatelessWidget {
  final ValueListenable<List<String>> lines;

  const FrameLogCard({super.key, required this.lines});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: lines,
      builder: (context, frameLines, _) => _strip(context, frameLines),
    );
  }

  Widget _strip(BuildContext context, List<String> frameLines) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'DEBUG FRAME',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: palette.muted,
                ),
              ),
              const Spacer(),
              Text(
                frameLines.isEmpty ? 'HEX' : '${frameLines.length} FRAME',
                style: TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  color: palette.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (frameLines.isEmpty)
            Text(
              'Belum ada frame. Hubungkan sensor untuk mulai.',
              style: TextStyle(fontSize: 12, color: palette.muted),
            )
          else
            ...frameLines
                .take(4)
                .map(
                  (line) => Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: palette.muted,
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}
