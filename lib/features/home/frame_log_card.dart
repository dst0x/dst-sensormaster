import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

// Frame TX/RX terakhir dalam hex, buat memeriksa kabel dan setting
// saat sensor tidak menjawab.
class FrameLogCard extends StatelessWidget {
  final ValueListenable<List<String>> lines;

  const FrameLogCard({super.key, required this.lines});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: lines,
      builder: (context, frameLines, _) => _card(context, frameLines),
    );
  }

  Widget _card(BuildContext context, List<String> frameLines) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Debug frame (hex)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.palette.ink,
              ),
            ),
            const SizedBox(height: 8),
            if (frameLines.isEmpty)
              Text(
                'Belum ada frame. Hubungkan sensor untuk mulai.',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              )
            else
              ...frameLines
                  .take(12)
                  .map(
                    (line) => Text(
                      line,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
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
