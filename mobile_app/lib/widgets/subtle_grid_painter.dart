import 'package:flutter/material.dart';

class SubtleGridPainter extends CustomPainter {
  const SubtleGridPainter({required this.isLight});

  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = (isLight ? const Color(0xFF18191B) : Colors.white)
          .withValues(alpha: isLight ? 0.035 : 0.04)
      ..strokeWidth = 0.5;

    for (var x = 0.0; x <= size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant SubtleGridPainter oldDelegate) =>
      oldDelegate.isLight != isLight;
}
