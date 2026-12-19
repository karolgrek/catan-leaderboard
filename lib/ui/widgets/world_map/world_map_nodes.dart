import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../constants/app_strings.dart';
import '../../../models/session_model.dart';
import '../../../utils/date_formatters.dart';
import '../../../utils/leaderboard_calculator.dart';

const List<Color> catanPawnColors = [
  Color(0xFFD63826), // Catan Red
  Color(0xFF2874C5), // Catan Blue
  Color(0xFFF3EFE6), // Catan White/Cream
  Color(0xFFE68A1E), // Catan Orange
  Color(0xFF3E8E41), // Catan Green
  Color(0xFF7B4B2A), // Catan Brown
  Color(0xFF7D4EA3), // Catan Purple
];

class CompassBadge extends StatelessWidget {
  const CompassBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.chitBorder),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.explore_outlined,
              size: 14,
              color: AppColors.primaryBrick,
            ),
            SizedBox(width: 4),
            Text(
              'Catan Trail',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SessionSignpost extends StatelessWidget {
  final SessionModel session;
  final VoidCallback onTap;

  const SessionSignpost({
    super.key,
    required this.session,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: session.isActive
                ? Colors.green.shade50
                : AppColors.surfaceWhite.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: session.isActive
                  ? AppColors.activeGreen
                  : AppColors.chitBorder,
              width: session.isActive ? 1.5 : 1.2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1C000000),
                offset: Offset(0, 1.5),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                session.isActive
                    ? Icons.play_circle_fill
                    : Icons.calendar_today,
                size: 12,
                color: session.isActive
                    ? AppColors.activeGreen
                    : AppColors.primaryBrick,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  DateFormatter.toReadableDate(session.date),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MilestoneCalloutBadge extends StatelessWidget {
  final RoundMilestone milestone;

  const MilestoneCalloutBadge({super.key, required this.milestone});

  IconData _icon() {
    switch (milestone.kind) {
      case MilestoneKind.firstGameEver:
        return Icons.flag_outlined;
      case MilestoneKind.leftBehind:
        return Icons.person_off_outlined;
      case MilestoneKind.firstWin:
        return Icons.auto_awesome;
      case MilestoneKind.reclaimedThrone:
        return Icons.workspace_premium;
      case MilestoneKind.dethroned:
        return Icons.military_tech;
      case MilestoneKind.winStreak:
        return Icons.local_fire_department;
      case MilestoneKind.comeback:
        return Icons.bolt;
      case MilestoneKind.epicTable:
        return Icons.groups;
    }
  }

  Color _accent() {
    switch (milestone.kind) {
      case MilestoneKind.firstGameEver:
        return const Color(0xFF7B4B2A);
      case MilestoneKind.leftBehind:
        return AppColors.textSecondary.withValues(alpha: 0.78);
      case MilestoneKind.firstWin:
        return Colors.teal.shade700;
      case MilestoneKind.reclaimedThrone:
        return Colors.amber.shade800;
      case MilestoneKind.dethroned:
        return Colors.purple.shade700;
      case MilestoneKind.winStreak:
        return AppColors.primaryBrick;
      case MilestoneKind.comeback:
        return Colors.deepOrange.shade700;
      case MilestoneKind.epicTable:
        return AppColors.forestPine;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isSubtle = milestone.kind == MilestoneKind.leftBehind;
    final accent = _accent();
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isSubtle ? 6 : 7,
          vertical: isSubtle ? 3.5 : 5,
        ),
        decoration: BoxDecoration(
          color: isSubtle
              ? AppColors.surfaceWhite.withValues(alpha: 0.62)
              : AppColors.leaderCardSurface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(isSubtle ? 9 : 11),
          border: Border.all(
            color: isSubtle
                ? AppColors.chitBorder.withValues(alpha: 0.52)
                : accent.withValues(alpha: 0.65),
            width: isSubtle ? 0.9 : 1.2,
          ),
          boxShadow: isSubtle
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x18000000),
                    offset: Offset(0, 1.5),
                  ),
                ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                milestone.text,
                textAlign: TextAlign.right,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isSubtle ? 8.5 : 9.5,
                  height: 1.15,
                  fontWeight: isSubtle ? FontWeight.w500 : FontWeight.bold,
                  color: accent,
                ),
              ),
            ),
            SizedBox(width: isSubtle ? 4 : 5),
            Icon(_icon(), size: isSubtle ? 10.5 : 12, color: accent),
          ],
        ),
      ),
    );
  }
}

