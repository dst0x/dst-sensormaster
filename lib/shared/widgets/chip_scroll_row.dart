import 'package:flutter/material.dart';

// Deret chip satu baris yang bisa digeser horizontal. Dipakai
// hierarki kategori/tipe supaya chip tidak membungkus jadi
// beberapa baris berantakan di kolom sempit.
class ChipScrollRow extends StatelessWidget {
  final List<Widget> children;

  const ChipScrollRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            children[i],
          ],
        ],
      ),
    );
  }
}
