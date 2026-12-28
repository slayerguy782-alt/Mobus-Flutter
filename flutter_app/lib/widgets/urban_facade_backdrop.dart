import 'package:flutter/material.dart';

/// Exact Flutter port of `UrbanFacadeBackdrop` from the MôBus web AuthGatePanel.
class UrbanFacadeBackdrop extends StatelessWidget {
  const UrbanFacadeBackdrop({super.key, required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _UrbanFacadePainter(dark: dark),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.5, 1.0],
                colors: dark
                    ? [
                        Colors.black.withValues(alpha: 0.45),
                        Colors.black.withValues(alpha: 0.35),
                        Colors.black.withValues(alpha: 0.78),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.68),
                        Colors.white.withValues(alpha: 0.80),
                        Colors.white.withValues(alpha: 0.94),
                      ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UrbanFacadePainter extends CustomPainter {
  _UrbanFacadePainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 430.0;
    final sy = size.height / 932.0;

    Offset p(double x, double y) => Offset(x * sx, y * sy);

    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.52, 1.0],
        colors: dark
            ? const [Color(0xFF1D1D20), Color(0xFF131316), Color(0xFF0D0D10)]
            : const [Color(0xFFF4F4F5), Color(0xFFFAFAFA), Color(0xFFEFEFEF)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final fillPrimary = dark ? const Color(0xFF27272A) : const Color(0xFFD4D4D8);
    final fillSecondary =
        dark ? const Color(0xFF1F1F23) : const Color(0xFFE4E4E7);
    final fillHighlight =
        dark ? const Color(0xFF323238) : const Color(0xFFEDEDF0);
    final strokeColor = dark
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFF09090B).withValues(alpha: 0.06);

    void poly(List<Offset> pts, Color color, double opacity) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final pt in pts.skip(1)) {
        path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: opacity));
    }

    // Left architectural flank
    poly([p(0, 0), p(112, 0), p(146, 560), p(0, 720)], fillSecondary,
        dark ? 0.68 : 0.45);
    poly([p(22, 0), p(98, 0), p(124, 520), p(56, 560)], fillPrimary,
        dark ? 0.52 : 0.32);
    poly([p(104, 80), p(162, 120), p(176, 560), p(126, 560)], fillHighlight,
        dark ? 0.35 : 0.36);

    // Right architectural flank
    poly([p(430, 0), p(318, 0), p(284, 560), p(430, 720)], fillSecondary,
        dark ? 0.68 : 0.45);
    poly([p(408, 0), p(332, 0), p(306, 520), p(374, 560)], fillPrimary,
        dark ? 0.52 : 0.32);
    poly([p(326, 80), p(268, 120), p(254, 560), p(304, 560)], fillHighlight,
        dark ? 0.35 : 0.36);

    // Distant center skyline
    canvas.drawRect(
      Rect.fromLTWH(172 * sx, 190 * sy, 32 * sx, 390 * sy),
      Paint()..color = fillSecondary.withValues(alpha: dark ? 0.35 : 0.28),
    );
    canvas.drawRect(
      Rect.fromLTWH(210 * sx, 140 * sy, 28 * sx, 440 * sy),
      Paint()..color = fillPrimary.withValues(alpha: dark ? 0.30 : 0.24),
    );
    canvas.drawRect(
      Rect.fromLTWH(242 * sx, 230 * sy, 24 * sx, 350 * sy),
      Paint()..color = fillSecondary.withValues(alpha: dark ? 0.28 : 0.22),
    );

    // Perspective street grid lines
    final gridPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = 1.0;
    canvas.drawLine(p(215, 540), p(0, 932), gridPaint);
    canvas.drawLine(p(215, 540), p(430, 932), gridPaint);
    canvas.drawLine(p(215, 540), p(108, 932), gridPaint);
    canvas.drawLine(p(215, 540), p(322, 932), gridPaint);
    for (final y in [160.0, 270.0, 380.0, 490.0]) {
      canvas.drawLine(p(0, y), p(126, y + 40), gridPaint);
      canvas.drawLine(p(430, y), p(304, y + 40), gridPaint);
    }

    // Subtle horizontal window bands
    final bandPaint = Paint()
      ..color = strokeColor
      ..strokeWidth = 0.75;
    for (final y in [
      110.0,
      150.0,
      190.0,
      230.0,
      270.0,
      310.0,
      350.0,
      390.0,
      430.0,
      470.0,
    ]) {
      canvas.drawLine(p(24, y), p(108, y + 24), bandPaint);
      canvas.drawLine(p(406, y), p(322, y + 24), bandPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _UrbanFacadePainter oldDelegate) =>
      oldDelegate.dark != dark;
}
