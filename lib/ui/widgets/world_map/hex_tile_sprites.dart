import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'world_layout.dart';

enum HexTerrain { wood, sheep, wheat, brick, ore, desert }

enum HexSpriteKey {
  wood,
  sheepPos,
  sheepNeg,
  wheat,
  brickPos,
  brickNeg,
  ore,
  desertPos,
  desertNeg,
  roundOverlay,
}

class HexSpriteCacheRegistry {
  static HexSpriteCache? _cached;

  static HexSpriteCache obtain(double dpr) {
    final existing = _cached;
    if (existing != null && existing.dpr == dpr) {
      return existing;
    }
    // Keep only the active DPR bucket to avoid accumulating bitmap memory.
    final created = HexSpriteCache(dpr: dpr);
    _cached = created;
    return created;
  }
}

class HexSpriteCache {
  static const double _pad = 2.0;
  static const double _hexR = WorldLayout.hexRadius;
  static const double _innerR = _hexR - 5.4;
  static final double logicalWidth = WorldLayout.hexWidth + _pad * 2;
  static const double logicalHeight = _hexR * 2 + _pad * 2;

  static const Color _boardMatCream = Color(0xFFF6EFE1);
  static const Color _roundMatCream = Color(0xFFFFFCF3);
  static const Color _gridMortarTan = Color(0xFFC8AA82);
  static const Color _innerRimTan = Color(0xFFCBB08B);

  final double dpr;
  final Map<HexSpriteKey, ui.Picture> pictures = {};
  final Map<HexSpriteKey, ui.Image> images = {};
  Future<void>? _rasterizeFuture;
  bool isRasterized = false;

  HexSpriteCache({required this.dpr}) {
    _recordAllPictures();
  }

  static HexSpriteKey keyFor(HexTerrain terrain, int seed) {
    switch (terrain) {
      case HexTerrain.wood:
        return HexSpriteKey.wood;
      case HexTerrain.sheep:
        return (seed & 1) == 0 ? HexSpriteKey.sheepPos : HexSpriteKey.sheepNeg;
      case HexTerrain.wheat:
        return HexSpriteKey.wheat;
      case HexTerrain.brick:
        return (seed & 2) == 0 ? HexSpriteKey.brickPos : HexSpriteKey.brickNeg;
      case HexTerrain.ore:
        return HexSpriteKey.ore;
      case HexTerrain.desert:
        return (seed & 1) == 0
            ? HexSpriteKey.desertPos
            : HexSpriteKey.desertNeg;
    }
  }

