import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import 'hex_tile_sprites.dart';
import 'world_layout.dart';

class CatanWorldPainter extends CustomPainter {
  final WorldLayout layout;
  final ScrollController scrollController;
  final HexSpriteCache? spriteCache;
  final int spriteGeneration;

  CatanWorldPainter({
    required this.layout,
    required this.scrollController,
    required this.spriteCache,
    required this.spriteGeneration,
  }) : super(repaint: scrollController);

  static const Color _boardMatCream = Color(0xFFF6EFE1);
  static final Paint _bgPaint = Paint()..color = _boardMatCream;
  static final Paint _blitPaint = Paint()..filterQuality = FilterQuality.low;

  static final Paint _connectorLinePaint = Paint()
    ..color = AppColors.primaryBrick.withValues(alpha: 0.72)
    ..strokeWidth = 2.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  static final Paint _connectorAnchorPaint = Paint()
    ..color = AppColors.primaryBrick;

  static final Paint _roadShadowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = Colors.black.withValues(alpha: 0.16);
  static final Paint _roadOutlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 9.0
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFF5D2E14);
  static final Paint _roadFillPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFFD96932);
  static final Paint _roadHighlightPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFFF6CFA0).withValues(alpha: 0.85);
  static final Paint _jointOuterPaint = Paint()..color = const Color(0xFF5D2E14);
  static final Paint _jointInnerPaint = Paint()..color = const Color(0xFFF4D59E);

  static const List<HexTerrain> _terrainBag = [
    HexTerrain.wood,
    HexTerrain.sheep,
    HexTerrain.wheat,
    HexTerrain.brick,
    HexTerrain.ore,
    HexTerrain.desert,
    HexTerrain.sheep,
    HexTerrain.wood,
    HexTerrain.wheat,
    HexTerrain.brick,
    HexTerrain.ore,
    HexTerrain.sheep,
    HexTerrain.wheat,
    HexTerrain.wood,
    HexTerrain.desert,
    HexTerrain.brick,
    HexTerrain.ore,
    HexTerrain.wheat,
    HexTerrain.wood,
    HexTerrain.sheep,
  ];

  int _cellHash(int col, int row) =>
      ((col * 73856093) ^ (row * 19349663) ^ 0x5bd1e995) & 0x7fffffff;

  HexTerrain _terrainForCell(HexCell cell) {
    final int col = cell.col;
    final int row = cell.row;
    final int h = _cellHash(col, row);
    final int idx =
        ((col + 29) * 7 + (row + 31) * 11 + ((h >> 4) % 5)) % _terrainBag.length;
    return _terrainBag[idx.abs()];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double scrollY =
        (scrollController.hasClients && scrollController.positions.length == 1)
            ? scrollController.offset
            : 0.0;

    canvas.drawRect(Offset.zero & size, _bgPaint);

    canvas.save();
    canvas.translate(0.0, -scrollY);
    _paintVisibleHexTiles(canvas, size, scrollY);
    _paintVisibleConnectors(canvas, size.height, scrollY);
    _paintVisibleRoads(canvas, size.height, scrollY);
    canvas.restore();
  }

  void _paintVisibleHexTiles(Canvas canvas, Size size, double scrollY) {
    final cache = spriteCache;
    if (cache == null) return;

    const double r = WorldLayout.hexRadius;
    final double w = WorldLayout.hexWidth;
    const double rowH = WorldLayout.rowHeight;
    final double originX = layout.gridOriginX;
    final double spriteW = HexSpriteCache.logicalWidth;
    final double spriteH = HexSpriteCache.logicalHeight;

    // Cull strictly to visible rows (+ 1 row buffer on top and bottom).
    final int minRow = ((scrollY - r) / rowH).floor() - 1;
    final int maxRow = ((scrollY + size.height + r) / rowH).ceil() + 1;
    final int halfCols = ((size.width / 2.0) / w).ceil() + 2;

    for (int row = minRow; row <= maxRow; row++) {
      final double parityOffset = ((row & 1) == 1) ? w / 2.0 : 0.0;
      final double cy = r + row * rowH;

      for (int col = -halfCols; col <= halfCols; col++) {
        final double cx = originX + col * w + parityOffset;
        if (cx < -w || cx > size.width + w) continue;

        final cell = HexCell(col, row);
        final int seed = _cellHash(col, row);
        final HexTerrain terrain = _terrainForCell(cell);
        final HexSpriteKey spriteKey = HexSpriteCache.keyFor(terrain, seed);

        _drawSprite(canvas, cache, spriteKey, cx, cy, spriteW, spriteH);
        if (layout.occupiedRoundHexes.contains(cell)) {
          _drawSprite(
            canvas,
            cache,
            HexSpriteKey.roundOverlay,
            cx,
            cy,
            spriteW,
            spriteH,
          );
        }
      }
    }
  }

  void _drawSprite(
    Canvas canvas,
    HexSpriteCache cache,
    HexSpriteKey key,
    double cx,
    double cy,
    double spriteW,
    double spriteH,
  ) {
    final ui.Image? image = cache.images[key];
    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(center: Offset(cx, cy), width: spriteW, height: spriteH),
        _blitPaint,
      );
      return;
    }
    final ui.Picture? picture = cache.pictures[key];
    if (picture != null) {
      canvas.save();
      canvas.translate(cx - spriteW / 2.0, cy - spriteH / 2.0);
      canvas.drawPicture(picture);
      canvas.restore();
    }
  }

  void _paintVisibleConnectors(
    Canvas canvas,
    double viewportHeight,
    double scrollY,
  ) {
    final double viewTop = scrollY - 12.0;
    final double viewBottom = scrollY + viewportHeight + 12.0;
    for (final c in layout.cachedConnectors) {
      if (c.maxY < viewTop || c.minY > viewBottom) continue;
      canvas.drawPath(c.dashedPath, _connectorLinePaint);
      canvas.drawCircle(c.anchor, 3.2, _connectorAnchorPaint);
    }
  }

  void _paintVisibleRoads(
    Canvas canvas,
    double viewportHeight,
    double scrollY,
  ) {
    final double viewTop = scrollY - 16.0;
    final double viewBottom = scrollY + viewportHeight + 16.0;
    for (final seg in layout.cachedRoads) {
      if (seg.maxY < viewTop || seg.minY > viewBottom) continue;
      canvas.drawPath(seg.shadowPath, _roadShadowPaint);
      canvas.drawPath(seg.path, _roadOutlinePaint);
      canvas.drawPath(seg.path, _roadFillPaint);
      canvas.drawPath(seg.path, _roadHighlightPaint);
      for (final v in seg.joints) {
        canvas.drawCircle(v, 4.2, _jointOuterPaint);
        canvas.drawCircle(v, 2.2, _jointInnerPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CatanWorldPainter oldDelegate) {
    return oldDelegate.layout.signature != layout.signature ||
        oldDelegate.layout.width != layout.width ||
        oldDelegate.layout.totalHeight != layout.totalHeight ||
        oldDelegate.spriteCache != spriteCache ||
        oldDelegate.spriteGeneration != spriteGeneration ||
        oldDelegate.scrollController != scrollController;
  }
}
