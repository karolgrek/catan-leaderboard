import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';

class CatanHexBackground extends StatelessWidget {
  final Widget child;

  const CatanHexBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: const _CatanHexMosaicPainter(),
        child: child,
      ),
    );
  }
}

class _CatanHexMosaicPainter extends CustomPainter {
  const _CatanHexMosaicPainter();

  static final Paint _bgPaint = Paint()..color = AppColors.parchmentBase;
  static final Paint _strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..color = AppColors.primaryBrick.withValues(
      alpha: AppConstants.hexStrokeAlpha,
    )
    ..strokeWidth = AppConstants.hexStrokeWidth;
  static final List<Paint> _palettePaints = AppColors.resourcePalette
      .map(
        (c) => Paint()
          ..style = PaintingStyle.fill
          ..color = c.withValues(alpha: AppConstants.hexColorAlpha),
      )
      .toList(growable: false);
  static final List<Offset> _hexOffsets = List<Offset>.generate(6, (i) {
    final double angle = (math.pi / 3) * i - (math.pi / 6);
    return Offset(
      AppConstants.hexRadius * math.cos(angle),
      AppConstants.hexRadius * math.sin(angle),
    );
  }, growable: false);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _bgPaint);

    const double radius = AppConstants.hexRadius;
    final double hexWidth = math.sqrt(3) * radius;
    const double vertDist = 1.5 * radius;

    int row = 0;
    for (double y = 0; y < size.height + radius * 2; y += vertDist) {
      int col = 0;
      final double offsetX = (row % 2 == 1) ? hexWidth / 2 : 0.0;
      for (double x = -hexWidth / 2 + offsetX;
          x < size.width + hexWidth;
          x += hexWidth) {
        final Path hexPath = _createPointyHexPath(x, y);
        final int colorIndex = (row * 3 + col * 2) % _palettePaints.length;

        canvas.drawPath(hexPath, _palettePaints[colorIndex]);
        canvas.drawPath(hexPath, _strokePaint);

        col++;
      }
      row++;
    }
  }

  Path _createPointyHexPath(double cx, double cy) {
    final Path path = Path()
      ..moveTo(cx + _hexOffsets[0].dx, cy + _hexOffsets[0].dy);
    for (int i = 1; i < 6; i++) {
      path.lineTo(cx + _hexOffsets[i].dx, cy + _hexOffsets[i].dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
