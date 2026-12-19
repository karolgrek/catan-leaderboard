import 'dart:collection';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../models/session_model.dart';
import '../../../utils/leaderboard_calculator.dart';

class LatticePoint {
  final int ix;
  final int iy;

  const LatticePoint(this.ix, this.iy);

  @override
  bool operator ==(Object other) =>
      other is LatticePoint && other.ix == ix && other.iy == iy;

  @override
  int get hashCode => Object.hash(ix, iy);
}

class HexCell {
  final int col;
  final int row;

  const HexCell(this.col, this.row);

  int get centerIx => 2 * col + (row & 1);
  int get centerIy => 3 * row + 2;

  LatticePoint get topVertex => LatticePoint(centerIx, centerIy - 2);
  LatticePoint get bottomVertex => LatticePoint(centerIx, centerIy + 2);

  @override
  bool operator ==(Object other) =>
      other is HexCell && other.col == col && other.row == row;

  @override
  int get hashCode => Object.hash(col, row);
}

class RoundNodeLayout {
  final RoundModel? round;
  final int roundIndex;
  final HexCell hex;
  final Offset center;

  const RoundNodeLayout({
    required this.round,
    required this.roundIndex,
    required this.hex,
    required this.center,
  });
}

class ConnectorLine {
  final Offset from;
  final Offset to;
  final Offset? control;

  const ConnectorLine({
    required this.from,
    required this.to,
    this.control,
  });
}

class CachedConnector {
  final Path dashedPath;
  final Offset anchor;
  final double minY;
  final double maxY;

  const CachedConnector({
    required this.dashedPath,
    required this.anchor,
    required this.minY,
    required this.maxY,
  });
}

class CachedRoadSegment {
  final Path path;
  final Path shadowPath;
  final List<Offset> joints;
  final double minY;
  final double maxY;

  const CachedRoadSegment({
    required this.path,
    required this.shadowPath,
    required this.joints,
    required this.minY,
    required this.maxY,
  });
}

class RoundMilestoneEntry {
  final RoundMilestone milestone;
  final RoundNodeLayout node;

  const RoundMilestoneEntry({
    required this.milestone,
    required this.node,
  });
}

class SessionStopLayout {
  final SessionModel session;
  final List<RoundNodeLayout> roundNodes;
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

