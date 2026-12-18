import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

// Frame TX/RX terakhir dalam hex, buat memeriksa kabel dan setting
// saat sensor tidak menjawab.
class FrameLogCard extends StatelessWidget {
  final List<String> lines;

  const FrameLogCard({super.key, required this.lines});

  @override
  Widget build(BuildContext context) {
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
            if (lines.isEmpty)
              Text(
                'Belum ada frame. Hubungkan sensor untuk mulai.',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              )
            else
              ...lines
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
