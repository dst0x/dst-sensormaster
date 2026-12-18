import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:sensor_modbus/app/app_theme.dart';

class GlassNavItem {
  const GlassNavItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

// Bar navigasi melayang bentuk pill kaca. Hanya bar ini yang
// memakai blur, permukaan lain tetap flat.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glass = (dark ? Colors.white : Colors.black).withValues(
      alpha: dark ? 0.08 : 0.05,
    );
    final edge = (dark ? Colors.white : Colors.black).withValues(alpha: 0.18);
    // Center horizontal dan naik dari tepi bawah supaya tidak
    // menempel gesture bar. RepaintBoundary mengisolasi blur kaca
    // dari repaint konten di belakangnya.
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                // Sigma 12 cukup untuk efek kaca dan jauh lebih
                // murah daripada 18 di GPU kelas bawah.
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: glass,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: edge),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.35 : 0.12,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < items.length; index++) ...[
                        if (index > 0) const SizedBox(width: 5),
                        _navItem(context, index, palette, dark),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(
    BuildContext context,
    int index,
    AppPalette palette,
    bool dark,
  ) {
    final item = items[index];
    final selected = index == selectedIndex;
    // Varian glass pertama pilihan Dani: aktif pill kaca sedikit
    // lebih terang berisi ikon dan label, sisanya lingkaran kaca
    // hanya ikon. Aksen lime hanya garis tipis pada item aktif.
    final activeColor = (dark ? Colors.white : Colors.black).withValues(
      alpha: dark ? 0.22 : 0.08,
    );
    final activeInk = palette.ink;
    return Material(
      color: selected
          ? activeColor
          : (dark ? Colors.white : Colors.black).withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected
              ? const Color(0xFFA6E22E).withValues(alpha: 0.55)
              : (dark ? Colors.white : Colors.black).withValues(alpha: 0.14),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => onSelected(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 50,
          padding: EdgeInsets.symmetric(horizontal: selected ? 18 : 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                item.icon,
                size: 22,
                color: selected ? activeInk : palette.ink,
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Text(
                  item.label,
                  style: TextStyle(
                    color: activeInk,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
