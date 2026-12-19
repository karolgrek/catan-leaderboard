import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../constants/app_strings.dart';
import '../../models/session_model.dart';
import '../../models/user_model.dart';
import '../../utils/date_formatters.dart';
import '../../utils/leaderboard_calculator.dart';
import '../screens/round_editor_screen.dart';
import '../screens/session_detail_screen.dart';
import 'round_photo_picker.dart';

const List<Color> _catanPawnColors = [
  Color(0xFFD63826), // Catan Red
  Color(0xFF2874C5), // Catan Blue
  Color(0xFFF3EFE6), // Catan White/Cream
  Color(0xFFE68A1E), // Catan Orange
  Color(0xFF3E8E41), // Catan Green
  Color(0xFF7B4B2A), // Catan Brown
  Color(0xFF7D4EA3), // Catan Purple
];

class CatanWorldMap extends StatefulWidget {
  final List<SessionModel> sessions;
  final List<UserModel> members;
  final bool isFullScreen;
  final double bottomInset;
  final VoidCallback? onRequestExpand;

  const CatanWorldMap({
    super.key,
    required this.sessions,
    required this.members,
    this.isFullScreen = false,
    this.bottomInset = 0.0,
    this.onRequestExpand,
  });

  @override
  State<CatanWorldMap> createState() => _CatanWorldMapState();
}

class _CatanWorldMapState extends State<CatanWorldMap> {
  static const double _windowBucketSize = 250.0;
  static const double _windowOverscan = 550.0;

  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<int> _windowBucketNotifier = ValueNotifier<int>(0);
  _HexSpriteCache? _spriteCache;
  int _spriteGeneration = 0;

