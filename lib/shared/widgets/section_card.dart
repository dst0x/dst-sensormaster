import 'package:flutter/material.dart';

/// Kartu bagian standar: judul kecil di atas, isi di bawah.
///
/// Mengikuti tema Varian D (kartu #161616, hairline, radius 16)
/// dari `AppTheme`, tanpa dekorasi tambahan.
class SectionCard extends StatelessWidget {
  /// Judul bagian.
  final String title;

  /// Isi kartu.
  final Widget child;

  /// Buat kartu bagian.
  const SectionCard({super.key, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