  void _recordAllPictures() {
    final Offset center = Offset(logicalWidth / 2.0, logicalHeight / 2.0);
    final Path outerHex = _createPointyHexPath(center.dx, center.dy, _hexR);
    final Path innerHex = _createPointyHexPath(center.dx, center.dy, _innerR);
    final Rect bounds = Rect.fromCircle(center: center, radius: _innerR + 2.0);
    const double s = _innerR / 58.6;

    final Paint matFillPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = _boardMatCream;
    final Paint outerGridStroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = _gridMortarTan
      ..strokeWidth = 1.45
      ..strokeJoin = StrokeJoin.round;
    final Paint innerRimStroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = _innerRimTan.withValues(alpha: 0.55)
      ..strokeWidth = 0.9;

    void recordTerrain(
      HexSpriteKey key,
      void Function(Canvas canvas) drawScene,
    ) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, logicalWidth, logicalHeight),
      );
      canvas.drawPath(outerHex, matFillPaint);
      canvas.save();
      canvas.clipPath(innerHex);
      drawScene(canvas);
      canvas.restore();
      canvas.drawPath(innerHex, innerRimStroke);
      canvas.drawPath(outerHex, outerGridStroke);
      pictures[key] = recorder.endRecording();
    }

    recordTerrain(
      HexSpriteKey.wood,
      (c) => _paintWoodScene(c, center, bounds, s),
    );
    recordTerrain(
      HexSpriteKey.sheepPos,
      (c) => _paintSheepScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      HexSpriteKey.sheepNeg,
      (c) => _paintSheepScene(c, center, bounds, s, 1),
    );
    recordTerrain(
      HexSpriteKey.wheat,
      (c) => _paintWheatScene(c, center, bounds, s),
    );
    recordTerrain(
      HexSpriteKey.brickPos,
      (c) => _paintBrickScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      HexSpriteKey.brickNeg,
      (c) => _paintBrickScene(c, center, bounds, s, 2),
    );
    recordTerrain(
      HexSpriteKey.ore,
      (c) => _paintOreScene(c, center, bounds, s),
    );
    recordTerrain(
      HexSpriteKey.desertPos,
      (c) => _paintDesertScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      HexSpriteKey.desertNeg,
      (c) => _paintDesertScene(c, center, bounds, s, 1),
    );

    // Pre-render the round-hex rim, veil, and gold border as a single overlay sprite.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, logicalWidth, logicalHeight),
    );
    final Path ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(outerHex, Offset.zero)
      ..addPath(innerHex, Offset.zero);
    canvas.drawPath(ring, Paint()..color = _roundMatCream);
    canvas.drawPath(
      innerHex,
      Paint()..color = _roundMatCream.withValues(alpha: 0.34),
    );
    canvas.drawPath(
      innerHex,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFFD4A23E).withValues(alpha: 0.88)
        ..strokeWidth = 1.8,
    );
    canvas.drawPath(outerHex, outerGridStroke);
    pictures[HexSpriteKey.roundOverlay] = recorder.endRecording();
  }

  Future<void> ensureRasterized() {
    if (isRasterized) return Future.value();
    return _rasterizeFuture ??= _rasterizeAll();
  }

  Future<void> _rasterizeAll() async {
    try {
      final int imgW = (logicalWidth * dpr).ceil();
      final int imgH = (logicalHeight * dpr).ceil();
      final double sx = imgW / logicalWidth;
      final double sy = imgH / logicalHeight;

      final entries = pictures.entries.toList();
      final results = await Future.wait(
        entries.map((entry) async {
          final scaledRecorder = ui.PictureRecorder();
          final scaledCanvas = Canvas(
            scaledRecorder,
            Rect.fromLTWH(0, 0, imgW.toDouble(), imgH.toDouble()),
          );
          scaledCanvas.scale(sx, sy);
          scaledCanvas.drawPicture(entry.value);
          final scaledPicture = scaledRecorder.endRecording();
          final img = await scaledPicture.toImage(imgW, imgH);
          scaledPicture.dispose();
          return MapEntry(entry.key, img);
        }),
      );

      for (final entry in results) {
        images[entry.key] = entry.value;
      }
      for (final pic in pictures.values) {
        pic.dispose();
      }
      pictures.clear();
      isRasterized = true;
    } catch (_) {
      // Keep the recorded ui.Picture fallback if rasterization is unavailable.
    }
  }

  static Path _createPointyHexPath(double cx, double cy, double r) {
    final Path path = Path();
    for (int i = 0; i < 6; i++) {
      final double angle = (math.pi / 3) * i - (math.pi / 6);
      final double x = cx + r * math.cos(angle);
      final double y = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  static void _paintWoodScene(Canvas canvas, Offset c, Rect bounds, double s) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF6C946D), Color(0xFF5D845F)],
        ).createShader(bounds),
    );

    const List<(double, double, double)> grove = [
      (0.0, -31.0, 0.90),
      (-15.5, -17.0, 0.95),
      (15.5, -17.0, 0.95),
      (-31.0, -2.5, 0.86),
      (0.0, -2.5, 1.00),
      (31.0, -2.5, 0.86),
      (-15.5, 13.0, 0.95),
      (15.5, 13.0, 0.95),
      (-29.0, 25.5, 0.82),
      (0.0, 27.0, 0.92),
      (29.0, 25.5, 0.82),
    ];

    final Paint trunkPaint = Paint()..color = const Color(0xFF4A3728);
    final Paint leftFoliage = Paint()..color = const Color(0xFF45714A);
    final Paint rightFoliage = Paint()..color = const Color(0xFF345B3A);

    for (final (dx, dy, scale) in grove) {
      final double tx = c.dx + dx * s;
      final double ty = c.dy + dy * s;
      final double ts = s * scale;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(tx, ty + 8.0 * ts),
            width: 2.5 * ts,
            height: 5.4 * ts,
          ),
          Radius.circular(0.6 * ts),
        ),
        trunkPaint,
      );

      // Three crisp two-tone screenprint pine tiers (bottom -> top)
      const List<(double, double, double)> tiers = [
        (-2.5, 6.2, 7.4),
        (-7.6, 1.0, 6.1),
        (-12.2, -4.2, 4.7),
      ];
      for (final (topY, botY, halfW) in tiers) {
        final Path leftHalf = Path()
          ..moveTo(tx, ty + topY * ts)
          ..lineTo(tx - halfW * ts, ty + botY * ts)
          ..lineTo(tx, ty + botY * ts)
          ..close();
        final Path rightHalf = Path()
          ..moveTo(tx, ty + topY * ts)
          ..lineTo(tx, ty + botY * ts)
          ..lineTo(tx + halfW * ts, ty + botY * ts)
          ..close();
        canvas.drawPath(leftHalf, leftFoliage);
        canvas.drawPath(rightHalf, rightFoliage);
      }
    }
  }

  static void _paintSheepScene(
    Canvas canvas,
    Offset c,
    Rect bounds,
    double s,
    int seed,
  ) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [Color(0xFF9CBC74), Color(0xFF8CAE65)],
        ).createShader(bounds),
    );

    final double dir = ((seed & 1) == 0) ? 1.0 : -1.0;

    // Subtle 3-blade meadow grass tufts
    final Paint tuftPaint = Paint()
      ..color = const Color(0xFF6C8F4C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15 * s
      ..strokeCap = StrokeCap.round;

    const List<(double, double)> tufts = [
      (-7.0, -33.0),
      (16.0, -25.0),
      (-31.0, -16.0),
      (3.0, -2.0),
      (27.0, 14.0),
      (-26.0, 22.0),
      (7.0, 33.0),
    ];
    for (final (gx, gy) in tufts) {
      final double x = c.dx + gx * dir * s;
      final double y = c.dy + gy * s;
      canvas.drawLine(Offset(x, y), Offset(x - 2.4 * s, y - 3.6 * s), tuftPaint);
      canvas.drawLine(Offset(x, y), Offset(x, y - 4.3 * s), tuftPaint);
      canvas.drawLine(Offset(x, y), Offset(x + 2.4 * s, y - 3.6 * s), tuftPaint);
    }

    _drawScreenprintSheep(
      canvas: canvas,
      pos: Offset(c.dx - 19.0 * dir * s, c.dy - 9.0 * s),
      s: s * 0.96,
      facing: dir,
    );
    _drawScreenprintSheep(
      canvas: canvas,
      pos: Offset(c.dx + 19.5 * dir * s, c.dy - 7.5 * s),
      s: s * 0.94,
      facing: -dir,
    );
    _drawScreenprintSheep(
      canvas: canvas,
      pos: Offset(c.dx - 9.0 * dir * s, c.dy + 18.0 * s),
      s: s,
      facing: dir,
    );
  }

  static void _drawScreenprintSheep({
    required Canvas canvas,
    required Offset pos,
    required double s,
    required double facing,
  }) {
    final Paint shadowPaint = Paint()
      ..color = const Color(0xFF71934E).withValues(alpha: 0.55);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(pos.dx, pos.dy + 6.4 * s),
        width: 14.5 * s,
        height: 3.2 * s,
      ),
      shadowPaint,
    );

    final Paint darkPaint = Paint()
      ..color = const Color(0xFF3A3532)
      ..strokeWidth = 1.35 * s
      ..strokeCap = StrokeCap.round;

    for (final lx in [-4.5, -2.2, 2.2, 4.4]) {
      canvas.drawLine(
        Offset(pos.dx + lx * s, pos.dy + 2.0 * s),
        Offset(pos.dx + lx * s, pos.dy + 6.0 * s),
        darkPaint,
      );
    }

    // Lower warm wool belly shade + upper cream wool cloud
    final Paint woolShade = Paint()..color = const Color(0xFFE1DAC4);
    final Paint woolMain = Paint()..color = const Color(0xFFF8F5E7);
    const List<(double, double, double)> puffs = [
      (-4.4, 0.2, 3.6),
      (-1.2, -1.2, 4.3),
      (2.4, -1.0, 4.1),
      (4.8, 0.3, 3.4),
      (0.4, 1.1, 3.9),
    ];
    for (final (px, py, pr) in puffs) {
      canvas.drawCircle(
        Offset(pos.dx + px * facing * s, pos.dy + (py + 0.9) * s),
        pr * s,
        woolShade,
      );
    }
    for (final (px, py, pr) in puffs) {
      canvas.drawCircle(
        Offset(pos.dx + px * facing * s, pos.dy + py * s),
        pr * s,
        woolMain,
      );
    }

    // Crisp dark sheep head & ear
    final Offset headCenter =
        Offset(pos.dx + 7.2 * facing * s, pos.dy - 0.8 * s);
    canvas.save();
    canvas.translate(headCenter.dx, headCenter.dy);
    canvas.rotate(facing * 0.28);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 4.8 * s, height: 3.7 * s),
      Paint()..color = const Color(0xFF3A3532),
    );
    canvas.restore();

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(pos.dx + 5.3 * facing * s, pos.dy - 2.4 * s),
        width: 3.0 * s,
        height: 1.5 * s,
      ),
      Paint()..color = const Color(0xFF3A3532),
    );
  }

  static void _paintWheatScene(Canvas canvas, Offset c, Rect bounds, double s) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFFE9C058), Color(0xFFDDB043)],
        ).createShader(bounds),
    );

    // Subtle warm sun glow near upper apex
    canvas.drawCircle(
      Offset(c.dx, c.dy - 28 * s),
      26 * s,
      Paint()..color = const Color(0xFFF4D173).withValues(alpha: 0.25),
    );

    const List<(double, double)> stalks = [
      (-28.0, -7.0),
      (-14.0, -20.0),
      (0.0, -28.0),
      (14.0, -19.0),
      (28.0, -6.0),
    ];

    final Paint stemPaint = Paint()
      ..color = const Color(0xFFB3821E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * s
      ..strokeCap = StrokeCap.round;
    final Paint awnPaint = Paint()
      ..color = const Color(0xFFB58420)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85 * s
      ..strokeCap = StrokeCap.round;
    final Paint leafPaint = Paint()
      ..color = const Color(0xFFBF8D25)
      ..style = PaintingStyle.fill;
    final Paint kernelFill = Paint()..color = const Color(0xFFC69327);
    final Paint kernelHighlight = Paint()..color = const Color(0xFFF2CC68);
    final Paint kernelStroke = Paint()
      ..color = const Color(0xFFA37215)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75 * s;

    for (final (dx, earTopDy) in stalks) {
      final double sx = c.dx + dx * s;
      final double topY = c.dy + earTopDy * s;
      final double botY = c.dy + 60.0 * s;

      // Stem rising from bottom border
      canvas.drawLine(Offset(sx, botY), Offset(sx, topY + 3.0 * s), stemPaint);

      // Pair of graceful basal leaves
      final double leafBaseY = topY + 38.0 * s;
      for (final side in [-1.0, 1.0]) {
        final Path leaf = Path()
          ..moveTo(sx, leafBaseY)
          ..quadraticBezierTo(
            sx + side * 6.5 * s,
            leafBaseY - 7.0 * s,
            sx + side * 5.8 * s,
            leafBaseY - 14.5 * s,
          )
          ..quadraticBezierTo(
            sx + side * 2.2 * s,
            leafBaseY - 7.5 * s,
            sx,
            leafBaseY - 3.0 * s,
          )
          ..close();
        canvas.drawPath(leaf, leafPaint);
      }

      // Awns (fine whiskers at ear tip)
      canvas.drawLine(
        Offset(sx, topY - 1.5 * s),
        Offset(sx, topY - 7.5 * s),
        awnPaint,
      );
      canvas.drawLine(
        Offset(sx - 2.0 * s, topY + 1.0 * s),
        Offset(sx - 4.8 * s, topY - 5.5 * s),
        awnPaint,
      );
      canvas.drawLine(
        Offset(sx + 2.0 * s, topY + 1.0 * s),
        Offset(sx + 4.8 * s, topY - 5.5 * s),
        awnPaint,
      );

      // Chevron pairs of grain kernels
      for (int k = 0; k < 5; k++) {
        final double ky = topY + (4.5 + k * 5.2) * s;
        for (final side in [-1.0, 1.0]) {
          canvas.save();
          canvas.translate(sx + side * 2.7 * s, ky);
          canvas.rotate(side * 0.56);
          final Rect kRect =
              Rect.fromCenter(center: Offset.zero, width: 3.3 * s, height: 6.2 * s);
          canvas.drawOval(kRect, kernelFill);
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(-0.3 * side * s, -0.4 * s),
              width: 1.7 * s,
              height: 3.8 * s,
            ),
            kernelHighlight,
          );
          canvas.drawOval(kRect, kernelStroke);
          canvas.restore();
        }
      }

      // Apex kernel
      final Rect tipRect = Rect.fromCenter(
        center: Offset(sx, topY + 0.5 * s),
        width: 3.1 * s,
        height: 5.8 * s,
      );
      canvas.drawOval(tipRect, kernelFill);
      canvas.drawOval(tipRect, kernelStroke);
    }
  }

  static void _paintBrickScene(
    Canvas canvas,
    Offset c,
    Rect bounds,
    double s,
    int seed,
  ) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFFE79A78), Color(0xFFDC825E)],
        ).createShader(bounds),
    );

    final double dir = ((seed & 2) == 0) ? 1.0 : -1.0;
    Offset pt(double x, double y) => Offset(c.dx + x * dir * s, c.dy + y * s);

    final Paint mesaTop = Paint()..color = const Color(0xFFD97D5A);
    final Paint cliffMain = Paint()..color = const Color(0xFFBA5435);
    final Paint cliffShadow = Paint()..color = const Color(0xFF9C3E23);
    final Paint crackStroke = Paint()
      ..color = const Color(0xFF7B2E17)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Left stepped red-rock canyon mesa
    final Path leftPlateau = Path()
      ..moveTo(pt(-62, -26).dx, pt(-62, -26).dy)
      ..lineTo(pt(-18, -32).dx, pt(-18, -32).dy)
      ..lineTo(pt(-5, -23).dx, pt(-5, -23).dy)
      ..lineTo(pt(-14, -13).dx, pt(-14, -13).dy)
      ..lineTo(pt(-8, -4).dx, pt(-8, -4).dy)
      ..lineTo(pt(-28, 4).dx, pt(-28, 4).dy)
      ..lineTo(pt(-62, 10).dx, pt(-62, 10).dy)
      ..close();
    canvas.drawPath(leftPlateau, mesaTop);

    final Path leftCliff = Path()
      ..moveTo(pt(-5, -23).dx, pt(-5, -23).dy)
      ..lineTo(pt(-5, -8).dx, pt(-5, -8).dy)
      ..lineTo(pt(-8, -4).dx, pt(-8, -4).dy)
      ..lineTo(pt(-8, 12).dx, pt(-8, 12).dy)
      ..lineTo(pt(-26, 20).dx, pt(-26, 20).dy)
      ..lineTo(pt(-62, 24).dx, pt(-62, 24).dy)
      ..lineTo(pt(-62, 10).dx, pt(-62, 10).dy)
      ..lineTo(pt(-28, 4).dx, pt(-28, 4).dy)
      ..lineTo(pt(-8, -4).dx, pt(-8, -4).dy)
      ..lineTo(pt(-14, -13).dx, pt(-14, -13).dy)
      ..close();
    canvas.drawPath(leftCliff, cliffMain);

    final Path leftRecess = Path()
      ..moveTo(pt(-14, -13).dx, pt(-14, -13).dy)
      ..lineTo(pt(-5, -23).dx, pt(-5, -23).dy)
      ..lineTo(pt(-5, -8).dx, pt(-5, -8).dy)
      ..lineTo(pt(-14, -2).dx, pt(-14, -2).dy)
      ..close();
    canvas.drawPath(leftRecess, cliffShadow);

    final Path leftRim = Path()
      ..moveTo(pt(-56, 9).dx, pt(-56, 9).dy)
      ..lineTo(pt(-28, 4).dx, pt(-28, 4).dy)
      ..lineTo(pt(-8, -4).dx, pt(-8, -4).dy)
      ..lineTo(pt(-14, -13).dx, pt(-14, -13).dy)
      ..lineTo(pt(-5, -23).dx, pt(-5, -23).dy);
    canvas.drawPath(leftRim, crackStroke);
    canvas.drawLine(pt(-28, 4), pt(-27, 19), crackStroke);
    canvas.drawLine(pt(-18, 0), pt(-18, 15), crackStroke);
    canvas.drawLine(pt(-39, 7), pt(-39, 21), crackStroke);

    // 2. Right stepped canyon bluff (framing the diagonal valley pass)
    final Path rightPlateau = Path()
      ..moveTo(pt(62, -6).dx, pt(62, -6).dy)
      ..lineTo(pt(24, -8).dx, pt(24, -8).dy)
      ..lineTo(pt(13, 2).dx, pt(13, 2).dy)
      ..lineTo(pt(19, 10).dx, pt(19, 10).dy)
      ..lineTo(pt(8, 18).dx, pt(8, 18).dy)
      ..lineTo(pt(62, 26).dx, pt(62, 26).dy)
      ..close();
    canvas.drawPath(rightPlateau, mesaTop);

    final Path rightCliff = Path()
      ..moveTo(pt(13, 2).dx, pt(13, 2).dy)
      ..lineTo(pt(13, 14).dx, pt(13, 14).dy)
      ..lineTo(pt(8, 18).dx, pt(8, 18).dy)
      ..lineTo(pt(8, 33).dx, pt(8, 33).dy)
      ..lineTo(pt(26, 38).dx, pt(26, 38).dy)
      ..lineTo(pt(62, 38).dx, pt(62, 38).dy)
      ..lineTo(pt(62, 26).dx, pt(62, 26).dy)
      ..lineTo(pt(8, 18).dx, pt(8, 18).dy)
      ..lineTo(pt(19, 10).dx, pt(19, 10).dy)
      ..close();
    canvas.drawPath(rightCliff, cliffMain);

    final Path rightRecess = Path()
      ..moveTo(pt(8, 18).dx, pt(8, 18).dy)
      ..lineTo(pt(22, 20).dx, pt(22, 20).dy)
      ..lineTo(pt(22, 36).dx, pt(22, 36).dy)
      ..lineTo(pt(8, 33).dx, pt(8, 33).dy)
      ..close();
    canvas.drawPath(rightRecess, cliffShadow);

    final Path rightRim = Path()
      ..moveTo(pt(56, 25).dx, pt(56, 25).dy)
      ..lineTo(pt(8, 18).dx, pt(8, 18).dy)
      ..lineTo(pt(19, 10).dx, pt(19, 10).dy)
      ..lineTo(pt(13, 2).dx, pt(13, 2).dy)
      ..lineTo(pt(24, -8).dx, pt(24, -8).dy);
    canvas.drawPath(rightRim, crackStroke);
    canvas.drawLine(pt(22, 20), pt(22, 36), crackStroke);
    canvas.drawLine(pt(34, 22), pt(34, 37), crackStroke);

    // 3. Small scattered terracotta canyon boulders
    for (final (bx, by, bs) in [(-9.0, 29.0, 1.0), (5.0, -14.0, 0.72)]) {
      final Offset bc = pt(bx, by);
      final double rS = s * bs;
      final Path rock = Path()
        ..moveTo(bc.dx - 5.5 * rS, bc.dy + 2.5 * rS)
        ..lineTo(bc.dx - 2.5 * rS, bc.dy - 2.6 * rS)
        ..lineTo(bc.dx + 3.2 * rS, bc.dy - 2.0 * rS)
        ..lineTo(bc.dx + 5.6 * rS, bc.dy + 2.5 * rS)
        ..close();
      canvas.drawPath(rock, cliffShadow);
      canvas.drawPath(rock, crackStroke);
    }
  }

  static void _paintOreScene(Canvas canvas, Offset c, Rect bounds, double s) {
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0xFF849AAA), Color(0xFF73899B)],
        ).createShader(bounds),
    );

    void drawFacetedPeak({
      required Offset apex,
      required double leftBaseX,
      required double rightBaseX,
      required double baseY,
      required double snowDrop,
      required Color leftRock,
      required Color rightRock,
    }) {
      final double ridgeMidX = apex.dx - 1.8 * s;
      final double ridgeMidY = apex.dy + snowDrop * 1.15;

      final Path leftFace = Path()
        ..moveTo(apex.dx, apex.dy)
        ..lineTo(leftBaseX, baseY)
        ..lineTo(apex.dx + 1.5 * s, baseY)
        ..lineTo(ridgeMidX, ridgeMidY)
        ..close();
      final Path rightFace = Path()
        ..moveTo(apex.dx, apex.dy)
        ..lineTo(ridgeMidX, ridgeMidY)
        ..lineTo(apex.dx + 1.5 * s, baseY)
        ..lineTo(rightBaseX, baseY)
        ..close();
      canvas.drawPath(leftFace, Paint()..color = leftRock);
      canvas.drawPath(rightFace, Paint()..color = rightRock);

      // Jagged two-tone snow cap
      final double t = snowDrop / (baseY - apex.dy);
      final double snowLeftX = apex.dx + (leftBaseX - apex.dx) * t;
      final double snowRightX = apex.dx + (rightBaseX - apex.dx) * t;
      final double snowY = apex.dy + snowDrop;

      final Path snowLeft = Path()
        ..moveTo(apex.dx, apex.dy)
        ..lineTo(snowLeftX, snowY)
        ..lineTo(
          (snowLeftX + ridgeMidX) * 0.5,
          snowY - snowDrop * 0.24,
        )
        ..lineTo(ridgeMidX, snowY + snowDrop * 0.14)
        ..close();
      final Path snowRight = Path()
        ..moveTo(apex.dx, apex.dy)
        ..lineTo(ridgeMidX, snowY + snowDrop * 0.14)
        ..lineTo(
          (ridgeMidX + snowRightX) * 0.5,
          snowY - snowDrop * 0.20,
        )
        ..lineTo(snowRightX, snowY + snowDrop * 0.04)
        ..close();

      canvas.drawPath(snowLeft, Paint()..color = const Color(0xFFF6F4EC));
      canvas.drawPath(snowRight, Paint()..color = const Color(0xFFD3DDE4));
    }

    final double baseY = c.dy + 62.0 * s;

    // Left & right shoulder peaks
    drawFacetedPeak(
      apex: Offset(c.dx - 25.0 * s, c.dy - 6.0 * s),
      leftBaseX: c.dx - 64.0 * s,
      rightBaseX: c.dx + 8.0 * s,
      baseY: baseY,
      snowDrop: 12.5 * s,
      leftRock: const Color(0xFF8EA3B3),
      rightRock: const Color(0xFF5F7587),
    );
    drawFacetedPeak(
      apex: Offset(c.dx + 25.0 * s, c.dy - 4.0 * s),
      leftBaseX: c.dx - 6.0 * s,
      rightBaseX: c.dx + 64.0 * s,
      baseY: baseY,
      snowDrop: 12.0 * s,
      leftRock: const Color(0xFF899EAF),
      rightRock: const Color(0xFF596E80),
    );

    // Tall central alpine peak
    drawFacetedPeak(
      apex: Offset(c.dx + 0.5 * s, c.dy - 33.0 * s),
      leftBaseX: c.dx - 46.0 * s,
      rightBaseX: c.dx + 48.0 * s,
      baseY: baseY,
      snowDrop: 19.5 * s,
      leftRock: const Color(0xFF7E94A5),
      rightRock: const Color(0xFF566C7E),
    );

    // Signature Variation B lower foreground snow-capped peak
    drawFacetedPeak(
      apex: Offset(c.dx - 1.5 * s, c.dy + 3.0 * s),
      leftBaseX: c.dx - 35.0 * s,
      rightBaseX: c.dx + 33.0 * s,
      baseY: baseY + 4.0 * s,
      snowDrop: 13.5 * s,
      leftRock: const Color(0xFF748A9C),
      rightRock: const Color(0xFF4E6375),
    );
  }

  static void _paintDesertScene(
    Canvas canvas,
    Offset c,
    Rect bounds,
    double s,
    int seed,
  ) {
    canvas.drawRect(bounds, Paint()..color = const Color(0xFFEBD5AB));

    final double dir = ((seed & 1) == 0) ? 1.0 : -1.0;
    Offset pt(double x, double y) => Offset(c.dx + x * dir * s, c.dy + y * s);

    // 1. Distant upper dune swell
    final Path upperDune = Path()
      ..moveTo(pt(-62, -16).dx, pt(-62, -16).dy)
      ..quadraticBezierTo(
        pt(-12, -31).dx,
        pt(-12, -31).dy,
        pt(26, -18).dx,
        pt(26, -18).dy,
      )
      ..quadraticBezierTo(
        pt(46, -12).dx,
        pt(46, -12).dy,
        pt(62, -20).dx,
        pt(62, -20).dy,
      )
      ..lineTo(pt(62, 62).dx, pt(62, 62).dy)
      ..lineTo(pt(-62, 62).dx, pt(-62, 62).dy)
      ..close();
    canvas.drawPath(upperDune, Paint()..color = const Color(0xFFE3C48E));

    // Upper dune shaded pocket
    final Path upperShadow = Path()
      ..moveTo(pt(-12, -27).dx, pt(-12, -27).dy)
      ..quadraticBezierTo(
        pt(12, -25).dx,
        pt(12, -25).dy,
        pt(26, -18).dx,
        pt(26, -18).dy,
      )
      ..quadraticBezierTo(
        pt(6, -10).dx,
        pt(6, -10).dy,
        pt(-16, -16).dx,
        pt(-16, -16).dy,
      )
      ..close();
    canvas.drawPath(upperShadow, Paint()..color = const Color(0xFFD2AC70));

    // 2. Sweeping S-curved middle sand dune
    final Path midSunlit = Path()
      ..moveTo(pt(-62, -2).dx, pt(-62, -2).dy)
      ..quadraticBezierTo(
        pt(-22, -18).dx,
        pt(-22, -18).dy,
        pt(8, -8).dx,
        pt(8, -8).dy,
      )
      ..quadraticBezierTo(
        pt(34, 0).dx,
        pt(34, 0).dy,
        pt(62, -8).dx,
        pt(62, -8).dy,
      )
      ..lineTo(pt(62, 62).dx, pt(62, 62).dy)
      ..lineTo(pt(-62, 62).dx, pt(-62, 62).dy)
      ..close();
    canvas.drawPath(midSunlit, Paint()..color = const Color(0xFFE7CA96));

    final Path midShade = Path()
      ..moveTo(pt(-16, -14).dx, pt(-16, -14).dy)
      ..cubicTo(
        pt(18, -10).dx,
        pt(18, -10).dy,
        pt(22, 4).dx,
        pt(22, 4).dy,
        pt(-8, 12).dx,
        pt(-8, 12).dy,
      )
      ..lineTo(pt(62, 30).dx, pt(62, 30).dy)
      ..lineTo(pt(62, -8).dx, pt(62, -8).dy)
      ..quadraticBezierTo(
        pt(24, -4).dx,
        pt(24, -4).dy,
        pt(-16, -14).dx,
        pt(-16, -14).dy,
      )
      ..close();
    canvas.drawPath(midShade, Paint()..color = const Color(0xFFCEA568));

    // 3. Foreground sculpted dune ridge
    final Path foreSunlit = Path()
      ..moveTo(pt(-62, 20).dx, pt(-62, 20).dy)
      ..quadraticBezierTo(
        pt(-18, 3).dx,
        pt(-18, 3).dy,
        pt(16, 16).dx,
        pt(16, 16).dy,
      )
      ..quadraticBezierTo(
        pt(42, 26).dx,
        pt(42, 26).dy,
        pt(62, 18).dx,
        pt(62, 18).dy,
      )
      ..lineTo(pt(62, 62).dx, pt(62, 62).dy)
      ..lineTo(pt(-62, 62).dx, pt(-62, 62).dy)
      ..close();
    canvas.drawPath(foreSunlit, Paint()..color = const Color(0xFFE4C38B));

    final Path foreShade = Path()
      ..moveTo(pt(-12, 6).dx, pt(-12, 6).dy)
      ..quadraticBezierTo(
        pt(12, 10).dx,
        pt(12, 10).dy,
        pt(62, 20).dx,
        pt(62, 20).dy,
      )
      ..lineTo(pt(62, 62).dx, pt(62, 62).dy)
      ..lineTo(pt(2, 62).dx, pt(2, 62).dy)
      ..quadraticBezierTo(
        pt(10, 26).dx,
        pt(10, 26).dy,
        pt(-12, 6).dx,
        pt(-12, 6).dy,
      )
      ..close();
    canvas.drawPath(foreShade, Paint()..color = const Color(0xFFC89D5F));
  }
}
