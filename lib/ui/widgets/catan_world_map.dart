import 'package:flutter/material.dart';
import '../../constants/app_strings.dart';
import '../../models/session_model.dart';
import '../../models/user_model.dart';
import '../../utils/leaderboard_calculator.dart';
import '../screens/session_detail_screen.dart';
import 'world_map/hex_tile_sprites.dart';
import 'world_map/round_quick_peek_sheet.dart';
import 'world_map/world_layout.dart';
import 'world_map/world_map_nodes.dart';
import 'world_map/world_map_painter.dart';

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
  HexSpriteCache? _spriteCache;
  int _spriteGeneration = 0;

  int? _dataSignature;
  Map<String, String> _memberNamesByUid = const {};
  Map<String, RoundMilestonesBundle> _milestones = const {};
  WorldLayout? _cachedLayout;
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

  WorldLayout _obtainLayout(double viewportWidth) {
    if (_cachedLayout != null &&
        _cachedLayoutWidth != null &&
        (viewportWidth - _cachedLayoutWidth!).abs() <= 0.5) {
      return _cachedLayout!;
    }
    final built = WorldLayout.build(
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
      _spriteCache = HexSpriteCacheRegistry.obtain(bucketDpr);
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
        final WorldLayout layout = _obtainLayout(viewportWidth);

        return ClipRect(
          child: Stack(
            children: [
              // Viewport-sized background canvas repaints via scrollController
              // without rebuilding widgets or rasterizing offscreen map rows.
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: CatanWorldPainter(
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
                                child: CompassBadge(),
                              ),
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
                                            child: MilestoneCalloutBadge(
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
                                    child: SessionSignpost(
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
                                            child: MilestoneCalloutBadge(
                                              milestone:
                                                  stop.preGameMilestones[m],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            for (final stop in layout.stops)
                              if (stop.maxY >= windowTop &&
                                  stop.minY <= windowBottom)
                                for (final node in stop.roundNodes)
                                  if (node.center.dy +
                                              WorldLayout.nodeBoxHeight / 2 >=
                                          windowTop &&
                                      node.center.dy -
                                              WorldLayout.nodeBoxHeight / 2 <=
                                          windowBottom)
                                    Positioned(
                                      key: ValueKey(
                                        'node_${stop.session.id}_${node.round?.id ?? 'empty_${node.roundIndex}'}',
                                      ),
                                      left: node.center.dx -
                                          WorldLayout.nodeBoxWidth / 2,
                                      top: node.center.dy -
                                          WorldLayout.nodeBoxHeight / 2,
                                      width: WorldLayout.nodeBoxWidth,
                                      height: WorldLayout.nodeBoxHeight,
                                      child: CatanTableNode(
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
                                            showRoundQuickPeekSheet(
                                              context: context,
                                              session: stop.session,
                                              round: node.round!,
                                              roundIndex: node.roundIndex,
                                              members: widget.members,
                                              memberName: _memberName,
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
}
