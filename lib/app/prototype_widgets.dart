// ignore_for_file: type=lint
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract class ProtoColors {
  static const bg = Color(0xFFFCFCF9);
  static const surface = Colors.white;
  static const ink = Color(0xFF0A0F1E);
  static const muted = Color(0xFF6B7280);
  static const line = Color(0xFFEAE8E0);
  static const accent = Color(0xFF0B6B4D);
  static const accent2 = Color(0xFF14B87A);
  static const lime = Color(0xFFEAF7EF);
  static const warn = Color(0xFF9A5A0A);
  static const warnSub = Color(0xFFFFF7ED);
  static const crit = Color(0xFFDC2626);
  static const radius = 20.0;
  static const radiusSm = 14.0;
}

class ProtoNotch extends StatelessWidget {
  const ProtoNotch({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      color: ProtoColors.ink,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '◉ TSENAKO 2.9.1',
            style: GoogleFonts.ibmPlexMono(
              textStyle: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Text(
            'v2.9.1 • impeccable',
            style: GoogleFonts.ibmPlexMono(
              textStyle: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProtoAppBar extends StatelessWidget {
  const ProtoAppBar({super.key});
  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          height: 50,
          decoration: const BoxDecoration(
            color: Color(0xD4FFFFFF),
            border: Border(bottom: BorderSide(color: ProtoColors.line)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: ProtoColors.ink,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Center(
                      child: Text(
                        'T',
                        style: GoogleFonts.fraunces(
                          textStyle: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'tsenako',
                    style: GoogleFonts.spaceGrotesk(
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.8,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: ProtoColors.line),
                      borderRadius: BorderRadius.circular(999),
                      color: Colors.white,
                    ),
                    child: Text(
                      'MGA',
                      style: GoogleFonts.ibmPlexMono(
                        textStyle: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: ProtoColors.ink,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '● Live',
                      style: TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProtoBottomNav extends StatelessWidget {
  const ProtoBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });
  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _items = [
    (label: 'Accueil', icon: Icons.home_outlined),
    (label: 'Vendre', icon: Icons.point_of_sale),
    (label: 'Stock', icon: Icons.inventory_2_outlined),
    (label: 'Alertes', icon: Icons.notifications_outlined),
    (label: 'Plus', icon: Icons.more_horiz),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scaledLabelHeight = MediaQuery.textScalerOf(context).scale(12);
    final itemHeight = (scaledLabelHeight + 43).clamp(56.0, 76.0);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.94),
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
          child: Row(
            children: List.generate(_items.length, (i) {
              final active = i == currentIndex;
              final item = _items[i];
              final color = active ? scheme.primary : scheme.onSurfaceVariant;
              return Expanded(
                child: Semantics(
                  label: _semanticLabel(item.label, active),
                  button: true,
                  selected: active,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onTap(i),
                    child: Container(
                      height: itemHeight,
                      padding: const EdgeInsets.symmetric(
                        vertical: 3,
                        horizontal: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 34,
                            height: 24,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: active
                                  ? scheme.primaryContainer
                                  : Colors.transparent,
                            ),
                            alignment: Alignment.center,
                            child: Icon(item.icon, size: 20, color: color),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  static String _semanticLabel(String label, bool active) =>
      '$label${active ? ' — sélectionné' : ''}';
}

class ProtoCard extends StatelessWidget {
  const ProtoCard({
    super.key,
    required this.child,
    this.ink = false,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final bool ink;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: ink ? ProtoColors.ink : Colors.white,
        borderRadius: BorderRadius.circular(ProtoColors.radius),
        border: Border.all(color: ink ? ProtoColors.ink : ProtoColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: ink ? 0.0 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class ProtoChip extends StatelessWidget {
  const ProtoChip({
    super.key,
    required this.label,
    this.pri = false,
    required this.onTap,
    this.icon,
  });
  final String label;
  final bool pri;
  final VoidCallback onTap;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: pri ? ProtoColors.ink : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: pri ? ProtoColors.ink : ProtoColors.line),
        ),
        child: Text(
          '${icon != null ? '$icon ' : ''}$label',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: pri ? Colors.white : ProtoColors.ink,
          ),
        ),
      ),
    );
  }
}

class ProtoRow extends StatelessWidget {
  const ProtoRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: ProtoColors.line),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: ProtoColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (trailing == null)
              const Text('›', style: TextStyle(color: ProtoColors.muted)),
          ],
        ),
      ),
    );
  }
}
