import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Bande géométrique tissée (6 px, inspiration lamba) pour les cartes héros.
class WovenAccentStrip extends StatelessWidget {
  const WovenAccentStrip({super.key, this.height = 6});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _WovenPainter()),
    );
  }
}

class _WovenPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const palette = [
      TColors.lime,
      TColors.mango,
      TColors.sand,
      TColors.green700,
    ];
    const segmentWidth = 18.0;
    final paint = Paint()..style = PaintingStyle.fill;
    var index = 0;
    for (double x = 0; x < size.width; x += segmentWidth) {
      paint.color = palette[index % palette.length];
      canvas.drawRect(
        Rect.fromLTWH(x, 0, segmentWidth, size.height),
        paint,
      );
      index++;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