  int? _dataSignature;
  Map<String, String> _memberNamesByUid = const {};
  Map<String, RoundMilestonesBundle> _milestones = const {};
  _WorldLayout? _cachedLayout;
  double? _cachedLayoutWidth;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _syncDerivedData();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients ||
        _scrollController.positions.length != 1) {
      return;
    }
    final int nextBucket =
        (_scrollController.offset / _windowBucketSize).floor();
    if (nextBucket != _windowBucketNotifier.value) {
      _windowBucketNotifier.value = nextBucket;
    }
  }

  @override
  void didUpdateWidget(covariant CatanWorldMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sessions, widget.sessions) ||
        !identical(oldWidget.members, widget.members)) {
      _syncDerivedData();
    }
  }

  void _syncDerivedData() {
    final int nextSig = _computeDataSignature(widget.sessions, widget.members);
    if (_dataSignature == nextSig) return;
    _dataSignature = nextSig;
    _memberNamesByUid = {
      for (final m in widget.members) m.uid: m.name,
    };
    _milestones = widget.sessions.isEmpty
        ? const {}
        : LeaderboardCalculator.calculateRoundMilestones(
            members: widget.members,
            sessions: widget.sessions,
          );
    _cachedLayout = null;
    _cachedLayoutWidth = null;
  }

  static int _computeDataSignature(
    List<SessionModel> sessions,
    List<UserModel> members,
  ) {
    return Object.hash(
      Object.hashAll(members.map((m) => Object.hash(m.uid, m.name))),
      Object.hashAll(
        sessions.map(
          (s) => Object.hash(
            s.id,
            s.date.millisecondsSinceEpoch,
            s.isActive,
            Object.hashAll(s.selectedPlayers),
            Object.hashAll(
              s.rounds.map(
                (r) => Object.hash(
                  r.id,
                  r.winnerUid,
                  r.isActive,
                  r.notes,
                  r.winnerPhotoUrl,
                  r.boardPhotoUrl,
                  r.partyPhotoUrl,
                  Object.hashAll(r.players),
                  Object.hashAll(r.expansions),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  _WorldLayout _obtainLayout(double viewportWidth) {
    if (_cachedLayout != null &&
        _cachedLayoutWidth != null &&
        (viewportWidth - _cachedLayoutWidth!).abs() <= 0.5) {
      return _cachedLayout!;
    }
    final built = _WorldLayout.build(
      sessions: widget.sessions,
      milestones: _milestones,
      viewportWidth: viewportWidth,
      dataSignature: _dataSignature ?? 0,
    );
    _cachedLayout = built;
    _cachedLayoutWidth = viewportWidth;
    return built;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final double targetDpr =
        MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final double bucketDpr = (targetDpr * 2.0).round() / 2.0;
    if (_spriteCache == null || _spriteCache!.dpr != bucketDpr) {
      _spriteCache = _HexSpriteCacheRegistry.obtain(bucketDpr);
      if (!_spriteCache!.isRasterized) {
        final cache = _spriteCache!;
        cache.ensureRasterized().then((_) {
          if (!mounted || _spriteCache != cache) return;
          setState(() {
            _spriteGeneration++;
          });
        });
      }
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _windowBucketNotifier.dispose();
    super.dispose();
  }

  String _memberName(String uid) =>
      _memberNamesByUid[uid] ?? AppStrings.unknownSettler;

  @override
  Widget build(BuildContext context) {
    if (widget.sessions.isEmpty) {
      return const Center(child: Text(AppStrings.noSessionsRecorded));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double viewportWidth = constraints.maxWidth;
        final double viewportHeight =
            constraints.hasBoundedHeight ? constraints.maxHeight : 900.0;
        final _WorldLayout layout = _obtainLayout(viewportWidth);

        return ClipRect(
          child: Stack(
            children: [
              // Viewport-sized background canvas repaints via scrollController
              // without rebuilding widgets or rasterizing offscreen map rows.
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _CatanWorldPainter(
                        layout: layout,
                        scrollController: _scrollController,
                        spriteCache: _spriteCache,
                        spriteGeneration: _spriteGeneration,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: EdgeInsets.only(
                    bottom: widget.bottomInset + (widget.isFullScreen ? 28 : 84),
                  ),
                  child: SizedBox(
                    width: viewportWidth,
                    height: layout.totalHeight,
                    // Rebuild foreground overlays only when scrolling crosses a
                    // 250px bucket, keeping offscreen nodes out of the widget tree.
                    child: ValueListenableBuilder<int>(
                      valueListenable: _windowBucketNotifier,
                      builder: (context, bucket, _) {
                        final double windowTop =
                            bucket * _windowBucketSize - _windowOverscan;
                        final double windowBottom =
                            (bucket + 1) * _windowBucketSize +
                                viewportHeight +
                                _windowOverscan;
                        final bool showCompass = windowTop <= 80.0;

                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (showCompass)
                              const Positioned(
                                key: ValueKey('compass'),
                                left: 14,
                                top: 10,
                                child: _CompassBadge(),
                              ),
                            // Right-aligned Session Post-Game Callouts (top), Date Signpost (middle), and Pre-Game Callouts (bottom)
                            for (final stop in layout.stops)
                              if (stop.maxY >= windowTop &&
                                  stop.minY <= windowBottom) ...[
                                if (stop.postGameMilestones.isNotEmpty)
                                  Positioned(
                                    key: ValueKey('post_${stop.session.id}'),
                                    left: stop.rightRailLeft,
                                    top: stop.postGameTop,
                                    width: stop.rightRailWidth,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (int m = 0;
                                            m < stop.postGameMilestones.length;
                                            m++) ...[
                                          if (m > 0) const SizedBox(height: 5),
                                          ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: stop.milestoneMaxWidth,
                                            ),
                                            child: _MilestoneCalloutBadge(
                                              milestone:
                                                  stop.postGameMilestones[m],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                Positioned(
                                  key: ValueKey('date_${stop.session.id}'),
                                  left: stop.rightRailLeft,
                                  top: stop.dateTop,
                                  width: stop.rightRailWidth,
                                  child: Align(
                                    alignment: stop.alignDateLeft
                                        ? Alignment.centerLeft
                                        : Alignment.centerRight,
                                    child: _SessionSignpost(
                                      session: stop.session,
                                      onTap: () =>
                                          _openSession(context, stop.session),
                                    ),
                                  ),
                                ),
                                if (stop.preGameMilestones.isNotEmpty)
                                  Positioned(
                                    key: ValueKey('pre_${stop.session.id}'),
                                    left: stop.rightRailLeft,
                                    top: stop.preGameTop,
                                    width: stop.rightRailWidth,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (int m = 0;
                                            m < stop.preGameMilestones.length;
                                            m++) ...[
                                          if (m > 0) const SizedBox(height: 5),
                                          ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: stop.milestoneMaxWidth,
                                            ),
                                            child: _MilestoneCalloutBadge(
                                              milestone:
                                                  stop.preGameMilestones[m],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            // Round Catan Table Hex Nodes (painted above roads & callout connectors)
                            for (final stop in layout.stops)
                              if (stop.maxY >= windowTop &&
                                  stop.minY <= windowBottom)
                                for (final node in stop.roundNodes)
                                  if (node.center.dy +
                                              _WorldLayout.nodeBoxHeight / 2 >=
                                          windowTop &&
                                      node.center.dy -
                                              _WorldLayout.nodeBoxHeight / 2 <=
                                          windowBottom)
                                    Positioned(
                                      key: ValueKey(
                                        'node_${stop.session.id}_${node.round?.id ?? 'empty_${node.roundIndex}'}',
                                      ),
                                      left: node.center.dx -
                                          _WorldLayout.nodeBoxWidth / 2,
                                      top: node.center.dy -
                                          _WorldLayout.nodeBoxHeight / 2,
                                      width: _WorldLayout.nodeBoxWidth,
                                      height: _WorldLayout.nodeBoxHeight,
                                      child: _CatanTableNode(
                                        session: stop.session,
                                        round: node.round,
                                        roundIndex: node.roundIndex,
                                        winnerName:
                                            node.round?.winnerUid != null
                                                ? _memberName(
                                                    node.round!.winnerUid!,
                                                  )
                                                : null,
                                        playerCount: node.round != null
                                            ? node.round!.players.length
                                            : stop.session.selectedPlayers
                                                .length,
                                        winnerIndex:
                                            node.round?.winnerUid != null
                                                ? node.round!.players.indexOf(
                                                    node.round!.winnerUid!,
                                                  )
                                                : -1,
                                        onTap: () {
                                          if (node.round == null) {
                                            _openSession(context, stop.session);
                                          } else {
                                            _showRoundQuickPeek(
                                              context,
                                              stop.session,
                                              node.round!,
                                              node.roundIndex,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openSession(BuildContext context, SessionModel session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SessionDetailScreen(session: session),
      ),
    );
  }

  void _showRoundQuickPeek(
    BuildContext context,
    SessionModel session,
    RoundModel round,
    int roundIndex,
  ) {
    final String? winnerName =
        round.winnerUid != null ? _memberName(round.winnerUid!) : null;
    final List<String> displayExpansions = round.expansions
        .where((e) => e != 'Základ' && e != 'Base Game')
        .map(normalizeExpansionName)
        .toList();
    if (round.players.length > AppConstants.maxStandardPlayers &&
        !displayExpansions.contains(kFiveSixPlayerExtension)) {
      displayExpansions.insert(0, kFiveSixPlayerExtension);
    }
    final bool hasPhotos = round.winnerPhotoUrl != null ||
        round.boardPhotoUrl != null ||
        round.partyPhotoUrl != null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: AppColors.drawerBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.chitBackground,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.chitBorder),
                      ),
                      child: Text(
                        AppStrings.roundNumberTitle(roundIndex + 1),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      DateFormatter.toReadableDate(session.date),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    if (round.isActive)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.activeGreen),
                        ),
                        child: const Text(
                          AppStrings.activeGameLabel,
                          style: TextStyle(
                            color: AppColors.activeGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (winnerName != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.leaderCardSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.rankGold, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.workspace_premium,
                          color: Colors.amber.shade700,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppStrings.winnerPrefix(winnerName),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: round.players.asMap().entries.map((entry) {
                    final color =
                        _catanPawnColors[entry.key % _catanPawnColors.length];
                    final isWinner = entry.value == round.winnerUid;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isWinner
                            ? AppColors.chitBackground
                            : AppColors.parchmentBase.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isWinner
                              ? AppColors.rankGold
                              : AppColors.cardBorder,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black54,
                                width: 1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _memberName(entry.value),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isWinner
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                if (displayExpansions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    AppStrings.expansionsPrefix(displayExpansions.join(', ')),
                    style: const TextStyle(
                      fontStyle: FontStyle.italic,
                      fontSize: 13,
                      color: AppColors.primaryBrick,
                    ),
                  ),
                ],
                if (round.notes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.notesPrefix(round.notes),
                    style: const TextStyle(
                      fontStyle: FontStyle.italic,
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (hasPhotos) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (round.winnerPhotoUrl != null)
                        RoundPhotoThumbnail(
                          url: round.winnerPhotoUrl!,
                          label: AppStrings.winnerThumbLabel,
                          icon: Icons.person,
                        ),
                      if (round.boardPhotoUrl != null)
                        RoundPhotoThumbnail(
                          url: round.boardPhotoUrl!,
                          label: AppStrings.boardThumbLabel,
                          icon: Icons.grid_on,
                        ),
                      if (round.partyPhotoUrl != null)
                        RoundPhotoThumbnail(
                          url: round.partyPhotoUrl!,
                          label: AppStrings.partyThumbLabel,
                          icon: Icons.groups,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RoundEditorScreen(
                            sessionId: session.id,
                            round: round,
                            members: widget.members,
                            isFinishing: false,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text(AppStrings.openRoundButton),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LatticePoint {
  final int ix;
  final int iy;

  const _LatticePoint(this.ix, this.iy);

  @override
  bool operator ==(Object other) =>
      other is _LatticePoint && other.ix == ix && other.iy == iy;

  @override
  int get hashCode => Object.hash(ix, iy);
}

class _HexCell {
  final int col;
  final int row;

  const _HexCell(this.col, this.row);

  int get centerIx => 2 * col + (row & 1);
  int get centerIy => 3 * row + 2;

  _LatticePoint get topVertex => _LatticePoint(centerIx, centerIy - 2);
  _LatticePoint get bottomVertex => _LatticePoint(centerIx, centerIy + 2);

  @override
  bool operator ==(Object other) =>
      other is _HexCell && other.col == col && other.row == row;

  @override
  int get hashCode => Object.hash(col, row);
}

class _RoundNodeLayout {
  final RoundModel? round;
  final int roundIndex;
  final _HexCell hex;
  final Offset center;

  const _RoundNodeLayout({
    required this.round,
    required this.roundIndex,
    required this.hex,
    required this.center,
  });
}

class _ConnectorLine {
  final Offset from;
  final Offset to;
  final Offset? control;

  const _ConnectorLine({
    required this.from,
    required this.to,
    this.control,
  });
}

class _CachedConnector {
  final Path dashedPath;
  final Offset anchor;
  final double minY;
  final double maxY;

  const _CachedConnector({
    required this.dashedPath,
    required this.anchor,
    required this.minY,
    required this.maxY,
  });
}

class _CachedRoadSegment {
  final Path path;
  final Path shadowPath;
  final List<Offset> joints;
  final double minY;
  final double maxY;

  const _CachedRoadSegment({
    required this.path,
    required this.shadowPath,
    required this.joints,
    required this.minY,
    required this.maxY,
  });
}

class _RoundMilestoneEntry {
  final RoundMilestone milestone;
  final _RoundNodeLayout node;

  const _RoundMilestoneEntry({
    required this.milestone,
    required this.node,
  });
}

class _SessionStopLayout {
  final SessionModel session;
  final List<_RoundNodeLayout> roundNodes;
  final List<RoundMilestone> preGameMilestones;
  final List<RoundMilestone> postGameMilestones;
  final double rightRailLeft;
  final double rightRailWidth;
  final double milestoneMaxWidth;
  final double preGameTop;
  final double dateTop;
  final double postGameTop;
  final bool alignDateLeft;
  final double minY;
  final double maxY;

  const _SessionStopLayout({
    required this.session,
    required this.roundNodes,
    required this.preGameMilestones,
    required this.postGameMilestones,
    required this.rightRailLeft,
    required this.rightRailWidth,
    required this.milestoneMaxWidth,
    required this.preGameTop,
    required this.dateTop,
    required this.postGameTop,
    required this.alignDateLeft,
    required this.minY,
    required this.maxY,
  });
}

class _WorldLayout {
  static const double hexRadius = 64.0;
  static final double hexWidth = math.sqrt(3) * hexRadius; // ~110.85
  static const double rowHeight = 1.5 * hexRadius; // 96.0
  static const double nodeBoxWidth = 104.0;
  static const double nodeBoxHeight = 144.0;
  static const double maxMilestoneWidth = 152.0;

  final double width;
  final double totalHeight;
  final double gridOriginX;
  final int signature;
  final List<_SessionStopLayout> stops;
  final List<List<Offset>> roadPolylines;
  final List<_ConnectorLine> connectors;
  final List<_CachedRoadSegment> cachedRoads;
  final List<_CachedConnector> cachedConnectors;
  final Set<_HexCell> occupiedRoundHexes;

  const _WorldLayout({
    required this.width,
    required this.totalHeight,
    required this.gridOriginX,
    required this.signature,
    required this.stops,
    required this.roadPolylines,
    required this.connectors,
    required this.cachedRoads,
    required this.cachedConnectors,
    required this.occupiedRoundHexes,
  });

  static Offset _latticeToOffset(double gridOriginX, _LatticePoint pt) {
    return Offset(
      gridOriginX + pt.ix * (hexWidth / 2.0),
      pt.iy * (hexRadius / 2.0),
    );
  }

  static Offset _hexCenter(double gridOriginX, _HexCell hex) {
    return _latticeToOffset(
      gridOriginX,
      _LatticePoint(hex.centerIx, hex.centerIy),
    );
  }

  static _WorldLayout build({
    required List<SessionModel> sessions,
    required Map<String, RoundMilestonesBundle> milestones,
    required double viewportWidth,
    required int dataSignature,
  }) {
    final double gridOriginX = viewportWidth / 2.0;
    final List<_SessionStopLayout> stops = [];
    final Set<_HexCell> occupiedRoundHexes = {};
    final List<_ConnectorLine> connectors = [];

    int currentRow = 2;
    double prevBottomY = 10.0;

    for (int sIdx = 0; sIdx < sessions.length; sIdx++) {
      final session = sessions[sIdx];
      final int nodeCount = math.max(1, session.rounds.length);

      if ((currentRow & 1) == 1) {
        currentRow += 1;
      }

      // Collect pre-game and post-game milestones tagged with their exact round node
      final List<_RoundMilestoneEntry> preEntries = [];
      final List<_RoundMilestoneEntry> postEntries = [];

      final double mapRightEdge = math.min(
        viewportWidth - 10.0,
        gridOriginX + 340.0 - 10.0,
      );
      final double rightTableEdge = gridOriginX + nodeBoxWidth / 2.0 + 8.0;
      final double uniformMilestoneMaxWidth = math.max(
        108.0,
        math.min(maxMilestoneWidth, mapRightEdge - rightTableEdge),
      );

      double estPillWidth(RoundMilestone m) =>
          (m.text.length * 5.2 + 30.0).clamp(76.0, uniformMilestoneMaxWidth);

      double estPillHeight(RoundMilestone m) {
        final bool isSubtle = m.kind == MilestoneKind.leftBehind;
        final double charsPerLine =
            (uniformMilestoneMaxWidth - 26.0) / (isSubtle ? 4.8 : 5.3);
        final int lines = (m.text.length / charsPerLine).ceil().clamp(1, 3);
        return (isSubtle ? 10.0 : 13.0) + lines * (isSubtle ? 10.5 : 11.5);
      }

      double sumHeight(List<RoundMilestone> list) {
        if (list.isEmpty) return 0.0;
        double h = 0.0;
        for (int i = 0; i < list.length; i++) {
          if (i > 0) h += 5.0;
          h += estPillHeight(list[i]);
        }
        return h;
      }

      final List<RoundMilestone> rawPreList = [];
      final List<RoundMilestone> rawPostList = [];
      for (final r in session.rounds) {
        final bundle = milestones[r.id];
        if (bundle != null) {
          rawPreList.addAll(bundle.preGame);
          rawPostList.addAll(bundle.postGame);
        }
      }

      final double preHeight = sumHeight(rawPreList);
      final double postHeight = sumHeight(rawPostList);

      // Reserve enough vertical space above currentRow so previous session's
      // pre-game callouts or this session's top-aligned post-game callouts never overlap.
      final double minTopClearance = nodeCount >= 3
          ? 36.0 + postHeight + 14.0
          : math.max(nodeBoxHeight / 2.0, 82.0);
      while (_hexCenter(gridOriginX, _HexCell(0, currentRow)).dy -
              minTopClearance <
          prevBottomY + 8.0) {
        currentRow += 2;
      }

      final List<_RoundNodeLayout> roundNodes = [];
      int lastRowUsed = currentRow;

      for (int r = 0; r < nodeCount; r++) {
        final int subRow = r ~/ 3;
        final int subCol = r % 3;
        final int hexRow = currentRow + subRow * 2;
        lastRowUsed = hexRow;

        final int itemsInSubRow = math.min(3, nodeCount - subRow * 3);
        int hexCol;
        if (itemsInSubRow == 1) {
          hexCol = 0;
        } else if (itemsInSubRow == 2) {
          hexCol = subCol == 0 ? -1 : 0;
        } else {
          hexCol = subCol - 1; // -1, 0, +1
        }

        final _HexCell cell = _HexCell(hexCol, hexRow);
        final RoundModel? round =
            session.rounds.isEmpty ? null : session.rounds[r];
        occupiedRoundHexes.add(cell);

        final nodeLayout = _RoundNodeLayout(
          round: round,
          roundIndex: r,
          hex: cell,
          center: _hexCenter(gridOriginX, cell),
        );
        roundNodes.add(nodeLayout);

        if (round != null && milestones.containsKey(round.id)) {
          final bundle = milestones[round.id]!;
          for (final m in bundle.preGame) {
            preEntries.add(_RoundMilestoneEntry(milestone: m, node: nodeLayout));
          }
          for (final m in bundle.postGame) {
            postEntries.add(_RoundMilestoneEntry(milestone: m, node: nodeLayout));
          }
        }
      }

      final List<RoundMilestone> preGameMilestones =
          preEntries.map((e) => e.milestone).toList();
      final List<RoundMilestone> postGameMilestones =
          postEntries.map((e) => e.milestone).toList();

      final bool alignDateLeft = nodeCount <= 2;
      final double rightRailLeft = alignDateLeft
          ? rightTableEdge.clamp(8.0, math.max(8.0, mapRightEdge - 108.0))
          : math.max(8.0, mapRightEdge - uniformMilestoneMaxWidth);
      final double rightRailWidth =
          math.max(108.0, mapRightEdge - rightRailLeft);

      final _HexCell anchorHex = roundNodes.last.hex;
      final Offset topVertexPos =
          _latticeToOffset(gridOriginX, anchorHex.topVertex);
      final Offset bottomVertexPos =
          _latticeToOffset(gridOriginX, anchorHex.bottomVertex);
      final double rowCenterY = _hexCenter(gridOriginX, anchorHex).dy;

      double postGameTop;
      double dateTop;
      double preGameTop;

      if (nodeCount <= 2) {
        // Timeline goes bottom -> top:
        // Post-game callouts exit from the TOP vertex of the hex.
        postGameTop = math.max(prevBottomY + 6.0, topVertexPos.dy - 12.0);
        final double postBottom = postGameMilestones.isEmpty
            ? postGameTop
            : postGameTop + postHeight + 6.0;

        dateTop = math.max(rowCenterY - 15.0, postBottom);
        final double dateBottom = dateTop + 32.0 + 6.0;

        // Pre-game callouts enter at the BOTTOM vertex of the hex.
        preGameTop = math.max(bottomVertexPos.dy - 12.0, dateBottom);
      } else {
        // For 3+ rounds side-by-side: Date + Post-game above Round 3, Pre-game at bottom vertex
        final double roundsTopY =
            _hexCenter(gridOriginX, _HexCell(0, currentRow)).dy -
                nodeBoxHeight / 2.0;
        dateTop = math.max(
          prevBottomY + 6.0,
          roundsTopY - (34.0 + postHeight + 6.0),
        );
        postGameTop = dateTop + 36.0;
        preGameTop = bottomVertexPos.dy - 6.0;
      }

      // Draw one connector per source round hex -> exact vertical center of its first pill
      if (postEntries.isNotEmpty) {
        final Set<int> connectedRoundIndices = {};
        double yCursor = postGameTop;
        for (final entry in postEntries) {
          final double pillH = estPillHeight(entry.milestone);
          if (!connectedRoundIndices.contains(entry.node.roundIndex)) {
            connectedRoundIndices.add(entry.node.roundIndex);
            final Offset from =
                _latticeToOffset(gridOriginX, entry.node.hex.topVertex);
            final double pillLeft =
                mapRightEdge - estPillWidth(entry.milestone);
            final Offset to = Offset(pillLeft - 4.0, yCursor + pillH / 2.0);
            final bool crossesRightNeighbor =
                entry.node.center.dx < roundNodes.last.center.dx - 10.0;
            connectors.add(
              _ConnectorLine(
                from: from,
                to: to,
                control: crossesRightNeighbor
                    ? Offset(
                        (from.dx + to.dx) / 2.0,
                        math.min(from.dy, to.dy) - 24.0,
                      )
                    : null,
              ),
            );
          }
          yCursor += pillH + 5.0;
        }
      }

      if (preEntries.isNotEmpty) {
        final Set<int> connectedRoundIndices = {};
        double yCursor = preGameTop;
        for (final entry in preEntries) {
          final double pillH = estPillHeight(entry.milestone);
          if (!connectedRoundIndices.contains(entry.node.roundIndex)) {
            connectedRoundIndices.add(entry.node.roundIndex);
            final Offset from =
                _latticeToOffset(gridOriginX, entry.node.hex.bottomVertex);
            final double pillLeft =
                mapRightEdge - estPillWidth(entry.milestone);
            final Offset to = Offset(pillLeft - 4.0, yCursor + pillH / 2.0);
            final bool crossesRightNeighbor =
                entry.node.center.dx < roundNodes.last.center.dx - 10.0;
            connectors.add(
              _ConnectorLine(
                from: from,
                to: to,
                control: crossesRightNeighbor
                    ? Offset(
                        (from.dx + to.dx) / 2.0,
                        math.max(from.dy, to.dy) + 18.0,
                      )
                    : null,
              ),
            );
          }
          yCursor += pillH + 5.0;
        }
      }

      final double roundsTopYBound =
          roundNodes.first.center.dy - nodeBoxHeight / 2.0;
      final double roundsBottomY =
          roundNodes.last.center.dy + nodeBoxHeight / 2.0;
      final double rightTopY = postGameMilestones.isNotEmpty
          ? math.min(postGameTop, dateTop)
          : dateTop;
      final double rightBottomY = preGameMilestones.isNotEmpty
          ? preGameTop + preHeight
          : dateTop + 34.0;
      final double stopMinY = math.min(roundsTopYBound, rightTopY) - 32.0;
      final double stopMaxY = math.max(roundsBottomY, rightBottomY) + 32.0;

      stops.add(
        _SessionStopLayout(
          session: session,
          roundNodes: roundNodes,
          preGameMilestones: preGameMilestones,
          postGameMilestones: postGameMilestones,
          rightRailLeft: rightRailLeft,
          rightRailWidth: rightRailWidth,
          milestoneMaxWidth: uniformMilestoneMaxWidth,
          preGameTop: preGameTop,
          dateTop: dateTop,
          postGameTop: postGameTop,
          alignDateLeft: alignDateLeft,
          minY: stopMinY,
          maxY: stopMaxY,
        ),
      );

      prevBottomY = math.max(roundsBottomY, rightBottomY);

      if (sIdx < sessions.length - 1) {
        final nextSession = sessions[sIdx + 1];
        final int nextNodeCount = math.max(1, nextSession.rounds.length);
        if (nodeCount == 1 &&
            nextNodeCount == 1 &&
            preGameMilestones.isEmpty) {
          currentRow = lastRowUsed + 2;
        } else {
          currentRow = lastRowUsed + 4;
        }
      }
    }

    final int maxRowForGraph = _lastRow(stops) + 4;
    final List<List<Offset>> roadPolylines = _routeAllHexEdgeRoads(
      gridOriginX: gridOriginX,
      stops: stops,
      occupiedRoundHexes: occupiedRoundHexes,
      maxRow: maxRowForGraph,
    );

    final double bottomY = stops.isNotEmpty
        ? math.max(
            stops.last.roundNodes.last.center.dy + hexRadius + 56.0,
            prevBottomY + 48.0,
          )
        : 260.0;

    final int signature = Object.hash(
      dataSignature,
      Object.hashAll(
        milestones.entries.map(
          (e) => Object.hash(
            e.key,
            Object.hashAll(e.value.preGame.map((m) => m.text)),
            Object.hashAll(e.value.postGame.map((m) => m.text)),
          ),
        ),
      ),
    );

    return _WorldLayout(
      width: viewportWidth,
      totalHeight: math.max(bottomY, 260.0),
      gridOriginX: gridOriginX,
      signature: signature,
      stops: stops,
      roadPolylines: roadPolylines,
      connectors: connectors,
      cachedRoads: _buildCachedRoads(roadPolylines),
      cachedConnectors: _buildCachedConnectors(connectors),
      occupiedRoundHexes: occupiedRoundHexes,
    );
  }

  static List<_CachedRoadSegment> _buildCachedRoads(
    List<List<Offset>> polylines,
  ) {
    final List<_CachedRoadSegment> segments = [];
    for (final line in polylines) {
      if (line.length < 2) continue;
      final Path path = Path()..moveTo(line.first.dx, line.first.dy);
      double minY = line.first.dy;
      double maxY = line.first.dy;
      final Set<Offset> uniqueJoints = {line.first};
      for (int i = 1; i < line.length; i++) {
        final pt = line[i];
        path.lineTo(pt.dx, pt.dy);
        if (pt.dy < minY) minY = pt.dy;
        if (pt.dy > maxY) maxY = pt.dy;
        uniqueJoints.add(pt);
      }
      segments.add(
        _CachedRoadSegment(
          path: path,
          shadowPath: path.shift(const Offset(0, 2.0)),
          joints: uniqueJoints.toList(growable: false),
          minY: minY - 12.0,
          maxY: maxY + 14.0,
        ),
      );
    }
    return segments;
  }

  static List<_CachedConnector> _buildCachedConnectors(
    List<_ConnectorLine> connectors,
  ) {
    final List<_CachedConnector> cached = [];
    for (final c in connectors) {
      if (c.to.dx <= c.from.dx + 4.0) continue;
      final Path raw = Path()..moveTo(c.from.dx, c.from.dy);
      if (c.control != null) {
        raw.quadraticBezierTo(c.control!.dx, c.control!.dy, c.to.dx, c.to.dy);
      } else {
        raw.lineTo(c.to.dx, c.to.dy);
      }
      final Path dashed = Path();
      for (final metric in raw.computeMetrics()) {
        double dist = 0.0;
        while (dist < metric.length) {
          final double end = math.min(dist + 5.0, metric.length);
          dashed.addPath(metric.extractPath(dist, end), Offset.zero);
          dist += 9.0;
        }
      }
      final Rect bounds = raw.getBounds();
      cached.add(
        _CachedConnector(
          dashedPath: dashed,
          anchor: c.from,
          minY: bounds.top - 6.0,
          maxY: bounds.bottom + 6.0,
        ),
      );
    }
    return cached;
  }

  static int _lastRow(List<_SessionStopLayout> stops) {
    int maxR = 4;
    for (final s in stops) {
      for (final n in s.roundNodes) {
        if (n.hex.row > maxR) maxR = n.hex.row;
      }
    }
    return maxR;
  }

  static List<List<Offset>> _routeAllHexEdgeRoads({
    required double gridOriginX,
    required List<_SessionStopLayout> stops,
    required Set<_HexCell> occupiedRoundHexes,
    required int maxRow,
  }) {
    final List<List<Offset>> polylines = [];
    if (stops.length < 2) return polylines;

    final Map<_LatticePoint, Set<_LatticePoint>> adj = {};
    void addEdge(_LatticePoint a, _LatticePoint b) {
      adj.putIfAbsent(a, () => <_LatticePoint>{}).add(b);
      adj.putIfAbsent(b, () => <_LatticePoint>{}).add(a);
    }

    for (int r = 0; r <= maxRow; r++) {
      for (int c = -4; c <= 4; c++) {
        final cell = _HexCell(c, r);
        final int cx = cell.centerIx;
        final int cy = cell.centerIy;
        final pts = [
          _LatticePoint(cx, cy - 2),
          _LatticePoint(cx + 1, cy - 1),
          _LatticePoint(cx + 1, cy + 1),
          _LatticePoint(cx, cy + 2),
          _LatticePoint(cx - 1, cy + 1),
          _LatticePoint(cx - 1, cy - 1),
        ];
        for (int k = 0; k < 6; k++) {
          addEdge(pts[k], pts[(k + 1) % 6]);
        }
      }
    }

    final Set<_LatticePoint> roundSideVertices = {};
    for (final hex in occupiedRoundHexes) {
      roundSideVertices.add(_LatticePoint(hex.centerIx + 1, hex.centerIy - 1));
      roundSideVertices.add(_LatticePoint(hex.centerIx + 1, hex.centerIy + 1));
      roundSideVertices.add(_LatticePoint(hex.centerIx - 1, hex.centerIy + 1));
      roundSideVertices.add(_LatticePoint(hex.centerIx - 1, hex.centerIy - 1));
    }

    for (int i = 0; i < stops.length - 1; i++) {
      final fromStop = stops[i];
      final toStop = stops[i + 1];

      final int maxFromBotIy = fromStop.roundNodes
          .map((n) => n.hex.bottomVertex.iy)
          .reduce(math.max);
      final int minToTopIy = toStop.roundNodes
          .map((n) => n.hex.topVertex.iy)
          .reduce(math.min);

      if (fromStop.roundNodes.length == 1 && toStop.roundNodes.length == 1) {
        final start = fromStop.roundNodes.first.hex.bottomVertex;
        final end = toStop.roundNodes.first.hex.topVertex;
        final path = _bfsHexEdges(
          adj: adj,
          start: start,
          end: end,
          blocked: roundSideVertices,
        );
        polylines.add(
          path.map((pt) => _latticeToOffset(gridOriginX, pt)).toList(),
        );
      } else {
        final int targetMidIy =
            ((maxFromBotIy + minToTopIy) / 2.0).round().clamp(
                  maxFromBotIy,
                  minToTopIy,
                );
        _LatticePoint? hub;
        int bestDist = 999999;
        for (final pt in adj.keys) {
          if (pt.iy < maxFromBotIy || pt.iy > minToTopIy) continue;
          if (roundSideVertices.contains(pt)) continue;
          final int d = (pt.iy - targetMidIy).abs() * 3 + pt.ix.abs() * 2;
          if (d < bestDist) {
            bestDist = d;
            hub = pt;
          }
        }
        hub ??= toStop.roundNodes.first.hex.topVertex;

        for (final fromNode in fromStop.roundNodes) {
          final path = _bfsHexEdges(
            adj: adj,
            start: fromNode.hex.bottomVertex,
            end: hub,
            blocked: roundSideVertices,
          );
          polylines.add(
            path.map((pt) => _latticeToOffset(gridOriginX, pt)).toList(),
          );
        }
        for (final toNode in toStop.roundNodes) {
          final path = _bfsHexEdges(
            adj: adj,
            start: hub,
            end: toNode.hex.topVertex,
            blocked: roundSideVertices,
          );
          polylines.add(
            path.map((pt) => _latticeToOffset(gridOriginX, pt)).toList(),
          );
        }
      }
    }

    return polylines;
  }

  static List<_LatticePoint> _bfsHexEdges({
    required Map<_LatticePoint, Set<_LatticePoint>> adj,
    required _LatticePoint start,
    required _LatticePoint end,
    required Set<_LatticePoint> blocked,
  }) {
    if (start == end) return [start];

    List<_LatticePoint>? runBfs({required bool monotonicDown}) {
      final Queue<_LatticePoint> queue = Queue<_LatticePoint>()..add(start);
      final Map<_LatticePoint, _LatticePoint?> parent = {start: null};

      while (queue.isNotEmpty) {
        final cur = queue.removeFirst();
        if (cur == end) {
          final List<_LatticePoint> result = [];
          _LatticePoint? p = cur;
          while (p != null) {
            result.add(p);
            p = parent[p];
          }
          return result.reversed.toList();
        }

        final neighbors = (adj[cur] ?? const <_LatticePoint>{}).toList()
          ..sort((a, b) {
            final da = (a.ix - end.ix).abs() + (end.iy - a.iy).abs();
            final db = (b.ix - end.ix).abs() + (end.iy - b.iy).abs();
            return da.compareTo(db);
          });

        for (final next in neighbors) {
          if (parent.containsKey(next)) continue;
          if (monotonicDown && (next.iy < cur.iy || next.iy > end.iy)) {
            continue;
          }
          if (next != end && blocked.contains(next)) continue;
          parent[next] = cur;
          queue.add(next);
        }
      }
      return null;
    }

    return runBfs(monotonicDown: true) ??
        runBfs(monotonicDown: false) ??
        [start, end];
  }
}

enum _HexTerrain { wood, sheep, wheat, brick, ore, desert }

enum _HexSpriteKey {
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

class _HexSpriteCacheRegistry {
  static _HexSpriteCache? _cached;

  static _HexSpriteCache obtain(double dpr) {
    final existing = _cached;
    if (existing != null && existing.dpr == dpr) {
      return existing;
    }
    // Keep only the active DPR bucket to avoid accumulating bitmap memory.
    final created = _HexSpriteCache(dpr: dpr);
    _cached = created;
    return created;
  }
}

class _HexSpriteCache {
  static const double _pad = 2.0;
  static const double _hexR = _WorldLayout.hexRadius;
  static const double _innerR = _hexR - 5.4;
  static final double logicalWidth = _WorldLayout.hexWidth + _pad * 2;
  static const double logicalHeight = _hexR * 2 + _pad * 2;

  static const Color _boardMatCream = Color(0xFFF6EFE1);
  static const Color _roundMatCream = Color(0xFFFFFCF3);
  static const Color _gridMortarTan = Color(0xFFC8AA82);
  static const Color _innerRimTan = Color(0xFFCBB08B);

  final double dpr;
  final Map<_HexSpriteKey, ui.Picture> pictures = {};
  final Map<_HexSpriteKey, ui.Image> images = {};
  Future<void>? _rasterizeFuture;
  bool isRasterized = false;

  _HexSpriteCache({required this.dpr}) {
    _recordAllPictures();
  }

  static _HexSpriteKey keyFor(_HexTerrain terrain, int seed) {
    switch (terrain) {
      case _HexTerrain.wood:
        return _HexSpriteKey.wood;
      case _HexTerrain.sheep:
        return (seed & 1) == 0
            ? _HexSpriteKey.sheepPos
            : _HexSpriteKey.sheepNeg;
      case _HexTerrain.wheat:
        return _HexSpriteKey.wheat;
      case _HexTerrain.brick:
        return (seed & 2) == 0
            ? _HexSpriteKey.brickPos
            : _HexSpriteKey.brickNeg;
      case _HexTerrain.ore:
        return _HexSpriteKey.ore;
      case _HexTerrain.desert:
        return (seed & 1) == 0
            ? _HexSpriteKey.desertPos
            : _HexSpriteKey.desertNeg;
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
      _HexSpriteKey key,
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
      _HexSpriteKey.wood,
      (c) => _paintWoodScene(c, center, bounds, s),
    );
    recordTerrain(
      _HexSpriteKey.sheepPos,
      (c) => _paintSheepScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      _HexSpriteKey.sheepNeg,
      (c) => _paintSheepScene(c, center, bounds, s, 1),
    );
    recordTerrain(
      _HexSpriteKey.wheat,
      (c) => _paintWheatScene(c, center, bounds, s),
    );
    recordTerrain(
      _HexSpriteKey.brickPos,
      (c) => _paintBrickScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      _HexSpriteKey.brickNeg,
      (c) => _paintBrickScene(c, center, bounds, s, 2),
    );
    recordTerrain(
      _HexSpriteKey.ore,
      (c) => _paintOreScene(c, center, bounds, s),
    );
    recordTerrain(
      _HexSpriteKey.desertPos,
      (c) => _paintDesertScene(c, center, bounds, s, 0),
    );
    recordTerrain(
      _HexSpriteKey.desertNeg,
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
    pictures[_HexSpriteKey.roundOverlay] = recorder.endRecording();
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

class _CatanWorldPainter extends CustomPainter {
  final _WorldLayout layout;
  final ScrollController scrollController;
  final _HexSpriteCache? spriteCache;
  final int spriteGeneration;

  _CatanWorldPainter({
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

  static const List<_HexTerrain> _terrainBag = [
    _HexTerrain.wood,
    _HexTerrain.sheep,
    _HexTerrain.wheat,
    _HexTerrain.brick,
    _HexTerrain.ore,
    _HexTerrain.desert,
    _HexTerrain.sheep,
    _HexTerrain.wood,
    _HexTerrain.wheat,
    _HexTerrain.brick,
    _HexTerrain.ore,
    _HexTerrain.sheep,
    _HexTerrain.wheat,
    _HexTerrain.wood,
    _HexTerrain.desert,
    _HexTerrain.brick,
    _HexTerrain.ore,
    _HexTerrain.wheat,
    _HexTerrain.wood,
    _HexTerrain.sheep,
  ];

  int _cellHash(int col, int row) =>
      ((col * 73856093) ^ (row * 19349663) ^ 0x5bd1e995) & 0x7fffffff;

  _HexTerrain _terrainForCell(_HexCell cell) {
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

    const double r = _WorldLayout.hexRadius;
    final double w = _WorldLayout.hexWidth;
    const double rowH = _WorldLayout.rowHeight;
    final double originX = layout.gridOriginX;
    final double spriteW = _HexSpriteCache.logicalWidth;
    final double spriteH = _HexSpriteCache.logicalHeight;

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

        final cell = _HexCell(col, row);
        final int seed = _cellHash(col, row);
        final _HexTerrain terrain = _terrainForCell(cell);
        final _HexSpriteKey spriteKey = _HexSpriteCache.keyFor(terrain, seed);

        _drawSprite(canvas, cache, spriteKey, cx, cy, spriteW, spriteH);
        if (layout.occupiedRoundHexes.contains(cell)) {
          _drawSprite(
            canvas,
            cache,
            _HexSpriteKey.roundOverlay,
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
    _HexSpriteCache cache,
    _HexSpriteKey key,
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
  bool shouldRepaint(covariant _CatanWorldPainter oldDelegate) {
    return oldDelegate.layout.signature != layout.signature ||
        oldDelegate.layout.width != layout.width ||
        oldDelegate.layout.totalHeight != layout.totalHeight ||
        oldDelegate.spriteCache != spriteCache ||
        oldDelegate.spriteGeneration != spriteGeneration ||
        oldDelegate.scrollController != scrollController;
  }
}

class _CompassBadge extends StatelessWidget {
  const _CompassBadge();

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

class _SessionSignpost extends StatelessWidget {
  final SessionModel session;
  final VoidCallback onTap;

  const _SessionSignpost({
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

class _MilestoneCalloutBadge extends StatelessWidget {
  final RoundMilestone milestone;

  const _MilestoneCalloutBadge({required this.milestone});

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

class _CatanTableNode extends StatelessWidget {
  final SessionModel session;
  final RoundModel? round;
  final int roundIndex;
  final String? winnerName;
  final int playerCount;
  final int winnerIndex;
  final VoidCallback onTap;

  const _CatanTableNode({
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
                      painter: _CatanTablePainter(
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

class _CatanTablePainter extends CustomPainter {
  final int playerCount;
  final int winnerIndex;
  final bool isActive;
  final bool compact;

  const _CatanTablePainter({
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
  static final List<Paint> _pawnFillPaints = _catanPawnColors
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
  bool shouldRepaint(covariant _CatanTablePainter oldDelegate) {
    return oldDelegate.playerCount != playerCount ||
        oldDelegate.winnerIndex != winnerIndex ||
        oldDelegate.isActive != isActive ||
        oldDelegate.compact != compact;
  }
}