class CatanTableNode extends StatelessWidget {
  final SessionModel session;
  final RoundModel? round;
  final int roundIndex;
  final String? winnerName;
  final int playerCount;
  final int winnerIndex;
  final VoidCallback onTap;

  const CatanTableNode({
    super.key,
    required this.session,
    required this.round,
    required this.roundIndex,
    required this.winnerName,
    required this.playerCount,
    required this.winnerIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isActive =
        (round?.isActive ?? false) || (round == null && session.isActive);
    final String? winnerPhotoUrl = round?.winnerPhotoUrl;
    final bool hasWinnerPhoto = winnerPhotoUrl != null;
    final bool hasOtherPhotos = round != null &&
        (round!.boardPhotoUrl != null || round!.partyPhotoUrl != null);

    final double tableSize = hasWinnerPhoto ? 56.0 : 64.0;

    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Crown + winner name at top
            if (winnerName != null)
              Container(
                constraints: const BoxConstraints(maxWidth: 88),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: AppColors.leaderCardSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.rankGold,
                    width: 1.3,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1E000000),
                      offset: Offset(0, 1.5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.workspace_premium,
                      size: 12,
                      color: Colors.amber.shade700,
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        winnerName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (isActive)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.activeGreen, width: 1.2),
                ),
                child: const Text(
                  AppStrings.activeGameLabel,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: AppColors.activeGreen,
                  ),
                ),
              ),

            // 2. Large rounded Winner portrait (may overlap onto edge/road above/below cleanly)
            if (hasWinnerPhoto) ...[
              const SizedBox(height: 3),
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: AppColors.chitBackground,
                  border: Border.all(color: AppColors.rankGold, width: 2.2),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x30000000),
                      blurRadius: 3,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11.5),
                  child: Image.network(
                    winnerPhotoUrl,
                    fit: BoxFit.cover,
                    cacheWidth: (54 * MediaQuery.devicePixelRatioOf(context))
                        .round()
                        .clamp(108, 180),
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.person,
                      size: 24,
                      color: AppColors.primaryBrick,
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 3),
            // 3. Mini Catan Board Table + Player Pawns
            SizedBox(
              width: tableSize,
              height: tableSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      size: Size(tableSize, tableSize),
                      painter: CatanTablePainter(
                        playerCount: playerCount,
                        winnerIndex: winnerIndex,
                        isActive: isActive,
                        compact: hasWinnerPhoto,
                      ),
                    ),
                  ),
                  if (hasOtherPhotos)
                    Positioned(
                      right: 2,
                      bottom: 2,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBrick,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1),
                        ),
                        child: const Icon(
                          Icons.photo_camera,
                          size: 8.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CatanTablePainter extends CustomPainter {
  final int playerCount;
  final int winnerIndex;
  final bool isActive;
  final bool compact;

  const CatanTablePainter({
    required this.playerCount,
    required this.winnerIndex,
    required this.isActive,
    this.compact = false,
  });

  static final List<Offset> _unitHexPoints = List<Offset>.generate(6, (i) {
    final double a = (math.pi / 3) * i - (math.pi / 6);
    return Offset(math.cos(a), math.sin(a));
  }, growable: false);

  static final List<Offset> _miniRingDirs = List<Offset>.generate(6, (i) {
    final double a = (math.pi / 3) * i;
    return Offset(math.cos(a), math.sin(a));
  }, growable: false);

  static final Paint _activeHaloPaint = Paint()
    ..color = AppColors.activeGreen.withValues(alpha: 0.25);
  static final Paint _tableShadowPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.16);
  static final Paint _boardWoodPaint = Paint()
    ..color = const Color(0xFF704224);
  static final Paint _borderActivePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = AppColors.activeGreen;
  static final Paint _borderWoodPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = const Color(0xFFE5C48D);
  static final Paint _seaPaint = Paint()..color = const Color(0xFF4F92B3);
  static final List<Paint> _miniHexPaints = [
    Paint()..color = AppColors.wheatGold,
    Paint()..color = AppColors.forestPine,
    Paint()..color = AppColors.sheepGreen,
    Paint()..color = AppColors.wheatGold,
    Paint()..color = AppColors.primaryBrick,
    Paint()..color = AppColors.oreSlate,
    Paint()..color = AppColors.terracottaClay,
  ];
  static final Paint _winnerHaloPaint = Paint()
    ..color = AppColors.rankGold.withValues(alpha: 0.45);
  static final Paint _pawnShadowPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.24);
  static final Paint _winnerStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.85
    ..color = AppColors.rankGold;
  static final Paint _pawnStrokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.85
    ..color = Colors.black87;
  static final List<Paint> _pawnFillPaints = catanPawnColors
      .map((c) => Paint()..color = c)
      .toList(growable: false);

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double tableRadius = compact ? 14.5 : 17.0;

    if (isActive) {
      canvas.drawCircle(center, tableRadius + 5, _activeHaloPaint);
    } else {
      canvas.drawCircle(
        center + const Offset(0, 1.5),
        tableRadius + 1,
        _tableShadowPaint,
      );
    }

    final Path outerHex = _hexPath(center, tableRadius);
    canvas.drawPath(outerHex, _boardWoodPaint);
    canvas.drawPath(
      outerHex,
      isActive ? _borderActivePaint : _borderWoodPaint,
    );

    canvas.drawPath(_hexPath(center, tableRadius - 2.4), _seaPaint);

    final double miniR = compact ? 3.7 : 4.3;
    final double ringDist = miniR * 1.72;
    canvas.drawPath(_hexPath(center, miniR), _miniHexPaints[0]);
    for (int i = 0; i < 6; i++) {
      final dir = _miniRingDirs[i];
      final Offset hc = Offset(
        center.dx + ringDist * dir.dx,
        center.dy + ringDist * dir.dy,
      );
      canvas.drawPath(
        _hexPath(hc, miniR * 0.92),
        _miniHexPaints[(i + 1) % _miniHexPaints.length],
      );
    }

    final int count = playerCount.clamp(0, 7);
    final double pawnRingRadius = tableRadius + (compact ? 6.6 : 7.4);
    final double s = compact ? 0.88 : 1.0;

    for (int i = 0; i < count; i++) {
      final double angle = (2 * math.pi * i / count) - (math.pi / 2);
      final Offset pawnPos = Offset(
        center.dx + pawnRingRadius * math.cos(angle),
        center.dy + pawnRingRadius * math.sin(angle),
      );
      final Paint pawnFill = _pawnFillPaints[i % _pawnFillPaints.length];
      final bool isWinner = i == winnerIndex;
      final Paint pawnStroke = isWinner ? _winnerStrokePaint : _pawnStrokePaint;

      if (isWinner) {
        canvas.drawCircle(pawnPos, 6.5, _winnerHaloPaint);
      }

      canvas.drawCircle(pawnPos + const Offset(0, 1.0), 4.2, _pawnShadowPaint);

      final Path body = Path()
        ..moveTo(pawnPos.dx - 3.8 * s, pawnPos.dy + 4.2 * s)
        ..lineTo(pawnPos.dx + 3.8 * s, pawnPos.dy + 4.2 * s)
        ..lineTo(pawnPos.dx + 2.3 * s, pawnPos.dy - 0.5 * s)
        ..lineTo(pawnPos.dx - 2.3 * s, pawnPos.dy - 0.5 * s)
        ..close();
      canvas.drawPath(body, pawnFill);
      canvas.drawPath(body, pawnStroke);

      final Offset headPos = Offset(pawnPos.dx, pawnPos.dy - 2.3 * s);
      canvas.drawCircle(headPos, 2.3 * s, pawnFill);
      canvas.drawCircle(headPos, 2.3 * s, pawnStroke);
    }
  }

  Path _hexPath(Offset center, double radius) {
    final Path path = Path();
    for (int i = 0; i < 6; i++) {
      final unit = _unitHexPoints[i];
      final double x = center.dx + radius * unit.dx;
      final double y = center.dy + radius * unit.dy;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant CatanTablePainter oldDelegate) {
    return oldDelegate.playerCount != playerCount ||
        oldDelegate.winnerIndex != winnerIndex ||
        oldDelegate.isActive != isActive ||
        oldDelegate.compact != compact;
  }
}