  const SessionStopLayout({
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

class WorldLayout {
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
  final List<SessionStopLayout> stops;
  final List<List<Offset>> roadPolylines;
  final List<ConnectorLine> connectors;
  final List<CachedRoadSegment> cachedRoads;
  final List<CachedConnector> cachedConnectors;
  final Set<HexCell> occupiedRoundHexes;

  const WorldLayout({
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

  static Offset _latticeToOffset(double gridOriginX, LatticePoint pt) {
    return Offset(
      gridOriginX + pt.ix * (hexWidth / 2.0),
      pt.iy * (hexRadius / 2.0),
    );
  }

  static Offset _hexCenter(double gridOriginX, HexCell hex) {
    return _latticeToOffset(
      gridOriginX,
      LatticePoint(hex.centerIx, hex.centerIy),
    );
  }

  static WorldLayout build({
    required List<SessionModel> sessions,
    required Map<String, RoundMilestonesBundle> milestones,
    required double viewportWidth,
    required int dataSignature,
  }) {
    final double gridOriginX = viewportWidth / 2.0;
    final List<SessionStopLayout> stops = [];
    final Set<HexCell> occupiedRoundHexes = {};
    final List<ConnectorLine> connectors = [];

    int currentRow = 2;
    double prevBottomY = 10.0;

    for (int sIdx = 0; sIdx < sessions.length; sIdx++) {
      final session = sessions[sIdx];
      final int nodeCount = math.max(1, session.rounds.length);

      if ((currentRow & 1) == 1) {
        currentRow += 1;
      }

      // Collect pre-game and post-game milestones tagged with their exact round node
      final List<RoundMilestoneEntry> preEntries = [];
      final List<RoundMilestoneEntry> postEntries = [];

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
      while (_hexCenter(gridOriginX, HexCell(0, currentRow)).dy -
              minTopClearance <
          prevBottomY + 8.0) {
        currentRow += 2;
      }

      final List<RoundNodeLayout> roundNodes = [];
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

        final HexCell cell = HexCell(hexCol, hexRow);
        final RoundModel? round =
            session.rounds.isEmpty ? null : session.rounds[r];
        occupiedRoundHexes.add(cell);

        final nodeLayout = RoundNodeLayout(
          round: round,
          roundIndex: r,
          hex: cell,
          center: _hexCenter(gridOriginX, cell),
        );
        roundNodes.add(nodeLayout);

        if (round != null && milestones.containsKey(round.id)) {
          final bundle = milestones[round.id]!;
          for (final m in bundle.preGame) {
            preEntries.add(RoundMilestoneEntry(milestone: m, node: nodeLayout));
          }
          for (final m in bundle.postGame) {
            postEntries
                .add(RoundMilestoneEntry(milestone: m, node: nodeLayout));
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

      final HexCell anchorHex = roundNodes.last.hex;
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
            _hexCenter(gridOriginX, HexCell(0, currentRow)).dy -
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
              ConnectorLine(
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
              ConnectorLine(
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
        SessionStopLayout(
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

    return WorldLayout(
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

  static List<CachedRoadSegment> _buildCachedRoads(
    List<List<Offset>> polylines,
  ) {
    final List<CachedRoadSegment> segments = [];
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
        CachedRoadSegment(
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

  static List<CachedConnector> _buildCachedConnectors(
    List<ConnectorLine> connectors,
  ) {
    final List<CachedConnector> cached = [];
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
        CachedConnector(
          dashedPath: dashed,
          anchor: c.from,
          minY: bounds.top - 6.0,
          maxY: bounds.bottom + 6.0,
        ),
      );
    }
    return cached;
  }

  static int _lastRow(List<SessionStopLayout> stops) {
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
    required List<SessionStopLayout> stops,
    required Set<HexCell> occupiedRoundHexes,
    required int maxRow,
  }) {
    final List<List<Offset>> polylines = [];
    if (stops.length < 2) return polylines;

    final Map<LatticePoint, Set<LatticePoint>> adj = {};
    void addEdge(LatticePoint a, LatticePoint b) {
      adj.putIfAbsent(a, () => <LatticePoint>{}).add(b);
      adj.putIfAbsent(b, () => <LatticePoint>{}).add(a);
    }

    for (int r = 0; r <= maxRow; r++) {
      for (int c = -4; c <= 4; c++) {
        final cell = HexCell(c, r);
        final int cx = cell.centerIx;
        final int cy = cell.centerIy;
        final pts = [
          LatticePoint(cx, cy - 2),
          LatticePoint(cx + 1, cy - 1),
          LatticePoint(cx + 1, cy + 1),
          LatticePoint(cx, cy + 2),
          LatticePoint(cx - 1, cy + 1),
          LatticePoint(cx - 1, cy - 1),
        ];
        for (int k = 0; k < 6; k++) {
          addEdge(pts[k], pts[(k + 1) % 6]);
        }
      }
    }

    final Set<LatticePoint> roundSideVertices = {};
    for (final hex in occupiedRoundHexes) {
      roundSideVertices.add(LatticePoint(hex.centerIx + 1, hex.centerIy - 1));
      roundSideVertices.add(LatticePoint(hex.centerIx + 1, hex.centerIy + 1));
      roundSideVertices.add(LatticePoint(hex.centerIx - 1, hex.centerIy + 1));
      roundSideVertices.add(LatticePoint(hex.centerIx - 1, hex.centerIy - 1));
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
        LatticePoint? hub;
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

  static List<LatticePoint> _bfsHexEdges({
    required Map<LatticePoint, Set<LatticePoint>> adj,
    required LatticePoint start,
    required LatticePoint end,
    required Set<LatticePoint> blocked,
  }) {
    if (start == end) return [start];

    List<LatticePoint>? runBfs({required bool monotonicDown}) {
      final Queue<LatticePoint> queue = Queue<LatticePoint>()..add(start);
      final Map<LatticePoint, LatticePoint?> parent = {start: null};

      while (queue.isNotEmpty) {
        final cur = queue.removeFirst();
        if (cur == end) {
          final List<LatticePoint> result = [];
          LatticePoint? p = cur;
          while (p != null) {
            result.add(p);
            p = parent[p];
          }
          return result.reversed.toList();
        }

        final neighbors = (adj[cur] ?? const <LatticePoint>{}).toList()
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
